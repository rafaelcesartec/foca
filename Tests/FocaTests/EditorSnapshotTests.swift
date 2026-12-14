import AppKit
import AVFoundation
import SwiftUI
import Testing
@testable import Foca

// Testes com uma gravação de verdade. Só rodam com FOCA_SAMPLE apontando para um .mov com o .json de
// eventos ao lado; com FOCA_SNAPSHOT também salvam o editor desenhado nesse PNG, para conferir a olho.
//   FOCA_SAMPLE=~/Movies/x.mov FOCA_SNAPSHOT=/tmp/editor.png swift test --filter EditorSample

private let sample = ProcessInfo.processInfo.environment["FOCA_SAMPLE"].map { URL(filePath: $0) }

/// Pasta de projeto temporária que aponta para a gravação de exemplo, sem copiá-la.
private func sampleProject(_ movie: URL) async throws -> Project {
    let folder = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).foca")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let project = Project(folder: folder)
    try FileManager.default.createSymbolicLink(at: project.screenURL, withDestinationURL: movie)
    try FileManager.default.copyItem(at: movie.deletingPathExtension().appendingPathExtension("json"), to: project.eventsURL)
    let asset = AVURLAsset(url: movie)
    let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
    let size = try await track.load(.naturalSize)
    try project.save(RecordingInfo(createdAt: .now, duration: try await asset.load(.duration).seconds,
                                   pixelWidth: Int(size.width), pixelHeight: Int(size.height), pixelsPerPoint: 2,
                                   hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: []))
    return project
}

@MainActor
@Test(.enabled(if: sample != nil))
func editorSampleAbreEditaESalva() async throws {
    let project = try await sampleProject(try #require(sample))
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let model = EditorModel(project: project)
    await model.load()
    let info = try #require(model.info)
    #expect(model.video != nil)
    #expect(abs(model.duration - info.duration) < 0.01)
    #expect(!model.edits.zoom.isEmpty)  // a gravação tem cliques

    // Corta o começo, cria um zoom e espera o vídeo remontar e o salvamento automático.
    model.seek(to: 2)
    model.splitAtPlayhead()
    model.selection = .clip(0)
    model.deleteSelection()
    model.selection = .zoom(0)
    model.change { $0.updateZoom(0) { $0.scale = 3 } }
    #expect(model.isRebuilding)
    try await Task.sleep(for: .seconds(1.5))
    #expect(!model.isRebuilding)
    #expect(model.problem == nil)
    #expect(abs(model.duration - (info.duration - 2)) < 0.01)
    let saved = try project.loadEdits(info: info, events: model.events)
    #expect(saved == model.edits)

    if let path = ProcessInfo.processInfo.environment["FOCA_SNAPSHOT"] {
        // A sheet sai em arquivo à parte; o inspetor sai junto (cartão) e também sozinho, na altura toda.
        model.selection = .zoom(0)
        let base = String(path.dropLast(4))
        try await snapshot(EditorContent(model: model, info: info), size: CGSize(width: 1280, height: 760), to: path)
        try await snapshot(EditorInspector(model: model, info: info), size: CGSize(width: 348, height: 1100), to: base + "-inspetor.png")
        try await snapshot(ExportPanel(model: model), size: CGSize(width: 340, height: 640), to: base + "-exportar.png")
        try await snapshot(EditorStyles(model: model, info: info), size: CGSize(width: 400, height: 230), to: base + "-estilos.png")
        model.chooseTool(range: true)
        model.range = TimeRange(start: model.duration / 4, end: model.duration / 2)
        try await snapshot(EditorContent(model: model, info: info), size: CGSize(width: 640, height: 480), to: base + "-intervalo.png")
        try await snapshot(CutPreview(model: model), size: CGSize(width: 560, height: 390), to: base + "-corte.png")
        #expect(model.edits == saved && model.hasRange)
    }
    model.close()
}

/// Desenha a view numa janela fora da tela e salva um PNG. FOCA_SNAPSHOT_DARK liga o modo escuro.
@MainActor
private func snapshot(_ content: some View, size: CGSize, to path: String) async throws {
    let view = NSHostingView(rootView: content.frame(width: size.width, height: size.height)
        .background(Color(nsColor: .windowBackgroundColor)))
    view.frame = CGRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: ProcessInfo.processInfo.environment["FOCA_SNAPSHOT_DARK"] != nil ? .darkAqua : .aqua)
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    try await Task.sleep(for: .seconds(3))  // miniaturas e amostras de fundo
    view.layoutSubtreeIfNeeded()
    let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    try #require(bitmap.representation(using: .png, properties: [:])).write(to: URL(filePath: path))
}

