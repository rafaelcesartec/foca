import AVFoundation
import SwiftUI

struct PreviewArea: View {
    let model: EditorModel
    let info: RecordingInfo
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var hovering = false
    @State private var idle = false  // mouse parado sobre o vídeo tocando: controles e cursor somem
    @State private var moved = Date.now  // o último movimento do mouse sobre o cartão

    var body: some View {
        // O vídeo editado já traz o próprio fundo; em volta fica um palco neutro, e ele flutua com sombra suave.
        let size = RenderLayout.outputSize(resolution: 1080, aspect: model.edits.frame.aspect,
                                           original: info.originalSize)
        // Na tela cheia, o vídeo vai de borda a borda, sobre preto: sem a margem, os cantos e a sombra do palco.
        let full = model.videoOnly
        let frameShape = Design.shape(full ? 0 : Design.Radius.track)
        ZStack {
            full ? Color.black : Design.Surface.stage
            PlayerSurface(player: model.player)
                .accessibilityElement()
                .accessibilityLabel("Vídeo")
                .accessibilityAddTraits(.startsMediaSession)
                .accessibilityAction { model.togglePlay() }
                .accessibilityAction(named: EditorShortcut.copyFrame.title) { model.copyFrame() }
                .overlay(alignment: .bottom) {
                    // Só na tela cheia do vídeo; no editor normal os controles ficam na barra da linha do tempo.
                    // Somem com o cursor 2,5 s depois do último movimento (como no QuickTime); com o VoiceOver ficam à vista.
                    if full {
                        let visible = ((hovering && !idle) || voiceOver) && !model.pickingFocus && model.edgeFrame == nil
                        VideoControls(model: model, active: visible)
                            .opacity(visible ? 1 : 0)
                            .allowsHitTesting(visible)
                            .animation(Design.smooth(reduceMotion), value: visible)
                    }
                }
                // A legenda fica acima dos controles para poder ser arrastada; o modo de apontar fica acima de tudo.
                .overlay { CaptionHandle(model: model, output: size) }
                // Clicar em qualquer ponto do vídeo toca ou pausa; os botões e as réguas por cima ficam com o clique deles.
                .contentShape(Rectangle())
                .onTapGesture {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    model.togglePlay()
                }
                // O botão direito (ou ⌃-clique) no vídeo: o que dá para fazer com o quadro da agulha.
                .contextMenu {
                    Button(EditorShortcut.copyFrame.title, systemImage: "photo.on.rectangle") { model.copyFrame() }
                        .keyboardShortcut(EditorShortcut.copyFrame.shortcut)
                }
                .aspectRatio(size, contentMode: .fit)
                .clipShape(frameShape)
                .overlay(frameShape.strokeBorder(.white.opacity(full ? 0 : 0.08), lineWidth: 0.5))
                // A sombra sai de uma forma parada atrás do vídeo: sobre o próprio vídeo o Core Animation a refaria a cada quadro.
                .background { frameShape.fill(Color.black).shadow(color: .black.opacity(full ? 0 : 0.24), radius: 18, y: 6) }
                // Encostado nas bordas do cartão (num vídeo vertical cada ponto conta); só em cima fica o espaço do nome.
                .padding(.top, full ? 0 : 34)
            if model.pickingFocus, case .zoom(let i) = model.selection, model.edits.zoom.indices.contains(i) {
                FocusPicker(model: model, info: info, segment: model.edits.zoom[i])
            }
            if let edge = model.edgeFrame {
                EdgeFramePreview(url: model.project.screenURL, info: info, time: edge.source, label: edge.edited)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        // Clicar no vídeo encerra a digitação num campo do inspetor: o espaço volta a tocar.
        .onTapGesture { NSApp.keyWindow?.makeFirstResponder(nil) }
        .onContinuousHover { phase in
            if case .active = phase {
                hovering = true
                idle = false
                if model.clock.isPlaying, moved.timeIntervalSinceNow < -0.25 { moved = .now }
            } else { hovering = false }
        }
        // O id muda a cada movimento: o cancelamento sai sem esconder; com o mouse fora do vídeo o cursor fica.
        .task(id: model.clock.isPlaying ? moved : nil) {
            guard model.clock.isPlaying, (try? await Task.sleep(for: .seconds(2.5))) != nil, hovering,
                  NSEvent.pressedMouseButtons == 0 else { return }
            idle = true
            NSCursor.setHiddenUntilMouseMoves(true)
        }
        .onChange(of: model.clock.isPlaying) { idle = false }
        // O único cartão sem faixa no topo: o seletor de proporção fica dentro dele, compacto, para sobrar altura para o vídeo.
        // Por cima do toque e do hover do cartão, não dentro: dentro, o toque às vezes ficava com o clique dos botões e o
        // hover punha a seta a cada movimento, piscando com a mão.
        .overlay(alignment: .top) {
            if !full { AspectPicker(model: model, info: info).padding(.top, 3) }
        }
        .overlay(alignment: .top) {
            // Os comuns somem em alguns segundos; o erro de salvar fica até fechar, para não sumir calado.
            VStack(spacing: Design.Space.sm) {
                ForEach(model.problems) { notice in
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(notice.until == nil ? .red : .yellow)
                        Text(notice.text).font(.callout).lineLimit(3).textSelection(.enabled)
                        Button("Fechar", systemImage: "xmark") { model.dismissProblem(notice.id) }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .clickable()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .glassBackground(in: Design.shape(Design.Radius.card))
                    .accessibilityElement(children: .contain)
                    .transition(.opacity)
                }
            }
            .glassGroup(spacing: Design.Space.sm)
            .padding(Design.Space.lg)
            .animation(Design.snappy(reduceMotion), value: model.problems)
        }
    }
}

/// Tela cheia só com o vídeo: a janela entra em tela cheia (se ainda não estava) e o resto do editor some.
@MainActor func toggleVideoOnly(_ model: EditorModel) {
    guard let window = model.window ?? NSApp.keyWindow else { return }
    model.window = window  // a mesma que o didEnterFullScreen vai reconhecer
    let full = window.styleMask.contains(.fullScreen)
    if model.videoOnly {
        model.videoOnly = false
        if model.ownsFullScreen, full { window.toggleFullScreen(nil) }
        model.ownsFullScreen = false
    } else if full {
        model.videoOnly = true  // já em tela cheia (botão verde): só tira o resto do editor
    } else {
        model.ownsFullScreen = true
        window.toggleFullScreen(nil)  // o vídeo toma a tela no didEnterFullScreen, como no QuickTime
    }
}

/// A legenda no ar pode ser arrastada para qualquer lugar do vídeo: uma área invisível em cima dela, que mostra um
/// contorno e a mão ao passar o mouse. A posição vale para todos os formatos; a do microfone e a do som da tela são
/// independentes.
private struct CaptionHandle: View {
    let model: EditorModel
    let output: CGSize  // o tamanho de saída de referência da prévia
    @State private var hovering: Edits.Source?
    @State private var start: (source: Edits.Source, origin: CGPoint)?  // a legenda agarrada e o centro dela quando o arrasto começou, em pontos da prévia
    @State private var guides: (x: Double?, y: Double?) = (nil, nil)  // onde ela grudou, em frações do vídeo

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / max(output.width, 1)
            // Sem legenda no ar não há o que arrastar: nem lê o relógio (30 Hz) nem refaz as contas de posição.
            let onAir = model.edits.captions.map { $0.visible && !($0.tracks[$0.language] ?? []).isEmpty } ?? false
            let time = onAir ? Timeline(keep: model.edits.keep).sourceTime(model.clock.time) : 0
            let state = onAir ? model.video?.state.current : nil
            // O plano do instante editado: um trecho duplicado pode mostrar a câmera numa cópia e a tela na outra.
            let frames = state.map { FrameRenderer.captionFrames(at: time, size: output, state: $0,
                                                                 shot: $0.shot(atEdited: model.clock.time)) } ?? []
            ForEach([Edits.Source.microphone, .system], id: \.self) { source in
                if let frame = frames.first(where: { $0.source == source })?.frame {
                    // Do vídeo (origem embaixo, pixels de saída) para a prévia (origem em cima, pontos).
                    let rect = CGRect(x: frame.minX * scale, y: (output.height - frame.maxY) * scale,
                                      width: frame.width * scale, height: frame.height * scale)
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(.white.opacity(hovering == source || start?.source == source ? 0.9 : 0),
                                      style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .frame(width: rect.width, height: rect.height)
                        .contentShape(Rectangle())
                        .onHover { hovering = $0 ? source : nil }
                        .grabbable(dragging: start?.source == source)
                        .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)  // global: a alça anda com o arrasto e zeraria a translação
                            .onChanged { drag in
                                let origin = start?.origin ?? CGPoint(x: rect.midX, y: rect.midY)
                                start = (source, origin)
                                let size = geometry.size
                                // Com o ímã ligado, gruda a 8 pontos do meio ou das margens, como no Keynote.
                                let reach = model.snapping ? 8.0 : 0
                                let x = Edits.captionSnap(min(max((origin.x + drag.translation.width) / size.width, 0), 1),
                                                          size: rect.width / size.width, within: reach / size.width)
                                let y = Edits.captionSnap(min(max((origin.y + drag.translation.height) / size.height, 0), 1),
                                                          size: rect.height / size.height, within: reach / size.height)
                                guides = (x.guide, y.guide)
                                let position = Captions.Position(x: x.center, y: y.center)
                                model.drag {
                                    if source == .system { $0.captions?.systemPosition = position } else { $0.captions?.position = position }
                                }
                            }
                            .onEnded { _ in
                                start = nil
                                guides = (nil, nil)
                                model.endGesture()
                            })
                        // a frase pode sair do ar no meio do arrasto: o SwiftUI cancela o gesto sem chamar onEnded
                        .onDisappear { if start?.source == source { start = nil; guides = (nil, nil); model.endGesture() } }
                        .help("Arraste a legenda para outro lugar do vídeo")
                        .accessibilityHidden(true)  // a posição padrão volta pelas opções da legenda
                        .position(x: rect.midX, y: rect.midY)  // por último: antes, o mouse e o gesto valeriam para o vídeo inteiro
                }
            }
            // As guias em que a legenda grudou, de ponta a ponta do vídeo.
            if let x = guides.x {
                Rectangle().fill(Color.accentColor)
                    .frame(width: 1, height: geometry.size.height)
                    .position(x: x * geometry.size.width, y: geometry.size.height / 2)
                    .allowsHitTesting(false)
            }
            if let y = guides.y {
                Rectangle().fill(Color.accentColor)
                    .frame(width: geometry.size.width, height: 1)
                    .position(x: geometry.size.width / 2, y: y * geometry.size.height)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// AVPlayerLayer sem controles do sistema, proporção mantida e tarja preta.
private struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.playerLayer.player = player
        view.watch(player)
        return view
    }

    func updateNSView(_ view: PlayerLayerView, context: Context) {
        view.playerLayer.player = player
    }
}

private final class PlayerLayerView: NSView {
    let playerLayer = AVPlayerLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        playerLayer.videoGravity = .resizeAspect
        playerLayer.backgroundColor = .black  // até o primeiro frame chegar
        layer = playerLayer
        wantsLayer = true
        hold.contentsGravity = .resize
        playerLayer.addSublayer(hold)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // Último quadro por cima do vídeo na troca de item (remontagem), até o primeiro quadro do novo chegar.
    private let hold = CALayer()
    private var held: CVPixelBuffer?  // mantém o buffer vivo para o pool do player não reaproveitar a IOSurface na tela
    private var observations: [NSKeyValueObservation] = []
    private var releaseTask: Task<Void, Never>?

