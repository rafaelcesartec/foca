import CoreImage
import Foundation
import Synchronization

/// Como a tela e a câmera aparecem num instante, pelo que está ligado ali: só a tela, a tela com a câmera numa bolha,
/// as duas divididas, só a câmera, ou a tela com o orbe no lugar da câmera (bolha, ou o lugar da câmera no 9:16
/// Dividido). Sempre a tela ou a câmera: o orbe só enfeita.
enum Shot: Sendable { case screen, bubble, split, camera, orb }

/// Tudo que o compositor precisa para montar um frame, imutável. `EditedVideo.update` troca por outro.
final class RenderState: Sendable {
    let info: RecordingInfo
    let source: CGSize
    let maximumQuality: Bool
    let frame: FrameStyle
    let cursorStyle: CursorStyle
    let cameraStyle: CameraStyle
    let keystrokeStyle: KeystrokeStyle
    let keystrokes: KeystrokeTrack
    let keystrokeImages: KeystrokeImages
    let cursor: CursorTrack
    let camera: CameraPath
    let zoomViewRatio: SIMD2<Double>?  // a área que o zoom mostra, em frações da tela
    /// Onde o rosto está na câmera, suavizado; nil enquanto não foi achado (ou sem rosto): a câmera fica centrada.
    let face: FacePath?
    let bubble: BubblePath
    /// O quanto a pessoa fala em cada instante, para o orbe; nil enquanto não foi medido (ou sem microfone).
    let voice: VoicePulse?
    /// A voz na ordem e no tempo do vídeo editado, que move o orbe sem pular nos cortes (`VoicePulse.edited`).
    let orbVoice: VoicePulse?
    let sprites: [String: CursorSprite]
    /// As imagens do pacote de cursor escolhido (`CursorStyle.pack`), por papel; vazio sem pacote.
    let pack: [CursorRole: CursorSprite]
    /// A animação do pacote de efeito de clique escolhido (`CursorStyle.clickPack`); nil sem pacote, ou com um que não abre.
    let click: ClickAnimation?
    let captions: Captions?
    let captionImages: CaptionImages
    /// Os trechos de agora: a transição de cada emenda muda sem remontar a composição, então o compositor lê daqui.
    let timeline: Timeline
    /// Onde o plano troca no vídeo editado (tempo editado), com o de antes e o de depois: a troca é um dissolver curto.
    let shotChanges: [(at: Double, before: Shot, after: Shot)]
    /// Onde a tela e a câmera estão desligadas no vídeo editado (tempo editado), já com a câmera automática.
    private let screenOff: [TimeRange], cameraOff: [TimeRange]
    private let protectedClips: [(span: TimeRange, clip: TimeRange)]
    /// Se há câmera gravada, e se o orbe vale (`Edits.presenter`): ele ocupa o lugar da câmera onde ela não aparece.
    private let orb: Bool
    let presenterSpans: [TimeRange]
    // As entradas dos caminhos acima, para o próximo estado saber se pode reaproveitá-los.
    private let zoomInput: [ZoomSegment]
    private let cameraViewRatio: SIMD2<Double>
    private let bubbleLayout: RenderLayout?  // nil quando não há bolha
    private let scenes = Mutex<[SIMD3<Int>: SceneAssets]>([:])