/// Pausado, mudar um ajuste tem que redesenhar o quadro do preview sem precisar dar play.
@MainActor
@Test(.enabled(if: sample != nil))
func editorSampleRedesenhaPausado() async throws {
    let project = try await sampleProject(try #require(sample))
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let model = EditorModel(project: project)
    await model.load()
    defer { model.close() }
    let item = try #require(model.player.currentItem)
    let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    item.add(output)
    model.change { $0.zoom = []; $0.showBackground(true) }  // fundo ligado e sem zoom: o canto do quadro é fundo
    model.seek(to: 2)

    /// Cor do canto do quadro mais novo que o player entregou, esperando até `seconds`.
    func corner(after seconds: Double) async throws -> (r: Int, g: Int, b: Int)? {
        var latest: CVPixelBuffer?
        let deadline = Date.now.addingTimeInterval(seconds)
        while Date.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
            let time = item.currentTime()
            if output.hasNewPixelBuffer(forItemTime: time) { latest = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) }
        }
        guard let buffer = latest else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let p = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let at = 4 * CVPixelBufferGetBytesPerRow(buffer) + 4 * 4  // (4, 4), dentro do fundo
        return (Int(p[at + 2]), Int(p[at + 1]), Int(p[at]))
    }

    let before = try #require(try await corner(after: 2))
    #expect(!(before.r > 200 && before.g < 60 && before.b < 60), "antes \(before)")
    #expect(model.player.rate == 0)
    model.change { $0.frame.background = .color("#FF0000") }
    let after = try #require(try await corner(after: 2), "o player não entregou quadro novo pausado")
    #expect(after.r > 200 && after.g < 60 && after.b < 60, "canto \(after)")
}

// MARK: Chat

// O painel do chat em cada estado, claro e escuro, para conferir a olho (e para o crítico visual). Os estados ao vivo
// usam o agente falso (Tests/FocaTests/AgenteFalso). Só roda com FOCA_UI_SNAPSHOTS apontando para uma pasta:
//   FOCA_UI_SNAPSHOTS=/tmp/foca-ui swift test --filter chatSnapshots

private let chatFolder = ProcessInfo.processInfo.environment["FOCA_UI_SNAPSHOTS"].map { URL(filePath: $0) }

// MARK: Apresentador

// O painel Apresentador em cada aparência (ao lado do da Cena, para comparar) e quadros renderizados de uma gravação de
// verdade com câmera em cada aparência, forma, posição e recorte. Só roda com as duas variáveis; a gravação só é lida:
//   FOCA_UI_SNAPSHOTS=/tmp/foca-ui FOCA_CAMERA_PROJECT=~/Movies/Foca/x.foca swift test --filter apresentadorSnapshots
private let cameraProject = ProcessInfo.processInfo.environment["FOCA_CAMERA_PROJECT"].map { URL(filePath: $0) }