    func watch(_ player: AVPlayer) {
        observations = [
            player.observe(\.currentItem, options: [.prior]) { [weak self] _, change in
                guard change.isPrior else { return }
                MainActor.assumeIsolated { self?.holdFrame() }
            },
            playerLayer.observe(\.isReadyForDisplay, options: [.new]) { [weak self] _, change in
                guard change.newValue == true else { return }
                Task { @MainActor in self?.releaseHold() }
            },
        ]
    }

    private func holdFrame() {
        // shortcut: tocando o player não entrega o quadro (o buffer vem nil) e a troca ainda pisca; usar AVPlayerItemVideoOutput se incomodar
        guard let buffer = playerLayer.displayedPixelBuffer(),
              let surface = CVPixelBufferGetIOSurface(buffer)?.takeUnretainedValue() else { return }
        held = buffer
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hold.frame = playerLayer.videoRect
        hold.contents = surface
        CATransaction.commit()
        // Rede de segurança: se isReadyForDisplay não passar por false na troca, o quadro velho não fica congelado.
        releaseTask?.cancel()
        releaseTask = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { releaseHold() }
        }
    }

    private func releaseHold() {
        releaseTask?.cancel()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hold.contents = nil
        CATransaction.commit()
        held = nil
    }
}

/// Escolher o foco de um zoom: mostra o frame cru da gravação (sem zoom nem moldura) e a pessoa clica
/// onde quer focar. Assim a conta não depende de como a renderização encaixa a tela no vídeo.
private struct FocusPicker: View {
    let model: EditorModel
    let info: RecordingInfo
    let segment: ZoomSegment
    @State private var frame: CGImage?
    @State private var point: CGPoint?  // 0...1, enquanto arrasta