    /// `previous`: estado anterior da mesma gravação (mesmos info e events); reaproveita o cenário desenhado e os caminhos
    /// do cursor, da câmera e da bolha cujas entradas não mudaram.
    /// `packs` e `clickPacks`: as pastas onde procurar o pacote de cursor e o de efeito de clique escolhidos, a primeira que o tem.
    init(info: RecordingInfo, events: [InputEvent], edits: Edits, sprites: [String: CursorSprite], packs: [URL] = [],
         clickPacks: [URL] = [], previous: RenderState? = nil, face: FacePath? = nil, voice: VoicePulse? = nil) {
        self.info = info
        self.face = face
        self.voice = voice
        source = CGSize(width: info.pixelWidth, height: info.pixelHeight)
        maximumQuality = edits.export.format == .mp4 && edits.export.maximumQuality
        let frame = edits.frame
        self.frame = frame
        cursorStyle = edits.cursor
        var cameraStyle = edits.camera
        cameraStyle.look = edits.presenter(info)  // a que vale nesta gravação: a bolha e o cenário leem daqui
        // O orbe é uma bola: a sombra e o desvio do cursor também (e a câmera que um trecho liga nele, sem forma à escolha).
        if cameraStyle.look == .orb { cameraStyle.shape = .circle }
        self.cameraStyle = cameraStyle
        self.sprites = sprites
        // shortcut: os pacotes só são lidos de novo quando o nome muda; trocar os arquivos dele com o editor aberto vale ao reabrir.
        pack = previous.flatMap { $0.cursorStyle.pack == edits.cursor.pack ? $0.pack : nil }
            ?? CursorSprite.loadPack(named: edits.cursor.pack, in: packs)
        click = previous.flatMap { $0.cursorStyle.clickPack == edits.cursor.clickPack ? $0.click : nil }
            ?? ClickAnimation.load(named: edits.cursor.clickPack, in: clickPacks)
        var shown = edits.captions
        if let language = shown?.language, let lines = shown?.tracks[language] {
            shown?.tracks[language] = lines.flatMap(edits.editedCaptions)
        }
        captions = shown
        captionImages = previous?.captionImages ?? CaptionImages()
        keystrokeStyle = edits.keystrokes
        keystrokeImages = previous?.keystrokeImages ?? KeystrokeImages()
        keystrokes = previous.flatMap { KeystrokeTrack.sameTrack($0.keystrokeStyle, edits.keystrokes) ? $0.keystrokes : nil }
            ?? KeystrokeTrack(events: events, style: edits.keystrokes)
        let spans = edits.sounds.filter { $0.presenter != nil }.map(\.span)
        presenterSpans = spans
        let hasCamera = info.hasCamera || !spans.isEmpty, orb = cameraStyle.look == .orb, cameraOnly = info.kind == .camera
        self.orb = orb
        protectedClips = zip(edits.keep, edits.clipEditedStarts).compactMap { clip, start in
            var protected = clip
            if !info.hasCamera { protected.sources[.screen] = nil }
            if !hasCamera || info.kind == .camera { protected.sources = [:] }
            guard !clip.blurAreas.isEmpty || protected.sources[.screen] == false || protected.sources[.camera] == false else { return nil }
            return (TimeRange(start: start, end: start + clip.editedDuration), protected)
        }
        let screenOff = edits.offPieces(.screen, hasCamera: info.hasCamera)
        let cameraOff = edits.offPieces(.camera, hasCamera: hasCamera)
        (self.screenOff, self.cameraOff) = (screenOff, cameraOff)
        let timeline = Timeline(keep: edits.keep)
        self.timeline = timeline
        // O orbe ouve a voz na ordem do vídeo editado: refeita só quando os cortes mudam ou a voz chega.
        orbVoice = previous.flatMap { $0.timeline.keep == timeline.keep && ($0.voice == nil) == (voice == nil) ? $0.orbVoice : nil }
            ?? voice?.edited(timeline.keep)
        let probe = { (t: Double) in
            Self.shot(screen: !screenOff.contains { $0.contains(t) }, camera: !cameraOff.contains { $0.contains(t) },
                      hasCamera: info.hasCamera || spans.contains { $0.contains(t) }, orb: orb, cameraOnly: cameraOnly, stacked: frame.stacked)
        }
        let bounds = Set((screenOff + cameraOff).flatMap { [$0.start, $0.end] }).filter { $0 > 0 && $0 < timeline.duration }.sorted()
        shotChanges = bounds.compactMap { at in
            let before = probe(at - 1e-4), after = probe(at + 1e-4)
            return before != after ? (at, before, after) : nil
        }
        let sameCursor = previous.map { CursorTrack.sameTrack($0.cursorStyle, edits.cursor) } ?? false
        let cursor = previous.flatMap { sameCursor ? $0.cursor : nil }
            ?? CursorTrack(events: events, duration: info.duration, style: edits.cursor)
        self.cursor = cursor
        let output = RenderLayout.outputSize(resolution: 1080, aspect: frame.aspect, original: info.originalSize)
        let bubbleLayout = RenderLayout(output: output, source: source, style: frame)
        // O plano da faixa (sem as escolhas dos trechos, com a regra do Apresentador) é a referência do foco do zoom.
        let track = Self.shot(screen: edits.onInTrack(.screen, hasCamera: hasCamera),
                              camera: edits.cameraInTrack(hasCamera: hasCamera),
                              hasCamera: hasCamera, orb: orb, cameraOnly: cameraOnly, stacked: frame.stacked)
        let reference = RenderLayout(output: output, source: source, style: frame, split: Self.splits(track, stacked: frame.stacked),
                                     cameraOnly: track == .camera)
        // shortcut: o limite do foco do zoom vem do plano da faixa, mesmo num trecho de outro plano; calcular por plano se
        // o zoom num trecho dividido sair torto.
        // No vertical a tela recortada desliza atrás do mouse e, nos zooms, também aproxima, como no horizontal.
        let zoom = edits.zoom
        zoomViewRatio = reference.viewRatio
        zoomInput = zoom
        cameraViewRatio = reference.viewRatio
        let sameCamera = sameCursor && previous?.zoomInput == zoom && previous?.cameraViewRatio == reference.viewRatio
            && previous?.frame.crop == frame.crop
        let camera = previous.flatMap { sameCamera ? $0.camera : nil }
            ?? CameraPath(zoom: zoom, cursor: cursor, duration: info.duration, viewRatio: reference.viewRatio, crop: reference.crop)
        self.camera = camera
        // Tela e câmera juntas, fora do dividido, são a bolha (ver `shot`), e o orbe também.
        let usedLayout = !frame.stacked && (hasCamera || orb) ? bubbleLayout : nil
        self.bubbleLayout = usedLayout
        let sameBubble = sameCamera && previous?.bubbleLayout == usedLayout && previous?.cameraStyle == cameraStyle
        bubble = previous.flatMap { sameBubble ? $0.bubble : nil }
            ?? usedLayout.map { BubblePath(cursor: cursor, camera: camera, layout: $0, style: cameraStyle) } ?? BubblePath()
        // As cenas só dependem da moldura e do tamanho, formato e borda da bolha: espelhar, posição, cores do orbe não as refazem.
        if let previous, previous.frame == frame, previous.cameraStyle.size == cameraStyle.size,
           previous.cameraStyle.shape == cameraStyle.shape, previous.cameraStyle.look == cameraStyle.look {
            let cached = previous.scenes.withLock { $0 }
            scenes.withLock { $0 = cached }
        }
    }

