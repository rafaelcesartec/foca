import AVFoundation
import CoreImage
import Synchronization

/// O estado de renderização em uso, trocado de uma vez por `EditedVideo.update`.
final class RenderStateBox: Sendable {
    private let value: Mutex<RenderState>
    private let sample = Mutex(false)
    // O MP4 pode ter uma escolha própria na CLI. A prévia segue as edições ao vivo.
    let maximumQualityOverride: Bool?
    init(_ state: RenderState, maximumQuality: Bool? = nil) {
        value = Mutex(state)
        maximumQualityOverride = maximumQuality
    }
    /// Só o preview do editor: mostra a amostra das teclas no lugar das da gravação. A exportação monta outra caixa, sempre sem.
    var sampleKeys: Bool {
        get { sample.withLock { $0 } }
        set { sample.withLock { $0 = newValue } }
    }
    var current: RenderState {
        get { value.withLock { $0 } }
        set { value.withLock { $0 = newValue } }
    }
}

/// Uma instrução para o vídeo inteiro: quais trilhas ler e como converter o tempo editado em tempo
/// da gravação.
final class RenderInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {  // só lets: o AVFoundation lê de várias filas; o estado que muda fica no RenderStateBox, atrás de um Mutex
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid
    let screenTrack: CMPersistentTrackID
    let cameraTrack: CMPersistentTrackID?
    let presenterTrack: PresenterTrack?
    /// O vídeo de fundo (`Background.video`), em loop na composição, com a orientação dele; nil com outro fundo.
    let backgroundTrack: (id: CMPersistentTrackID, transform: CGAffineTransform)?
    /// Para dissolver: a 2ª trilha da tela, com as sobras de cada emenda, e os trechos (tempo editado) em que ela tem quadro.
    let transitionTrack: (id: CMPersistentTrackID, ranges: [TimeRange])?
    let timeline: Timeline
    let state: RenderStateBox

    init(timeRange: CMTimeRange, screenTrack: CMPersistentTrackID, cameraTrack: CMPersistentTrackID?,
         presenterTrack: PresenterTrack? = nil, backgroundTrack: (id: CMPersistentTrackID, transform: CGAffineTransform)? = nil,
         transitionTrack: (id: CMPersistentTrackID, ranges: [TimeRange])?, timeline: Timeline, state: RenderStateBox) {
        self.timeRange = timeRange
        self.screenTrack = screenTrack
        self.cameraTrack = cameraTrack
        self.presenterTrack = presenterTrack
        self.backgroundTrack = backgroundTrack
        self.transitionTrack = transitionTrack
        self.timeline = timeline
        self.state = state
        requiredSourceTrackIDs = [screenTrack, cameraTrack, presenterTrack?.id, backgroundTrack?.id, transitionTrack?.id]
            .compactMap { $0 }.map { NSNumber(value: $0) }
    }
}

/// Um quadro sendo desenhado pela GPU, até ser entregue.
private final class Pending: @unchecked Sendable {  // criado num pedido e lido só pela fila `drawing` depois
    let request: AVAsynchronousVideoCompositionRequest
    let output: CVPixelBuffer
    var task: CIRenderTask?
    init(request: AVAsynchronousVideoCompositionRequest, output: CVPixelBuffer) {
        self.request = request
        self.output = output
    }
}

/// O compositor que o AVFoundation chama para cada frame do preview, do scrub e da exportação.
class FocaCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {  // sem estado guardado: tudo vem da instrução de cada pedido
    // 4:2:0 é o que o decodificador entrega; o Core Image converte na GPU sem cópia.
    var sourcePixelBufferAttributes: [String: any Sendable]? { Self.source(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange) }

