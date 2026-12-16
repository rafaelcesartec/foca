import AVFoundation
import SwiftUI

/// A aba Apresentador do inspetor, no desenho da Cena e do Cursor, em quatro blocos na ordem em que se pensa: o que aparece
/// (tela e câmera no vídeo todo, a câmera automática e o tamanho quando só você aparece no vertical); como aparece (a
/// aparência, com as cores logo abaixo no orbe, e a forma); onde fica (posição, tamanho e distância da bolha, ou, no 9:16
/// Dividido, no mesmo lugar, o bloco da câmera); e a imagem da câmera (recorte, rosto, espelhar). O que não vale agora some.
/// Gravada só a câmera, ela é o vídeo: sobram o tamanho no vertical e a imagem.
struct PresenterPanel: View {
    let model: EditorModel
    let info: RecordingInfo
    @State private var cameraFrame: CGImage?

    private var edits: Edits { model.edits }

    /// As aparências que esta gravação permite: sem câmera não há bolha, e sem microfone o orbe não tem o que pulsar.
    private var looks: [CameraStyle.Look] {
        guard info.kind != .camera else { return [] }
        let camera: [CameraStyle.Look] = info.hasCamera || edits.hasPresenter ? [.standard, .soft, .hidden] : [.hidden]
        return camera + (info.hasMicrophone ? [.orb] : [])
    }

    var body: some View {
        let look = edits.presenter(info)
        let cameraOnly = info.kind == .camera
        let stacked = edits.frame.stacked  // só o Dividido troca a bolha pelo bloco da câmera
        let bubble = !cameraOnly && look != .hidden  // a bolha da câmera, ou o orbe no lugar dela
        let cameraShown = (info.hasCamera || edits.hasPresenter) && (cameraOnly || look.showsCamera)
        return VStack(alignment: .leading, spacing: Design.Space.xl) {
            // O que aparece no vídeo, e quando.
            if !cameraOnly {
                Button("Importar apresentador…", systemImage: "person.crop.rectangle.badge.plus") { model.importingPresenter = true }
                    .clickable()
                if !edits.hasPresenter {
                    note("O vídeo entra na agulha. A voz dele substitui o microfone durante o clipe.")
                }
            }
            sources
            if info.hasCamera, !cameraOnly, look.showsCamera { autoCamera }
            if info.hasCamera && cameraShown { soloSize }
            // Como aparece: a escolha e, logo abaixo, o que ela abre.
            if looks.count > 1 { section("Aparência") { lookTiles(selected: look) } }
            if look == .orb { section("Cores do orbe") { AuraPicker(model: model, current: edits.camera.auraColors) } }
            if bubble, !stacked, cameraShown { section("Forma") { shapeTiles } }
            // Onde fica: a bolha, ou o bloco do Dividido no mesmo lugar.
            if bubble, !stacked {
                section("Posição") { PositionGrid(selection: model.binding(\.camera.position)) }
                slider("Tamanho", \.camera.size, 0.1...0.5, .percent)
                slider("Distância da borda", \.camera.edgeDistance, CameraStyle.edgeDistances, .percent)
                InspectorSwitch(title: "Diminuir durante o zoom", isOn: model.binding(\.camera.shrinkWhenZoomed))
            }
            if stacked, bubble { stackedCamera }
            // A imagem da câmera.
            if cameraShown {
                crop
                if info.hasCamera { faceFollow }
                InspectorSwitch(title: "Espelhar", isOn: model.binding(\.camera.mirror))
            }
        }
    }

    // MARK: Tela e câmera