    /// A Timeline pode juntar pedaços vizinhos com fontes diferentes.
    func protection(atEdited t: Double) -> TimeRange? {
        protectedClips.first { $0.span.contains(t) }?.clip
    }

    /// O plano no instante `t` do vídeo editado: um trecho duplicado pode mostrar outra coisa em cada cópia.
    func shot(atEdited t: Double) -> Shot {
        Self.shot(screen: !screenOff.contains { $0.contains(t) }, camera: !cameraOff.contains { $0.contains(t) },
                  hasCamera: info.hasCamera || presenterSpans.contains { $0.contains(t) }, orb: orb,
                  cameraOnly: info.kind == .camera, stacked: frame.stacked)
    }

    /// Sempre a tela ou a câmera de verdade. Com a câmera ligada: dividido no 9:16 Dividido e bolha nos outros se a tela
    /// também está, senão só ela. Sem a câmera aparecendo (desligada, escondida ou não gravada): a tela, com o orbe no
    /// lugar dela se ele vale. Só a câmera gravada é sempre a câmera. As duas desligadas (a regra não deixa, mas um
    /// edits.json escrito à mão pode): a tela, para o vídeo nunca ficar vazio.
    private static func shot(screen: Bool, camera: Bool, hasCamera: Bool, orb: Bool, cameraOnly: Bool, stacked: Bool) -> Shot {
        if cameraOnly { return .camera }
        guard hasCamera, camera else { return orb ? .orb : .screen }
        return screen ? (stacked ? .split : .bubble) : .camera
    }

    /// Se o plano usa o layout dividido: o orbe no 9:16 Dividido fica onde estaria a câmera.
    private static func splits(_ shot: Shot, stacked: Bool) -> Bool { shot == .split || shot == .orb && stacked }

    /// A troca de plano mais perto do instante `t` do vídeo editado.
    func shotChange(near t: Double) -> (at: Double, before: Shot, after: Shot)? {
        shotChanges.min { abs($0.at - t) < abs($1.at - t) }
    }

    /// Algo do fundo aparece: em volta do vídeo, ou pelo lugar transparente da tela sem o papel de parede ou de uma janela,
    /// mesmo sem espaçamento. Não aparece quando a tela (ou só a câmera) cobre o quadro inteiro e é opaca.
    func showsBackground(_ layout: RenderLayout, cameraFills: Bool) -> Bool {
        !layout.coversOutput || !cameraFills && (!info.hasDesktop || info.kind == .window)
    }