    var body: some View {
        GeometryReader { geometry in
            let fitted = AVMakeRect(aspectRatio: CGSize(width: info.pixelWidth, height: info.pixelHeight),
                                    insideRect: CGRect(origin: .zero, size: geometry.size))
            ZStack(alignment: .topLeading) {
                Color.black
                if let frame {
                    Image(decorative: frame, scale: 1)
                        .resizable()
                        .frame(width: fitted.width, height: fitted.height)
                        .offset(x: fitted.minX, y: fitted.minY)
                }
                zoomArea(in: fitted)
                Circle()
                    .strokeBorder(.white, lineWidth: 2)
                    .background(Circle().fill(Color.accentColor.opacity(0.4)))
                    .frame(width: 22, height: 22)
                    .offset(x: fitted.minX + focus.x * fitted.width - 11, y: fitted.minY + focus.y * fitted.height - 11)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { drag in
                    point = CGPoint(x: min(max((drag.location.x - fitted.minX) / fitted.width, 0), 1),
                                    y: min(max((drag.location.y - fitted.minY) / fitted.height, 0), 1))
                }
                .onEnded { _ in
                    if let point { model.setFocus(x: point.x, y: point.y) }
                    point = nil
                })
            .cursor(.crosshair)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Foco do zoom")
            .accessibilityValue("\(Int(segment.x * 100))% da esquerda, \(Int(segment.y * 100))% do topo")
            .accessibilityAction(named: "Mover para a esquerda") { nudge(dx: -0.05, dy: 0) }
            .accessibilityAction(named: "Mover para a direita") { nudge(dx: 0.05, dy: 0) }
            .accessibilityAction(named: "Mover para cima") { nudge(dx: 0, dy: -0.05) }
            .accessibilityAction(named: "Mover para baixo") { nudge(dx: 0, dy: 0.05) }
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: 10) {
                Text("Clique ou arraste até onde o zoom deve focar").font(.callout)
                Button("Cancelar") { model.pickingFocus = false }
                    .clickable()
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .glassBackground(in: Capsule())
            .padding(Design.Space.lg)
        }
        .task(id: segment.start) {
            frame = await sourceFrame(model.project.screenURL, at: (segment.start + segment.end) / 2)
        }
    }

