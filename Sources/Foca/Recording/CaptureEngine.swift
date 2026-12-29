import AVFoundation
import CoreImage
import ImageIO
import os
import ScreenCaptureKit
import UniformTypeIdentifiers

private let log = Logger(subsystem: "app.foca.Foca", category: "gravacao")

/// Captura a tela, o áudio do sistema e o microfone com ScreenCaptureKit e a câmera com AVCaptureSession.
/// Todas as amostras chegam na mesma fila serial e vão direto para `RecordingWriters`, sem cópia de pixels.
final class CaptureEngine: NSObject, SCStreamOutput, SCStreamDelegate, AVCaptureVideoDataOutputSampleBufferDelegate,
    @unchecked Sendable {  // depois do init, o estado mutável só é tocado na fila `queue`
    let area: CaptureArea
    let pixelsPerPoint: Double
    let kind: RecordingInfo.Kind
    let displaySize: CGSize?  // janela: o monitor onde ela está, em pixels
    private let queue = DispatchQueue(label: "foca.gravacao", qos: .userInteractive)
    private let writers: RecordingWriters
    private let tracksWindow: Bool
    private let onInterrupted: @MainActor @Sendable (String) -> Void
    private var stream: SCStream?
    private(set) var camera: AVCaptureSession?
    private var cameraSent = false  // a câmera já mandou um quadro; só na fila `queue`
    private let cameraIsVideo: Bool  // só a câmera: os quadros dela também são o `screen.mov`
    private var framesOpen = false  // só a câmera: antes de o áudio ligar, os quadros da contagem não entram no vídeo; só na fila `queue`
    private let displayFilter: ((Bool) -> SCContentFilter)?  // imutável depois do init

    /// Monta a captura sem começar. Erros já saem com mensagem para o usuário.
    @MainActor
    static func make(_ config: RecordingConfig, project: Project,
                     onInterrupted: @escaping @MainActor @Sendable (String) -> Void) async throws -> CaptureEngine {
        if config.camera != nil, !(await AVCaptureDevice.requestAccess(for: .video)) {
            throw FocaError.message(String(localized: "O Foca não tem permissão para usar a câmera. Libere em Ajustes do Sistema › Privacidade e Segurança › Câmera."), expected: true)
        }
        if config.microphone != nil, !(await AVCaptureDevice.requestAccess(for: .audio)) {
            throw FocaError.message(String(localized: "O Foca não tem permissão para usar o microfone. Libere em Ajustes do Sistema › Privacidade e Segurança › Microfone."), expected: true)
        }
        // Inclui janelas fora da tela para achar o próprio Foca mesmo se ele não tiver janela visível agora.
        // shortcut: só a câmera também pede a permissão de gravação de tela (o áudio do sistema e o microfone passam pelo
        // ScreenCaptureKit); a câmera sozinha, sem microfone, poderia gravar sem ela se isso incomodar.
        var content = try await CaptureSources.shareableContent(onScreenOnly: false)
        if config.target == .camera { return try cameraOnly(config, project: project, content: content, onInterrupted: onInterrupted) }
        let filter: SCContentFilter
        let rect: CGRect
        var capturedWindow: SCWindow?
        var monitor: SCDisplay?
        // Tela: o filtro com ou sem o Foca, para trocar no meio da gravação. Janela: não se aplica.
        var displayFilter: ((Bool) -> SCContentFilter)?
        switch config.target {
        case .display(let id):
            let display = try Self.display(id, in: content)
            displayFilter = Self.displayFilter(display: display, content: content, alwaysExcluding: config.excludedWindows)
            filter = displayFilter!(config.showsOwnApp)
            rect = display.frame
        case .window(let id):
            guard !config.excludedWindows.contains(id),
                  let selected = content.windows.first(where: { $0.windowID == id }),
                  selected.owningApplication?.bundleIdentifier != StageManager.bundleID else {
                throw FocaError.message(String(localized: "A janela escolhida não está mais aberta."), expected: true)
            }
            let window: SCWindow
            (window, content) = try await StageManager.restored(selected, in: content)
            filter = SCContentFilter(desktopIndependentWindow: window)
            rect = window.frame
            capturedWindow = window
            // O monitor que tem a maior parte da janela: é o tamanho do vídeo no Original.
            let overlap = { (d: SCDisplay) in let r = d.frame.intersection(window.frame); return r.isNull ? 0 : r.width * r.height }
            monitor = content.displays.max { overlap($0) < overlap($1) }.flatMap { overlap($0) > 0 ? $0 : nil }  // fora da tela: vale o tamanho da janela
        case .camera:
            preconditionFailure("tratado em cameraOnly")
        }
        // O fundo do vídeo é o papel de parede do Mac até a pessoa trocar: fica a foto dele como está agora.
        if let screen = watchedDisplay(config.target, monitor: monitor, in: content),
           let wallpaper = Self.wallpaperFilter(of: screen, content: content) {
            Task { await Self.saveWallpaper(wallpaper, to: project.desktopURL) }
        }

        let scale = Double(filter.pointPixelScale)
        let size = filter.contentRect.size
        // HEVC 4:2:0 precisa de dimensões pares.
        let width = Int(size.width * scale) & ~1
        let height = Int(size.height * scale) & ~1

        let stream = SCStreamConfiguration()
        stream.width = width
        stream.height = height
        // shortcut: se a janela mudar de proporção, sobram faixas no vídeo e os eventos (normalizados pelo quadro
        // da janela) ficam levemente deslocados; usar o contentRect de cada frame se isso incomodar.
        stream.scalesToFit = capturedWindow != nil  // a janela pode crescer depois do início
        // Um pouco menos que 1/60 s: com o intervalo exato, o ScreenCaptureKit rejeita o quadro que chega uma fração antes e
        // a tela de 60 Hz perde de 2 a 4% dos quadros. Com 1/65 s, uma tela de 120 Hz ainda grava 60 por segundo.
        stream.minimumFrameInterval = CMTime(value: 1, timescale: 65)
        stream.queueDepth = 6  // folga para o codificador a 60 fps sem segurar o WindowServer
        // Com alfa: na janela, os cantos arredondados dela ficam transparentes.
        stream.pixelFormat = kCVPixelFormatType_32BGRA
        stream.shouldBeOpaque = false
        stream.backgroundColor = .clear
        stream.colorMatrix = CGDisplayStream.yCbCrMatrix_ITU_R_709_2
        stream.colorSpaceName = CGColorSpace.sRGB
        stream.showsCursor = false  // o Foca redesenha o cursor a partir de events.json
        configureAudio(stream, config)

        let area = CaptureArea(rect, window: capturedWindow.map { ($0.windowID, $0.owningApplication?.processID ?? 0) })
        return try CaptureEngine(
            project: project, area: area, tracksWindow: capturedWindow != nil, pixelsPerPoint: scale,
            filter: filter, displayFilter: displayFilter, configuration: stream, config: config, width: width, height: height,
            displaySize: monitor.map { CGSize(width: Double($0.width) * scale, height: Double($0.height) * scale) },
            onInterrupted: onInterrupted)
    }

    /// Só a câmera: os quadros dela vão para o `camera.mov` e também para o `screen.mov`. O ScreenCaptureKit só liga
    /// para o áudio do sistema e o microfone, sem saída de tela.
    @MainActor
    private static func cameraOnly(_ config: RecordingConfig, project: Project, content: SCShareableContent,
                                   onInterrupted: @escaping @MainActor @Sendable (String) -> Void) throws -> CaptureEngine {
        guard config.camera != nil else {
            throw FocaError.message(String(localized: "Nenhuma câmera encontrada. Conecte uma câmera para gravar só a câmera."), expected: true)
        }
        var filter: SCContentFilter?
        var stream: SCStreamConfiguration?
        if config.systemAudio || config.microphone != nil {
            guard let display = content.displays.first else { throw FocaError.message(String(localized: "Nenhuma tela encontrada para captar o áudio.")) }
            filter = SCContentFilter(display: display, excludingWindows: [])
            let audio = SCStreamConfiguration()
            audio.width = 64  // a tela não é gravada; o stream existe só pelo áudio
            audio.height = 64
            audio.minimumFrameInterval = CMTime(value: 1, timescale: 1)
            audio.showsCursor = false
            configureAudio(audio, config)
            stream = audio
        }
        return try CaptureEngine(
            project: project, area: CaptureArea(.zero), tracksWindow: false, pixelsPerPoint: 1,
            filter: filter, displayFilter: nil, configuration: stream, config: config,
            width: nil, height: nil, displaySize: nil, onInterrupted: onInterrupted)  // o vídeo nasce com o tamanho do primeiro quadro
    }

    private static func configureAudio(_ stream: SCStreamConfiguration, _ config: RecordingConfig) {
        stream.capturesAudio = config.systemAudio
        stream.excludesCurrentProcessAudio = true
        stream.sampleRate = 48_000
        stream.channelCount = 2
        if let microphone = config.microphone {
            stream.captureMicrophone = true
            stream.microphoneCaptureDeviceID = microphone
        }
    }

    private init(project: Project, area: CaptureArea, tracksWindow: Bool, pixelsPerPoint: Double,
                 filter: SCContentFilter?,
                 displayFilter: ((Bool) -> SCContentFilter)?, configuration: SCStreamConfiguration?, config: RecordingConfig, width: Int?, height: Int?,
                 displaySize: CGSize?, onInterrupted: @escaping @MainActor @Sendable (String) -> Void) throws {
        self.area = area
        self.tracksWindow = tracksWindow
        self.pixelsPerPoint = pixelsPerPoint
        cameraIsVideo = config.target == .camera
        kind = cameraIsVideo ? .camera : tracksWindow ? .window : .screen
        self.displaySize = displaySize
        self.onInterrupted = onInterrupted
        self.displayFilter = displayFilter
        writers = try RecordingWriters(project: project, width: width, height: height, alpha: tracksWindow,
                                       maximumQuality: config.maximumQuality, systemAudio: config.systemAudio, queue: queue)
        super.init()
        // O escritor da tela caiu no meio: segue o mesmo caminho do stream que cai, que salva o que existe.
        writers.onFailure = { message in Task { @MainActor in onInterrupted(message) } }

        if let filter, let configuration {
            let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
            if !cameraIsVideo { try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue) }
            if config.systemAudio { try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue) }
            if config.microphone != nil { try stream.addStreamOutput(self, type: .microphone, sampleHandlerQueue: queue) }
            self.stream = stream
        }

        if let id = config.camera { camera = try makeCamera(id) }
    }

    private func makeCamera(_ id: String) throws -> AVCaptureSession {
        guard let device = AVCaptureDevice(uniqueID: id) else {
            throw FocaError.message(String(localized: "A câmera escolhida não está mais conectada."), expected: true)
        }
        let session = AVCaptureSession()
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw FocaError.message(String(localized: "Não foi possível usar a câmera.")) }
        session.addInput(input)
        // O formato ativo do aparelho só muda quando a sessão roda: o tamanho real é o do primeiro quadro.
        if let preset = [AVCaptureSession.Preset.hd1920x1080, .hd1280x720].first(where: session.canSetSessionPreset) {
            session.sessionPreset = preset
        }
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { throw FocaError.message(String(localized: "Não foi possível usar a câmera.")) }
        session.addOutput(output)  // quem espelha é a renderização
        // shortcut: a miniatura da biblioteca sai sem espelho (o screen.mov guarda a câmera como ela vê); espelhar aqui
        // desencontraria o `camera.mov` e o `CameraStyle.mirror`.
        return session
    }

    /// Liga a câmera e só volta quando ela já manda quadros com a exposição certa (até 1,5 s): a tela só começa com a
    /// câmera pronta, para os dois vídeos começarem juntos. Na contagem isso acontece enquanto os números passam.
    func warmUpCamera() async {
        guard camera != nil else { return }
        await Self.offMain { self.camera?.startRunning() }
        let device = (camera?.inputs.first as? AVCaptureDeviceInput)?.device
        for _ in 0..<75 {
            if await cameraFlowing(), device?.isAdjustingExposure != true { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    private func cameraFlowing() async -> Bool {
        await withCheckedContinuation { continuation in queue.async { continuation.resume(returning: self.cameraSent) } }
    }

    func stopCamera() async {
        if camera != nil { await Self.offMain { self.camera?.stopRunning() } }
    }

    func start() async throws {
        await warmUpCamera()  // não faz nada se já ligou na contagem
        do {
            try await stream?.startCapture()
        } catch {
            await stopCamera()
            throw FocaError.message(String(localized: "Não foi possível começar a gravação da tela: \(error.localizedDescription)"), cause: error)
        }
        if cameraIsVideo { queue.async { self.framesOpen = true } }  // o áudio já está ligado: o vídeo começa agora
    }

    /// Inclui ou tira as janelas do Foca do vídeo com a captura rodando.
    func setShowsOwnApp(_ on: Bool) async {
        guard let displayFilter, let stream else { return }
        do {
            try await stream.updateContentFilter(displayFilter(on))
        } catch {
            log.error("updateContentFilter: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Pausa e continua só descartam amostras nos arquivos: a captura e a câmera não param, para continuar ser instantâneo.
    /// `time` (relógio do host) é o instante pedido; o mesmo vai para o manifesto de recuperação.
    func pause(at time: CMTime) { queue.async { self.writers.pause(at: time) } }
    func resume(at time: CMTime) { queue.async { self.writers.resume(at: time) } }

    /// Chama `handler` (na thread principal) com o PTS do primeiro quadro da tela, que alinha os eventos.
    func onFirstFrame(_ handler: @escaping @MainActor @Sendable (Double) -> Void) {
        writers.onStart = { time in Task { @MainActor in handler(time.seconds) } }
    }

    /// Só a leitura usa a fila de captura. A compressão do PNG corre fora dela.
    func preview() async -> (png: Data, time: Double)? {
        guard let frame = queue.sync(execute: { writers.preview() }),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let png = CIContext().pngRepresentation(of: frame.image, format: .RGBA8, colorSpace: space) else { return nil }
        return (png, frame.time)
    }

    /// Os últimos instantes com som no microfone e com imagem da câmera (relógio do host); nil se ainda não houve.
    func lastInputs() async -> (sound: Double?, image: Double?) {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: (self.writers.lastMicrophoneSound, self.writers.lastCameraImage)) }
        }
    }

    /// Para tudo e fecha os arquivos terminando em `end` (relógio do host).
    func stop(at end: CMTime) async -> RecordingWriters.Summary {
        do { try await stream?.stopCapture() } catch { log.info("stopCapture: \(error.localizedDescription, privacy: .public)") }  // depois de uma falha o stream já parou
        // O stream guarda este objeto como saída: sem soltar, os dois ficariam na memória depois de cada gravação.
        for type in [SCStreamOutputType.screen, .audio, .microphone] { try? stream?.removeStreamOutput(self, type: type) }
        stream = nil
        await stopCamera()
        return await withCheckedContinuation { continuation in
            queue.async { self.writers.finish(at: end) { continuation.resume(returning: $0) } }
        }
    }

    /// `startRunning`/`stopRunning` bloqueiam por centenas de ms.
    private static func offMain(_ work: @escaping @Sendable () -> Void) async {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                work()
                continuation.resume()
            }
        }
    }

    // MARK: - Amostras (fila `queue`)

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        switch type {
        case .screen:
            if tracksWindow, let rect = Self.screenRect(sampleBuffer) { area.current = rect }
            writers.appendScreen(sampleBuffer)
        case .audio:
            writers.appendSystemAudio(sampleBuffer)
        case .microphone:
            writers.appendMicrophone(sampleBuffer)
        @unknown default:
            break
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        // Os timestamps da câmera estão no relógio da sessão; a tela e os eventos, no relógio do host.
        guard let clock = camera?.synchronizationClock else { return }
        cameraSent = true
        if cameraIsVideo, !framesOpen { return }
        let pts = CMSyncConvertTime(sampleBuffer.presentationTimeStamp, from: clock, to: CMClockGetHostTimeClock())
        guard let buffer = pts == sampleBuffer.presentationTimeStamp ? sampleBuffer : RecordingWriters.retimed(sampleBuffer, at: pts)
        else { return }
        if cameraIsVideo { writers.appendFrame(buffer) }  // o mesmo buffer nos dois arquivos, sem copiar pixels
        writers.appendCamera(buffer)
    }

    /// O stream parou sozinho: erro, tela desconectada ou o usuário parou pelo menu do sistema.
    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        log.error("stream parou: \(error.localizedDescription, privacy: .public)")
        let message = error.localizedDescription
        Task { @MainActor [onInterrupted] in onInterrupted(message) }
    }

    /// Onde a janela gravada está na tela agora, em pontos globais.
    private static func screenRect(_ buffer: CMSampleBuffer) -> CGRect? {
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let value = attachments.first?[.screenRect]
        else { return nil }
        return CGRect(dictionaryRepresentation: value as! CFDictionary)
    }

    private static func display(_ id: CGDirectDisplayID, in content: SCShareableContent) throws -> SCDisplay {
        guard let display = content.displays.first(where: { $0.displayID == id }) else {
            throw FocaError.message(String(localized: "A tela escolhida não está mais conectada."), expected: true)
        }
        return display
    }

    static func excludedWindows(in windows: [SCWindow], alwaysExcluding: Set<CGWindowID>) -> [SCWindow] {
        windows.filter { alwaysExcluding.contains($0.windowID) || isNotificationCenter(bundleID: $0.owningApplication?.bundleIdentifier) }
    }

    /// Abaixo dos ícones da mesa só há o papel de parede e o preto atrás dele.
    static func isWallpaper(layer: Int) -> Bool { layer < CGWindowLevelForKey(.desktopIconWindow) }

    /// A tela gravada; numa janela, o monitor onde ela está.
    @MainActor
    private static func watchedDisplay(_ target: CaptureTarget, monitor: SCDisplay?, in content: SCShareableContent) -> SCDisplay? {
        if case .display(let id) = target { return content.displays.first { $0.displayID == id } }
        return monitor
    }

    @MainActor
    private static func wallpaperFilter(of display: SCDisplay, content: SCShareableContent) -> SCContentFilter? {
        let windows = content.windows.filter { isWallpaper(layer: $0.windowLayer) && $0.frame.intersects(display.frame) }
        return windows.isEmpty ? nil : SCContentFilter(display: display, including: windows)
    }

    /// Fotografa só o papel de parede da tela, do jeito que está aparecendo (o dinâmico de noite fica de noite). Sem a
    /// foto, o fundo volta a ser o arquivo do papel de parede: não vale travar a gravação por isso.
    @MainActor
    private static func saveWallpaper(_ filter: SCContentFilter, to url: URL) async {
        let shot = SCStreamConfiguration()
        shot.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
        shot.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
        shot.showsCursor = false
        do {
            await writeHEIC(try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: shot), to: url)
        } catch {
            log.error("Não deu para fotografar o papel de parede: \(error.localizedDescription)")
        }
    }

    @concurrent
    private static func writeHEIC(_ image: CGImage, to url: URL) async {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.heic.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        if !CGImageDestinationFinalize(file) { log.error("Não deu para salvar o papel de parede da gravação") }
    }

    /// As notificações são janelas deste app: a pessoa continua vendo, e o vídeo não mostra nenhuma (melhor que ligar o Não Perturbe).
    static func isNotificationCenter(bundleID: String?) -> Bool { bundleID == "com.apple.notificationcenterui" }

    static func displayFilter(display: SCDisplay, content: SCShareableContent, ownPID: pid_t = getpid(),
                              alwaysExcluding: Set<CGWindowID>) -> (Bool) -> SCContentFilter {
        let ownApp = content.applications.filter { $0.processID == ownPID }
        let excluded = excludedWindows(in: content.windows, alwaysExcluding: alwaysExcluding)
        let externalExcluded = excluded.filter { $0.owningApplication?.processID != ownPID }
        return { showsOwnApp in
            // O espelho da câmera nunca entra no vídeo, mesmo quando as janelas do Foca estão visíveis.
            return showsOwnApp || ownApp.isEmpty
                ? SCContentFilter(display: display, excludingWindows: excluded)
                : SCContentFilter(display: display, excludingApplications: ownApp, exceptingWindows: externalExcluded)
        }
    }
}