    /// Só a geometria do quadro: não monta o cenário (fundo e sombras).
    func layout(_ size: CGSize, _ shot: Shot) -> RenderLayout {
        RenderLayout(output: size, source: source, style: frame, split: Self.splits(shot, stacked: frame.stacked),
                     cameraOnly: shot == .camera)
    }

    /// Esquece as cenas de largura `width` (as da exportação, maiores que as do preview, não ficam presas no editor).
    func forgetScenes(width: Int) { scenes.withLock { $0 = $0.filter { $0.key.x != width } } }

    /// Fundo com sombra, máscara da tela e da câmera para um tamanho de saída e um plano; feitos uma vez e guardados.
    func scene(_ size: CGSize, _ shot: Shot) -> SceneAssets {
        let variant = Self.splits(shot, stacked: frame.stacked) ? 1 : shot == .camera ? 2 : 0  // a bolha usa o cenário da tela
        let key = SIMD3(Int(size.width), Int(size.height), variant)
        if let cached = scenes.withLock({ $0[key] }) { return cached }
        let assets = SceneAssets(layout: layout(size, shot),
                                 frame: frame, camera: cameraStyle, hasDesktop: info.hasDesktop,
                                 window: info.kind == .window)
        scenes.withLock { $0[key] = assets }
        return assets
    }
}

/// As partes estáticas de um frame, já desenhadas na GPU.
struct SceneAssets: @unchecked Sendable {  // só lets; CIImage é imutável
    let layout: RenderLayout
    let background: CIImage
    let shadow: CIImage        // só a sombra da tela, preta com alfa
    let windowShadow: Double   // janela gravada: força da sombra tirada do formato dela a cada quadro; 0 = nenhuma
    let mask: CIImage          // tela gravada: branco opaco dentro dos cantos arredondados
    let fitMask: CIImage?      // a tela inteira encaixada na área da `mask`; nil quando ela cobre a área
    let cameraMask: CIImage?   // a metade da câmera no layout dividido
    let bubbleSize: CGSize     // a bolha sem encolher, em pixels de saída (`RenderLayout.bubbleSize`)
    let bubbleMask: CIImage    // branco dentro da forma; na aparência Esfumada, sumindo até a borda
    let bubbleImage: CGRect    // onde a câmera preenche a bolha (`bubbleImage(in:look:)`)
    let bubbleShadow: CIImage  // nenhuma na aparência Esfumada: a borda esfumada some no fundo

    /// `window`: gravação de uma janela com alfa; a sombra dela sai do formato da janela a cada quadro (`windowShadow`).
    init(layout: RenderLayout, frame: FrameStyle, camera: CameraStyle, hasDesktop: Bool = true, window: Bool = false) {
        self.layout = layout
        let size = layout.output
        let rect = CGRect(origin: .zero, size: size)
        func card(_ area: CGRect) -> CIImage {
            RenderContext.draw(size: size) { context in
                context.addPath(squirclePath(area, radius: layout.cornerRadius))
                context.setFillColor(gray: 1, alpha: 1)
                context.fillPath()
            }
        }
        // Recortada numa área (o dividido, ou o 9:16 que preenche), a tela passa das bordas para preencher: a máscara é a área.
        // Encaixada nela (o Dividido sem Preencher), a moldura é a tela inteira: a máscara dela cresce com o zoom e a área corta.
        let areaCard = card(layout.isCropped ? layout.viewport : layout.screen), cameraCard = layout.cameraArea.map(card)
        fitMask = layout.fitsInViewport ? card(layout.screen) : nil
        let screenCard = fitMask ?? areaCard
        mask = areaCard
        cameraMask = cameraCard
        background = BackgroundPresets.cachedImage(frame.background, blur: frame.renderedBlur, size: size)
        // A sombra sai das duas metades juntas no layout dividido; sem margem não há onde ela aparecer.
        let strength = layout.coversOutput || layout.cornerRadius == 0 && layout.cameraArea != nil
            ? 0 : min(max(frame.shadowStrength, 0), 1)
        // Sem o papel de parede ou numa janela, a sombra da tela não é a de um retângulo: aqui só a da câmera.
        let cards = !hasDesktop || window ? cameraCard : cameraCard.map { $0.composited(over: screenCard) } ?? screenCard
        windowShadow = window ? strength : 0
        // Sem força (a tela inteira, sem margem), nada de textura transparente do tamanho do quadro composta a cada quadro.
        shadow = strength > 0
            ? cards.map { RenderContext.bake(Self.screenShadow(of: $0, width: size.width, strength: strength).cropped(to: rect), size: size) }
                ?? CIImage.empty()
            : CIImage.empty()

        bubbleSize = layout.bubbleSize(camera)
        let box = CGRect(origin: .zero, size: bubbleSize)
        bubbleImage = Self.bubbleImage(in: box, look: camera.look)
        let soft = camera.look == .soft
        // Esfumada: a forma encolhe `feather` e é desfocada; na borda da bolha o alfa já é ~0,6% e o corte não deixa degrau.
        let feather = soft ? Self.feather * min(box.width, box.height) : 0
        let shape = RenderContext.draw(size: bubbleSize) { context in
            let inner = box.insetBy(dx: feather, dy: feather)
            context.addPath(camera.shape == .circle ? CGPath(ellipseIn: inner, transform: nil)
                                : squirclePath(inner, radius: min(box.width, box.height) * 0.22 - feather))
            context.setFillColor(gray: 1, alpha: 1)
            context.fillPath()
        }
        bubbleMask = soft ? RenderContext.bake(shape.applyingGaussianBlur(sigma: feather / 2.5).cropped(to: box), size: bubbleSize) : shape
        let margin = 80 * layout.unit
        let shadowRect = box.insetBy(dx: -margin, dy: -margin)
        bubbleShadow = soft ? CIImage.empty() : RenderContext.bake(
            Self.shadow(of: bubbleMask, unit: layout.unit, strength: 0.5).cropped(to: shadowRect)
                .transformed(by: CGAffineTransform(translationX: margin, y: margin)), size: shadowRect.size)
            .transformed(by: CGAffineTransform(translationX: -margin, y: -margin))
    }