    private var focus: CGPoint { point ?? CGPoint(x: segment.x, y: segment.y) }

    /// A área que o zoom vai mostrar, já limitada à tela como a câmera faz.
    @ViewBuilder private func zoomArea(in fitted: CGRect) -> some View {
        if let ratio = model.video?.state.current.zoomViewRatio {
            let center = CameraPath.limit(SIMD2(focus.x, focus.y), scale: segment.scale, viewRatio: ratio, crop: model.edits.frame.crop)
            let width = fitted.width * min(ratio.x / segment.scale, 1)
            let height = fitted.height * min(ratio.y / segment.scale, 1)
            Rectangle()
                .strokeBorder(.white, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                .frame(width: width, height: height)
                .offset(x: fitted.minX + center.x * fitted.width - width / 2,
                        y: fitted.minY + center.y * fitted.height - height / 2)
                .allowsHitTesting(false)
        }
    }

    private func nudge(dx: Double, dy: Double) {
        model.setFocus(x: min(max(segment.x + dx, 0), 1), y: min(max(segment.y + dy, 0), 1))
    }
}

/// Enquanto se apara um trecho, o quadro cru da gravação na borda (sem moldura nem zoom, como no FocusPicker): o
/// vídeo só é remontado ao soltar.
private struct EdgeFramePreview: View {
    let url: URL
    let info: RecordingInfo
    let time: Double   // o instante da gravação, para o quadro
    let label: Double  // o tempo editado da borda, para a etiqueta (o mesmo da régua)
    @State private var frame: CGImage?

    var body: some View {
        ZStack {
            Color.black
            if let frame {
                Image(decorative: frame, scale: 1)
                    .resizable()
                    .aspectRatio(CGSize(width: info.pixelWidth, height: info.pixelHeight), contentMode: .fit)
            }
        }
        .overlay(alignment: .bottom) {
            Text(formatTime(label))
                .monospacedDigit()
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .glassBackground(in: Capsule())
                .padding(12)
        }
        .allowsHitTesting(false)
        // shortcut: um gerador novo por quadro pedido (o task anterior é cancelado); reusar um só se engasgar em 4K.
        .task(id: time) { frame = await sourceFrame(url, at: time) ?? frame }
    }
}

/// Um frame da gravação original, gerado fora da thread principal.
@concurrent
private func sourceFrame(_ url: URL, at t: Double) async -> CGImage? {
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    generator.maximumSize = CGSize(width: 1920, height: 1920)
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    return try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image
}