@MainActor
@Test(.enabled(if: chatFolder != nil && cameraProject != nil))
func apresentadorSnapshots() async throws {
    let out = try #require(chatFolder), source = Project(folder: try #require(cameraProject))
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    // Cópia temporária: as mídias por link, os JSON copiados, sem o edits.json (as edições iniciais).
    let project = Project(folder: FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).foca"))
    try FileManager.default.createDirectory(at: project.folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    for name in ["screen.mov", "camera.mov", "microphone.m4a"] {
        try FileManager.default.createSymbolicLink(at: project.folder.appending(path: name), withDestinationURL: source.folder.appending(path: name))
    }
    for name in ["recording.json", "events.json", "faces.json"] {
        try FileManager.default.copyItem(at: source.folder.appending(path: name), to: project.folder.appending(path: name))
    }
    let model = EditorModel(project: project)
    await model.load()
    let info = try #require(model.info)
    func panel(_ info: RecordingInfo) -> some View {
        PresenterPanel(model: model, info: info).padding(.horizontal, Design.Space.md).padding(.vertical, Design.Space.lg)
            .frame(maxHeight: .infinity, alignment: .top)
    }
    try await snapshot(ScenePanel(model: model, info: info).padding(.horizontal, Design.Space.md).padding(.vertical, Design.Space.lg)
        .frame(maxHeight: .infinity, alignment: .top), size: CGSize(width: 300, height: 1100), to: out.appending(path: "painel-cena.png").path)
    for look in CameraStyle.Look.allCases {
        model.change { $0.camera.look = look }
        try await snapshot(panel(info), size: CGSize(width: 300, height: 1100), to: out.appending(path: "painel-\(look).png").path)
    }
    model.change { $0.camera.look = .standard; $0.camera.crop = Sides(top: 0.1, bottom: 0.15, left: 0.3, right: 0.1) }
    try await snapshot(panel(info), size: CGSize(width: 300, height: 1100), to: out.appending(path: "painel-recorte.png").path)
    for layout in FrameStyle.VerticalLayout.allCases {  // no 9:16 os blocos mudam: o Dividido e o Flutuante
        model.change { $0.frame.aspect = .vertical; $0.frame.verticalLayout = layout; $0.camera.crop = Sides() }
        try await snapshot(panel(info), size: CGSize(width: 300, height: 1300), to: out.appending(path: "painel-vertical-\(layout).png").path)
    }
    model.change { $0.frame.aspect = .auto }
    // As Teclas usam a mesma grade de posição.
    try await snapshot(KeystrokeOptions(style: model.binding(\.keystrokes), editing: { _ in }).padding(.horizontal, Design.Space.md)
        .padding(.vertical, Design.Space.lg).frame(maxHeight: .infinity, alignment: .top),
                       size: CGSize(width: 300, height: 900), to: out.appending(path: "painel-teclas.png").path)
    var noCamera = info
    noCamera.hasCamera = false
    try await snapshot(panel(noCamera), size: CGSize(width: 300, height: 500), to: out.appending(path: "painel-sem-camera.png").path)
    var cameraOnly = info
    cameraOnly.kind = .camera
    try await snapshot(panel(cameraOnly), size: CGSize(width: 300, height: 700), to: out.appending(path: "painel-so-camera.png").path)
    model.close()

    // Os quadros: a tela e a câmera de um mesmo instante, com o rosto e a voz da gravação.
    func frame(_ url: URL, at t: Double) async throws -> CIImage {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return CIImage(cgImage: try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image)
    }
    let t = 120.0
    let screen = try await frame(project.screenURL, at: t), camera = try await frame(project.cameraURL, at: t)
    let track = try JSONDecoder().decode(FaceTrack.self, from: Data(contentsOf: project.facesURL))
    let face = FacePath(track, duration: info.duration)
    let voice = await VoicePulse.load(project.microphoneURL)
    let events = model.events
    func render(_ name: String, size: CGSize = CGSize(width: 1280, height: 720), zoomIn: Bool = false, dodges: Bool = true,
                _ change: (inout Edits) -> Void) throws {
        var edits = Edits.initial(info: info, events: [])
        edits.cursor.visible = false
        change(&edits)
        let state = RenderState(info: info, events: dodges ? events : [], edits: edits, sprites: [:], face: face, voice: voice)
        let image = FrameRenderer.image(screen: screen, camera: camera, at: t, size: size, state: state)
        try write(image, CGRect(origin: .zero, size: size), to: out.appending(path: "\(name).png"))
        guard zoomIn else { return }
        // A bolha de perto, em 3x: um degrau na borda esfumada só aparece assim.
        let rect = state.scene(size, .bubble).layout.bubbleRect(style: state.cameraStyle, zoom: 1).insetBy(dx: -12, dy: -12)
        try write(image.transformed(by: CGAffineTransform(scaleX: 3, y: 3)), rect.applying(CGAffineTransform(scaleX: 3, y: 3)).integral,
                  to: out.appending(path: "\(name)-perto.png"))
    }
    for look in CameraStyle.Look.allCases {
        for shape in CameraStyle.Shape.allCases where look.showsCamera || shape == .circle {
            try render("quadro-\(look)-\(shape)", zoomIn: look != .hidden) { $0.camera.look = look; $0.camera.shape = shape; $0.camera.size = 0.3 }
        }
    }
    for position in GridPosition.allCases {
        try render("posicao-\(position)", size: CGSize(width: 640, height: 360), dodges: false) { $0.camera.position = position; $0.camera.shape = .wide }
    }
    try render("recorte-sem", zoomIn: true) { $0.camera.size = 0.4; $0.camera.shape = .wide }
    try render("recorte-com", zoomIn: true) {
        $0.camera.size = 0.4
        $0.camera.shape = .wide
        $0.camera.crop = Sides(top: 0.15, bottom: 0.15, left: 0.25, right: 0.15)
    }
    try render("vertical-suave", size: CGSize(width: 720, height: 1280), zoomIn: true) {
        $0.frame.aspect = .vertical
        $0.frame.verticalLayout = .bubble
        $0.camera.look = .soft
        $0.camera.shape = .wide
        $0.camera.position = .topCenter
    }
}

private func write(_ image: CIImage, _ rect: CGRect, to url: URL) throws {
    let cg = try #require(RenderContext.shared.createCGImage(image, from: rect, format: .RGBA8, colorSpace: RenderContext.colorSpace))
    let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
    CGImageDestinationAddImage(destination, cg, nil)
    #expect(CGImageDestinationFinalize(destination))
}

// MARK: Legenda

// O painel Legenda (com frases e sem), claro e escuro, ao lado do painel Cena para comparar, e um quadro do vídeo com
// cada estilo pronto. Usa uma gravação de verdade só para ler: o editor fica numa pasta temporária que aponta para ela.
//   FOCA_UI_SNAPSHOTS=/tmp/foca-ui FOCA_SAMPLE_PROJECT=~/Movies/Foca/x.foca swift test --filter legendaSnapshots

private let captionSample = ProcessInfo.processInfo.environment["FOCA_SAMPLE_PROJECT"].map { URL(filePath: $0) }

@MainActor
@Test(.enabled(if: chatFolder != nil && captionSample != nil))
func legendaSnapshots() async throws {
    let folder = try #require(chatFolder)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let source = Project(folder: try #require(captionSample))
    let info = try source.loadInfo()
    let events = try source.loadEvents()
    var edits = try source.loadEdits(info: info, events: events, style: nil)
    if edits.captions == nil { edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 1, end: 3, text: "Diga com clareza")]) }
    edits.captions?.visible = true  // escondida, o painel sai todo apagado no print
    let temp = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).foca")
    try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temp) }
    let project = Project(folder: temp)
    try FileManager.default.createSymbolicLink(at: project.screenURL, withDestinationURL: source.screenURL)
    let model = EditorModel(project: project)
    model.edits = edits

    func panel(_ name: String) async throws {
        for (suffix, appearance) in [("claro", NSAppearance.Name.aqua), ("escuro", .darkAqua)] {
            let size = CGSize(width: 303 * 2 + 1, height: 1000)
            let content = HStack(alignment: .top, spacing: 0) {
                CaptionPanel(model: model, info: info).padding(.horizontal, 10).padding(.vertical, 14).frame(width: 303, alignment: .topLeading)
                Rectangle().fill(Design.Surface.divider).frame(width: 1)
                ScenePanel(model: model, info: info).padding(.horizontal, 10).padding(.vertical, 14).frame(width: 303, alignment: .topLeading)
            }
            let view = NSHostingView(rootView: content.frame(width: size.width, height: size.height, alignment: .topLeading)
                .background(Color(nsColor: .windowBackgroundColor)))
            view.frame = CGRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance)
            window.contentView = view
            view.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .seconds(3))  // o quadro da gravação e as miniaturas
            view.layoutSubtreeIfNeeded()
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: folder.appending(path: "\(name)-\(suffix).png"))
        }
    }
    try await panel("legenda-painel")
    model.edits.captions?.apply(.classic, inverted: true)  // letra preta: sobre um quadro escuro virava só contorno
    try await panel("legenda-painel-invertido")

    // Um quadro do vídeo com cada estilo, no tempo de uma frase do meio.
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: source.screenURL))
    generator.appliesPreferredTrackTransform = true
    let shown = try #require(edits.captions?.kept(in: edits.keep).tracks[edits.captions!.language])
    let middle = shown.filter { line in !line.text.isEmpty && edits.keep.contains { $0.contains((line.start + line.end) / 2) } }
    let line = try #require(middle.isEmpty ? shown.first : middle[middle.count / 2])
    let t = (line.start + line.end) / 2
    let screen = CIImage(cgImage: try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image)
    for preset in Captions.Preset.allCases {
        var styled = edits
        styled.captions?.apply(preset, inverted: false)
        styled.captions?.visible = true
        let state = RenderState(info: info, events: events, edits: styled, sprites: [:])
        let size = CGSize(width: 1920, height: 1080)
        let image = FrameRenderer.image(screen: screen, camera: nil, at: t, size: size, state: state)
        try RenderContext.shared.writePNGRepresentation(of: image, to: folder.appending(path: "legenda-quadro-\(preset.rawValue).png"),
                                                        format: .RGBA8, colorSpace: RenderContext.colorSpace)
    }

    model.change { $0.clearCaptions() }
    try await panel("legenda-painel-vazio")
    model.close()
}