    /// Quanto do lado menor da bolha a aparência Esfumada leva para sumir por inteiro, a partir da borda.
    static let feather = 0.12

    /// Onde a câmera preenche a bolha `box`. Na aparência Esfumada, só até onde a borda esfumada ainda mostra ~10% (metade do
    /// `feather`): a câmera não se perde na parte que some, e a beira dela, esticada, só aparece quase transparente.
    static func bubbleImage(in box: CGRect, look: CameraStyle.Look) -> CGRect {
        guard look == .soft else { return box }
        let inset = feather * min(box.width, box.height) / 2
        return box.insetBy(dx: inset, dy: inset)
    }

    /// As duas camadas da sombra do vídeo gravado, para um quadro de `width` pixels: deslocamento para baixo, desfoque (o `blur`
    /// do CSS, que vale dois sigmas) e opacidade. A 50% e 640 de largura: a larga desce 12, desfoca 28, 24%; a justa desce 2,
    /// desfoca 3, 38%. A 100% tudo dobra; 0 desliga. Tudo escala com a largura.
    static func shadowLayers(strength: Double, width: Double) -> [(offset: Double, blur: Double, alpha: Double)] {
        let k = min(max(strength, 0), 1) * 2, scale = width / 640
        guard k > 0 else { return [] }
        return [(12 * k * scale, 28 * k * scale, 0.24 * k), (2 * k * scale, 3 * k * scale, 0.38 * k)]
    }

    /// A sombra do vídeo gravado (`shadowLayers`): preta, a camada justa por cima da larga.
    static func screenShadow(of mask: CIImage, width: Double, strength: Double) -> CIImage {
        let layers = shadowLayers(strength: strength, width: width).map { layer in
            mask.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: min(layer.alpha, 1)),
            ])
            .applyingGaussianBlur(sigma: layer.blur / 2)
            .transformed(by: CGAffineTransform(translationX: 0, y: -layer.offset))
        }
        guard let wide = layers.first, let tight = layers.last else { return CIImage.empty() }
        return tight.composited(over: wide)
    }

    /// Sombra em duas camadas, estilo macOS: uma ampla e suave e uma curta de contato. A da bolha da câmera.
    static func shadow(of mask: CIImage, unit: Double, strength: Double) -> CIImage {
        guard strength > 0 else { return CIImage.empty() }
        func layer(offset: Double, blur: Double, alpha: Double) -> CIImage {
            mask.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: alpha * strength),
            ])
            .applyingGaussianBlur(sigma: blur * unit)
            .transformed(by: CGAffineTransform(translationX: 0, y: -offset * unit))
        }
        // Uma camada larga e bem difusa (Screen Studio: alfa 0,3 na força padrão) e uma curta de contato.
        return layer(offset: 4, blur: 4, alpha: 0.3).composited(over: layer(offset: 30, blur: 60, alpha: 0.5))
    }
}