    /// As chaves da tela e da câmera no vídeo todo, que nunca ficam as duas desligadas (`Edits.setSource`). No Ocultar e no
    /// Orbe, com a tela ligada, a câmera sai do vídeo todo pela aparência: a chave dela não tem o que ligar e some.
    @ViewBuilder
    private var sources: some View {
        let shown = model.availableSources.filter { $0 == .screen
            || $0 == .camera && (edits.camera.look.showsCamera || !edits.onInTrack(.screen, hasCamera: info.hasCamera)) }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(shown, id: \.self) { SourceTrackToggle(model: model, info: info, source: $0) }
                note("Para um trecho só, use o duplo clique ou o botão direito nele.")
            }
        }
    }

    // MARK: Aparência e forma

    /// Os cartões da Cena e do Cursor, com o nome embaixo: Padrão e Esfumada só se distinguem lendo.
    private func lookTiles(selected: CameraStyle.Look) -> some View {
        ChoiceGrid {
            ForEach(looks, id: \.self) { look in
                VStack(spacing: Design.Space.xs) {
                    ChoiceTile(title: look.title, selected: look == selected) {
                        model.change(named: "Apresentador") { $0.camera.look = look }
                    } face: {
                        LookIcon(look: look, colors: edits.camera.auraColors)
                    }
                    .accessibilityHint(look.detail(hasCamera: info.hasCamera))
                    Text(look.title)
                        .font(.caption)
                        .foregroundStyle(look == selected ? .primary : .secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private var shapeTiles: some View {
        ChoiceGrid {
            ForEach(CameraStyle.Shape.allCases, id: \.self) { shape in
                ChoiceTile(title: shape.title, selected: edits.camera.shape == shape) {
                    model.change { $0.camera.shape = shape }
                } face: {
                    let size = switch shape {
                    case .circle, .square: CGSize(width: 24, height: 24)
                    case .wide: CGSize(width: 32, height: 18)
                    case .tall: CGSize(width: 18, height: 32)
                    }
                    RoundedRectangle(cornerRadius: shape == .circle ? 12 : 5, style: .continuous)
                        .fill(Color.secondary.opacity(0.6))
                        .frame(width: size.width, height: size.height)
                }
            }
        }
    }

    /// Três comportamentos diferentes, não mais e menos de um: o segmentado mostra os três de uma vez, e a linha embaixo
    /// diz o que o escolhido faz.
    private var faceFollow: some View {
        section("Acompanhar o rosto") {
            Picker("Acompanhar o rosto", selection: model.binding(\.camera.faceFollow)) {
                ForEach(CameraStyle.FaceFollow.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .clickable()
            note(edits.camera.faceFollow.summary)
        }
    }

    // MARK: Recorte

    private var crop: some View {
        section("Recortar") {
            VStack(alignment: .leading, spacing: 12) {
                CameraCropper(image: cameraFrame, mirror: edits.camera.mirror, crop: model.binding(\.camera.crop), editing: gesture)
                if !edits.camera.crop.isZero {
                    Button("Redefinir") { model.change { $0.camera.crop = Sides() } }
                        .clickable()
                }
            }
        }
        .task(id: previewURL) { cameraFrame = await Self.middleFrame(previewURL) }
    }

    private var previewURL: URL {
        if let clip = edits.sounds.first(where: { $0.presenter != nil }) {
            return model.project.mediaFolder.appending(path: clip.file)
        }
        return model.project.cameraURL
    }

    /// Um quadro do meio da câmera, pequeno, só para mostrar onde o recorte cai.
    @concurrent
    private static func middleFrame(_ url: URL) async -> CGImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 640)
        let duration = (try? await asset.load(.duration).seconds) ?? 0
        return try? await generator.image(at: CMTime(seconds: duration / 2, preferredTimescale: 600)).image
    }

    // MARK: Vertical e câmera automática

    /// O tamanho da câmera no vertical quando só ela aparece; só aparece no 9:16, onde vale.
    private var soloSize: some View {
        let hint: LocalizedStringResource = "Só você no vertical: da câmera inteira na largura do vídeo, sobre preto, até ela preencher o quadro todo"
        return slider("Tamanho no vertical", \.camera.soloSize, 0...1, .percent)
            .tooltip(hint)
            .accessibilityHint(hint)
            .unavailable(edits.frame.aspect != .vertical)
    }

    /// No 9:16 Dividido: a câmera (ou o orbe) em cima ou embaixo e o quanto da altura ela ocupa.
    private var stackedCamera: some View {
        VStack(alignment: .leading, spacing: Design.Space.xl) {
            InspectorRow(title: "Câmera") {
                Picker("Posição da câmera", selection: model.binding(\.frame.cameraOnTop)) {
                    Text("Em cima").tag(true)
                    Text("Embaixo").tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .clickable()
            }
            slider("Tamanho da câmera", \.frame.cameraShare, FrameStyle.cameraShares, .percent)
        }
    }

    /// Tela parada vira só o apresentador: a regra vale para o vídeo todo, enquanto tela e câmera estão ligadas na faixa.
    private var autoCamera: some View {
        VStack(alignment: .leading, spacing: Design.Space.sm) {
            InspectorSwitch(title: "Câmera automática", isOn: model.binding(\.autoCamera))
            note("Mostra só a câmera quando a tela fica parada por \(Int(Edits.autoCameraAfter)) s: sem clique, tecla, mouse andando, imagem nem som da tela mudando.")
            if edits.autoCamera, let progress = model.stillProgress {
                ProgressView(value: progress) {
                    Text("Procurando tela parada… \(progress.formatted(.percent.precision(.fractionLength(0))))")
                        .font(.caption)
                        .monospacedDigit()
                }
            } else if edits.autoCamera, !(edits.onInTrack(.screen, hasCamera: true) && edits.onInTrack(.camera, hasCamera: true)) {
                note("Só age com a tela e a câmera ligadas na faixa.")
            } else if edits.keep.contains(where: \.still) {
                note("Cada ponto virou um trecho na linha do tempo. Para mostrar a tela num deles, clique nele com o botão direito e ligue a Tela.")
            }
        }
    }

    // MARK: Peças

    /// O título de um grupo como o "Estilo" do Cursor, com o controle embaixo.
    private func section(_ title: LocalizedStringResource, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 12, weight: .medium)).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func note(_ text: LocalizedStringResource) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func slider(_ title: LocalizedStringResource, _ path: WritableKeyPath<Edits, Double>, _ range: ClosedRange<Double>,
                        _ format: ValueSlider.Format) -> some View {
        ValueSlider(title: title, value: model.binding(path), range: range, format: format, editing: gesture,
                    standard: Edits(keep: [], zoom: [])[keyPath: path])
    }

    private func gesture(_ editing: Bool) { editing ? model.beginGesture() : model.endGesture() }
}

/// O desenho de cada aparência no cartão: você com a borda nítida ou esfumada, o olho riscado e o orbe nas cores dele.
private struct LookIcon: View {
    let look: CameraStyle.Look
    let colors: [String]

    var body: some View {
        switch look {
        case .standard, .soft:
            Circle().fill(Color.secondary.opacity(0.55))
                .overlay(Image(systemName: "person.fill").font(.system(size: 13)).foregroundStyle(.white.opacity(0.9)))
                .frame(width: 28, height: 28)
                .mask {
                    if look == .soft {
                        RadialGradient(colors: [.white, .white, .clear], center: .center, startRadius: 0, endRadius: 14)
                    } else {
                        Circle()
                    }
                }
        case .hidden:
            Image(systemName: "eye.slash").font(.system(size: 17, weight: .medium)).foregroundStyle(.secondary)
        case .orb:
            Circle().fill(LinearGradient(colors: colors.compactMap { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 26, height: 26)
                .overlay(Circle().fill(.white.opacity(0.35)).frame(width: 9, height: 9).offset(x: -4, y: -4))
        }
    }
}

/// A imagem da câmera com o retângulo do recorte: os cantos mudam o tamanho, o meio move. Mostra a câmera como ela sai no
/// vídeo (espelhada com Espelhar) e guarda o recorte na imagem gravada (`CameraStyle.crop`).
private struct CameraCropper: View {
    let image: CGImage?
    let mirror: Bool
    @Binding var crop: Sides
    let editing: (Bool) -> Void
    @State private var drag: (start: Sides, handle: GridPosition)?

    var body: some View {
        let ratio = image.map { CGFloat($0.width) / CGFloat(max($0.height, 1)) } ?? 16 / 9
        GeometryReader { geometry in
            let size = geometry.size
            let shown = mirror ? crop.mirrored : crop
            let rect = CGRect(x: shown.left * size.width, y: shown.top * size.height,
                              width: (1 - shown.left - shown.right) * size.width, height: (1 - shown.top - shown.bottom) * size.height)
            ZStack(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    if let image {
                        Image(decorative: image, scale: 1).resizable().scaleEffect(x: mirror ? -1 : 1, y: 1)
                    } else {
                        Design.Surface.well
                    }
                    Path { path in
                        path.addRect(CGRect(origin: .zero, size: size))
                        path.addRect(rect)
                    }
                    .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                    Rectangle().strokeBorder(Color.white, lineWidth: 1.5)
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                }
                // Com a imagem inteira, a borda do recorte segue os cantos arredondados; só as alças passam deles.
                .clipShape(Design.shape(Design.Radius.tile))
                .overlay(Design.shape(Design.Radius.tile).strokeBorder(Design.Surface.rim, lineWidth: 0.5))
                ForEach(Self.corners, id: \.self) { corner in
                    let (column, row) = corner.cell
                    Circle().fill(Color.white).frame(width: 10, height: 10).shadow(color: .black.opacity(0.4), radius: 1.5)
                        .offset(x: (column == 0 ? rect.minX : rect.maxX) - 5, y: (row == 0 ? rect.minY : rect.maxY) - 5)
                }
            }
            .contentShape(Rectangle().inset(by: -8))  // as alças dos cantos passam da imagem
            .gesture(DragGesture(minimumDistance: 1).onChanged { value in
                if drag == nil {
                    guard let handle = Self.handle(at: value.startLocation, in: rect) else { return }
                    drag = (shown, handle)
                    editing(true)
                }
                guard let drag else { return }
                let moved = drag.start.dragged(drag.handle, dx: value.translation.width / max(size.width, 1),
                                               dy: value.translation.height / max(size.height, 1))
                crop = mirror ? moved.mirrored : moved
            }.onEnded { _ in
                if drag != nil { editing(false) }
                drag = nil
            })
        }
        .aspectRatio(ratio, contentMode: .fit)
        .padding(5)  // a metade das alças que passa da imagem
        .accessibilityElement()
        .accessibilityLabel("Recorte da câmera")
        .accessibilityValue("\((1 - crop.left - crop.right) * (1 - crop.top - crop.bottom), format: .percent.precision(.fractionLength(0))) da imagem")
        .accessibilityAdjustableAction { direction in
            // Aproxima ou afasta pelo meio, 5% de cada lado por vez.
            let step = direction == .increment ? 0.05 : -0.05
            func side(_ v: Double) -> Double { min(max(v + step, 0), CameraStyle.maxCrop) }
            crop = Sides(top: side(crop.top), bottom: side(crop.bottom), left: side(crop.left), right: side(crop.right))
        }
    }

    private static let corners: [GridPosition] = [.topLeft, .topRight, .bottomLeft, .bottomRight]

    /// O que o arrasto pega: o canto mais perto, a até 16 pt; senão o meio (`middleCenter`), se começou dentro do recorte.
    private static func handle(at point: CGPoint, in rect: CGRect) -> GridPosition? {
        let near = corners.map { corner -> (GridPosition, Double) in
            let (column, row) = corner.cell
            return (corner, hypot(point.x - (column == 0 ? rect.minX : rect.maxX), point.y - (row == 0 ? rect.minY : rect.maxY)))
        }.min { $0.1 < $1.1 }
        if let near, near.1 <= 16 { return near.0 }
        return rect.contains(point) ? .middleCenter : nil
    }
}

extension Sides {
    /// Os lados trocados na horizontal: o recorte como aparece com a câmera espelhada, e de volta.
    var mirrored: Sides { Sides(top: top, bottom: bottom, left: right, right: left) }

    /// O recorte da câmera depois de arrastar a alça `handle` por `dx` e `dy`, frações da imagem com y para baixo: um canto
    /// ou uma borda mexe nos lados dele; o meio (`middleCenter`) move sem mudar o tamanho. Cada lado fica entre 0 e
    /// `CameraStyle.maxCrop`.
    func dragged(_ handle: GridPosition, dx: Double, dy: Double) -> Sides {
        let most = CameraStyle.maxCrop
        func clamp(_ v: Double) -> Double { min(max(v, 0), most) }
        guard handle != .middleCenter else {
            func move(_ a: Double, _ b: Double, _ d: Double) -> (Double, Double) {
                let sum = a + b, moved = min(max(a + d, max(0, sum - most)), min(most, sum))
                return (moved, sum - moved)
            }
            let (left, right) = move(left, right, dx), (top, bottom) = move(top, bottom, dy)
            return Sides(top: top, bottom: bottom, left: left, right: right)
        }
        var sides = self
        let (column, row) = handle.cell
        if column == 0 { sides.left = clamp(left + dx) } else if column == 2 { sides.right = clamp(right - dx) }
        if row == 0 { sides.top = clamp(top + dy) } else if row == 2 { sides.bottom = clamp(bottom - dy) }
        return sides
    }
}

extension CameraStyle.Look {
    var title: LocalizedStringResource {
        switch self {
        case .standard: "Padrão"
        case .soft: "Esfumada"
        case .hidden: "Ocultar"
        case .orb: "Orbe"
        }
    }

    func detail(hasCamera: Bool) -> LocalizedStringResource {
        switch self {
        case .standard: "Você na bolha, com a borda nítida."
        case .soft: "Você na bolha, com a borda esfumada sumindo no fundo."
        case .hidden: hasCamera ? "Sem a câmera no vídeo: só a tela." : "Só a tela."
        case .orb: "No lugar da câmera, uma esfera que pulsa com a sua voz, sobre a tela."
        }
    }
}

extension CameraStyle.FaceFollow {
    var title: LocalizedStringResource {
        switch self {
        case .off: "Desligado"
        case .gentle: "Suave"
        case .locked: "Fixo"
        }
    }

    var summary: LocalizedStringResource {
        switch self {
        case .off: "A câmera fica parada, no meio."
        case .gentle: "A câmera só anda quando o rosto vai saindo do quadro."
        case .locked: "O rosto fica no meio o tempo todo, para onde você for."
        }
    }
}

extension CameraStyle.Shape {
    var title: LocalizedStringResource {
        switch self {
        case .circle: "Círculo"
        case .square: "Quadrado arredondado"
        case .wide: "Retângulo largo"
        case .tall: "Retângulo alto"
        }
    }
}