    static func source(_ format: OSType) -> [String: any Sendable] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: format,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: any Sendable](),
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ]
    }
    let requiredPixelBufferAttributesForRenderContext: [String: any Sendable] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: any Sendable](),
        kCVPixelBufferMetalCompatibilityKey as String: true,
    ]

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    /// Onde se espera a GPU terminar cada quadro, fora da fila em que o AVFoundation pede os quadros. Em série: a GPU
    /// desenha na ordem em que recebe, e uma thread por quadro em espera não ganharia nada.
    private let drawing = DispatchQueue(label: "Foca.compositor.drawing", qos: .userInitiated, autoreleaseFrequency: .workItem)
    /// Os quadros ainda na GPU: cancelar (parar a exportação, um seek) espera por eles, senão o `finish` chegaria depois.
    private let inFlight = DispatchGroup()

    func cancelAllPendingVideoCompositionRequests() { inFlight.wait() }

    /// Meia duração do dissolver na troca de plano: curto, para não parecer efeito.
    static let shotBlend = 0.15

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        autoreleasepool {
            guard let instruction = request.videoCompositionInstruction as? RenderInstruction,
                  let output = request.renderContext.newPixelBuffer()
            else {
                request.finish(with: FocaError.message(String(localized: "Instrução de vídeo inesperada.")))
                return
            }
            let t = request.compositionTime.seconds
            let state = instruction.state.current, sampleKeys = instruction.state.sampleKeys
            let frame = { (track: CMPersistentTrackID?) in
                track.flatMap(request.sourceFrame(byTrackID:)).map {
                    CIImage(cvPixelBuffer: $0, options: [.colorSpace: RenderContext.colorSpace])
                }
            }
            let size = CGSize(width: CVPixelBufferGetWidth(output), height: CVPixelBufferGetHeight(output))
            // Nenhuma mistura ou ausência de quadro pode trazer de volta a fonte ocultada.
            let protection = state.protection(atEdited: t)
            let camera: CIImage?
            if protection?.sources[.camera] == false {
                camera = nil
            } else if state.presenterSpans.contains(where: { $0.contains(t) }) {
                // Um arquivo ausente não pode revelar a câmera original por baixo.
                camera = instruction.presenterTrack.flatMap { track in
                    guard let piece = track.pieces.first(where: { $0.span.contains(t) }) else { return nil }
                    return frame(track.id).map { PresenterTrack.oriented($0, transform: piece.transform) }
                }
            } else {
                camera = frame(instruction.cameraTrack)
            }
            let screen = protection?.sources[.screen] == false ? nil : frame(instruction.screenTrack)
            let background = instruction.backgroundTrack.flatMap { track in
                frame(track.id).map { PresenterTrack.oriented($0, transform: track.transform) }
            }
            let sourceTime = instruction.timeline.sourceTime(t)
            func render(_ screen: CIImage?, at time: Double, shot: Shot) -> CIImage {
                FrameRenderer.image(screen: screen, camera: camera, at: time, size: size, state: state, shot: shot,
                                    sampleKeys: sampleKeys, background: background, edited: t,
                                    maximumQuality: instruction.state.maximumQualityOverride)
            }
            var image = render(screen, at: sourceTime, shot: state.shot(atEdited: t))
            // Transição: só a menos de meia duração da emenda mais próxima, com a transição dela.
            let seam = state.timeline.seam(near: t)
            let half = min(max(seam?.duration ?? 0, 0), TimeRange.longestTransition) / 2
            let inSeam = seam.map { $0.transition != .none && half > 0 && abs($0.offset) < half } == true
            // Troca de plano (só eu, só a tela, os dois): dissolver curto, a não ser que a emenda já esteja misturando.
            if protection == nil, !inSeam, let change = state.shotChange(near: t), abs(change.at - t) < Self.shotBlend {
                let other = render(screen, at: sourceTime, shot: t < change.at ? change.after : change.before)
                let (from, to) = t < change.at ? (image, other) : (other, image)
                image = from.applyingFilter("CIDissolveTransition", parameters: [
                    kCIInputTargetImageKey: to, kCIInputTimeKey: (t - change.at + Self.shotBlend) / (2 * Self.shotBlend),
                ])
            }
            if protection == nil, inSeam, let seam {
                // O outro trecho no tempo dele (antes da emenda, o começo do de depois; depois, o fim do de antes), montado
                // inteiro, para zoom, cursor e legenda serem os dele. Só os efeitos que misturam os dois o pedem.
                var other: CIImage?
                if seam.transition.blends, let track = instruction.transitionTrack,
                   track.ranges.contains(where: { $0.contains(t) }), let source = frame(track.id) {
                    let otherTime = seam.offset < 0 ? seam.start + seam.offset * seam.speedAfter : seam.end + seam.offset * seam.speedBefore
                    // O plano e as áreas desfocadas também são os do outro trecho, rente à emenda.
                    let beside = t - seam.offset + (seam.offset < 0 ? 1e-6 : -1e-6)
                    other = FrameRenderer.blurred(render(source, at: otherTime, shot: state.shot(atEdited: beside)),
                                                  areas: state.protection(atEdited: beside)?.blurAreas ?? [], size: size)
                }
                image = SeamEffect.image(seam.transition, current: image, other: other, offset: seam.offset, half: half, size: size)
            }
            if let protection {
                image = FrameRenderer.blurred(image, areas: protection.blurAreas, size: size)
            }
            // A GPU desenha enquanto o AVFoundation já pede o quadro seguinte: esperar aqui deixava a montagem (CPU) e o
            // desenho (GPU) em fila, um quadro de cada vez.
            let destination = CIRenderDestination(pixelBuffer: output)
            destination.colorSpace = RenderContext.colorSpace
            // O quadro sai em sRGB: com a marca 709 da composição, o player e o exportador clareariam os escuros.
            CVBufferSetAttachment(output, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_sRGB, .shouldPropagate)
            let pending = Pending(request: request, output: output)
            do {
                pending.task = try RenderContext.shared.startTask(toRender: image, from: CGRect(origin: .zero, size: size),
                                                                   to: destination, at: .zero)
            } catch {
                request.finish(with: error)
                return
            }
            inFlight.enter()
            drawing.async { [inFlight] in
                defer { inFlight.leave() }
                do {
                    _ = try pending.task?.waitUntilCompleted()
                    pending.request.finish(withComposedVideoFrame: pending.output)
                } catch {
                    pending.request.finish(with: error)
                }
            }
        }
    }
}

/// Para gravações sem o papel de parede e de janelas: pede os quadros com alfa, que o 4:2:0 descartaria.
final class FocaAlphaCompositor: FocaCompositor, @unchecked Sendable {  // idem FocaCompositor: só troca o formato
    override var sourcePixelBufferAttributes: [String: any Sendable]? { Self.source(kCVPixelFormatType_32BGRA) }
}
