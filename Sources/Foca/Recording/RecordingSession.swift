import AppKit
import AVFoundation
import Observation
import os
import ScreenCaptureKit

private let log = Logger(subsystem: "app.foca.Foca", category: "gravacao")

// CONTRATO usado pela casca do app: estes nomes e assinaturas não mudam.

/// O que gravar.
enum CaptureTarget: Hashable, Sendable {
    case display(CGDirectDisplayID)
    case window(CGWindowID)
    /// Só a câmera (`RecordingConfig.camera`), sem tela nem eventos de mouse e teclado.
    case camera
}

/// Telas, janelas e dispositivos disponíveis para gravar.
struct CaptureSources: Sendable {
    struct Display: Hashable, Identifiable, Sendable {
        var id: CGDirectDisplayID
        var name: String
        var width: Int   // em pontos
        var height: Int
    }

    struct Window: Hashable, Identifiable, Sendable {
        var id: CGWindowID
        var app: String
        var title: String
    }

    struct Device: Hashable, Identifiable, Sendable {
        var id: String  // uniqueID do AVCaptureDevice
        var name: String
    }

    var displays: [Display] = []
    var windows: [Window] = []
    var microphones: [Device] = []
    var cameras: [Device] = []

    /// O conteúdo de onde a lista saiu, para a prévia do painel reaproveitar na mesma abertura e não consultar de novo.
    /// Quem o guarda o solta ao fechar o painel; nada fica em cache global.
    // @unchecked: o `SCShareableContent` não muda depois de criado e aqui só é lido.
    final class Snapshot: @unchecked Sendable {
        fileprivate let content: SCShareableContent
        fileprivate init(_ content: SCShareableContent) { self.content = content }

        /// Todas as fontes pedidas ainda estão no conteúdo guardado.
        fileprivate func covers(_ targets: Set<CaptureTarget>) -> Bool {
            for target in targets {
                switch target {
                case .display(let id): if !content.displays.contains(where: { $0.displayID == id }) { return false }
                case .window(let id): if !content.windows.contains(where: { $0.windowID == id }) { return false }
                case .camera: break
                }
            }
            return true
        }
    }

    static func load() async throws -> CaptureSources { try await loadWithSnapshot().sources }

    /// A lista e o conteúdo dela, numa consulta só.
    static func loadWithSnapshot() async throws -> (sources: CaptureSources, snapshot: Snapshot) {
        let content = try await shareableContent(onScreenOnly: true)
        let names = await screenNames()
        var sources = CaptureSources()
        sources.displays = content.displays.map {
            Display(id: $0.displayID, name: names[$0.displayID] ?? String(localized: "Tela \($0.displayID)"), width: $0.width, height: $0.height)
        }
        sources.windows = content.windows
            .filter(isListed)
            .map { Window(id: $0.windowID, app: $0.owningApplication?.applicationName ?? "", title: $0.title ?? "") }
            .sorted { ($0.app, $0.title) < ($1.app, $1.title) }
        sources.microphones = defaultFirst(AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone], mediaType: .audio, position: .unspecified)
            .devices.map { Device(id: $0.uniqueID, name: $0.localizedName) }, AVCaptureDevice.default(for: .audio)?.uniqueID)
        sources.cameras = defaultFirst(AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera], mediaType: .video, position: .unspecified
        ).devices.map { Device(id: $0.uniqueID, name: $0.localizedName) },
                                       (AVCaptureDevice.systemPreferredCamera ?? .default(for: .video))?.uniqueID)
        return (sources, Snapshot(content))
    }

    /// O padrão do sistema (a entrada de som dos Ajustes, a câmera preferida) vem primeiro: sem escolha salva, o
    /// painel mostra e a gravação usa o primeiro da lista (`Settings.device`).
    static func defaultFirst(_ devices: [Device], _ id: String?) -> [Device] {
        devices.filter { $0.id == id } + devices.filter { $0.id != id }
    }

    /// Janelas que dá para escolher: visíveis, de app (camada 0), com título, e não do próprio Foca.
    private static func isListed(_ window: SCWindow) -> Bool {
        window.isOnScreen && window.windowLayer == 0 && window.owningApplication?.processID != getpid()
            && window.owningApplication?.bundleIdentifier != StageManager.bundleID
            && window.frame.width >= 40 && window.frame.height >= 40 && !(window.title ?? "").isEmpty
    }

    /// Uma imagem atual de cada tela e janela da lista, com `width` pixels de largura, para a pessoa
    /// reconhecer o que vai gravar. Entrega uma a uma, conforme ficam prontas. Com `snapshot` que ainda tem todas as
    /// fontes pedidas, não consulta o sistema de novo; senão (janela nova, por exemplo) consulta.
    static func thumbnails(for targets: Set<CaptureTarget>, width: Int, snapshot: Snapshot? = nil,
                           deliver: @MainActor (CaptureTarget, CGImage) -> Void) async {
        let content: SCShareableContent
        if let snapshot, snapshot.covers(targets) {
            content = snapshot.content
        } else if let fresh = try? await shareableContent(onScreenOnly: true) {
            content = fresh
        } else {
            return
        }
        let ownApp = content.applications.filter { $0.processID == getpid() }
        var shots: [(CaptureTarget, SCContentFilter)] = content.displays.filter { targets.contains(.display($0.displayID)) }.map {
            // Sem o Foca: o painel aberto por cima não deve aparecer na prévia.
            (.display($0.displayID), SCContentFilter(display: $0, excludingApplications: ownApp, exceptingWindows: []))
        }
        let overlays = StageManager.overlays(in: content)
        for window in content.windows where targets.contains(.window(window.windowID)) && isListed(window) {
            guard !Task.isCancelled else { return }
            let target = CaptureTarget.window(window.windowID)
            // Fotografar a faixa do Organizador Visual devolveria a janela inclinada e ilegível.
            if StageManager.isThumbnail(window.frame, overlays: overlays), let pid = window.owningApplication?.processID,
               let icon = await appIcon(pid) {
                await deliver(target, icon)
            } else {
                shots.append((target, SCContentFilter(desktopIndependentWindow: window)))
            }
        }
        for (target, filter) in shots {
            guard !Task.isCancelled else { return }
            // A área que o filtro captura de fato: numa janela em tela cheia ela difere do `frame` listado.
            let size = filter.contentRect.size
            guard size.width > 0, size.height > 0 else { continue }
            let configuration = SCStreamConfiguration()
            configuration.width = width
            configuration.height = max(1, Int(Double(width) * size.height / size.width))
            // Sem isto o conteúdo sai no tamanho dele, num canto da imagem, em vez de preenchê-la.
            configuration.scalesToFit = true
            configuration.preservesAspectRatio = true
            configuration.showsCursor = false
            if let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration) {
                await deliver(target, image)
            }
        }
    }

    @MainActor
    private static func appIcon(_ pid: pid_t) -> CGImage? {
        NSRunningApplication(processIdentifier: pid)?.icon?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    static func shareableContent(onScreenOnly: Bool) async throws -> SCShareableContent {
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            throw FocaError.message(String(localized: "O Foca precisa de permissão para gravar a tela. Libere em Ajustes do Sistema › Privacidade e Segurança › Gravação de Tela e Áudio do Sistema e abra o Foca de novo."), expected: true)
        }
        do {
            return try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: onScreenOnly)
        } catch {
            throw FocaError.message(String(localized: "Não foi possível listar as telas e janelas: \(error.localizedDescription)"), cause: error)
        }
    }

    @MainActor
    private static func screenNames() -> [CGDirectDisplayID: String] {
        var names: [CGDirectDisplayID: String] = [:]
        for screen in NSScreen.screens {
            if let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID {
                // O macOS dá o nome da tela do Mac em inglês ("Built-in Retina Display"); os monitores têm nome de modelo.
                names[id] = CGDisplayIsBuiltin(id) != 0 ? String(localized: "Tela integrada") : screen.localizedName
            }
        }
        return names
    }
}

struct RecordingConfig: Hashable, Sendable {
    var target: CaptureTarget
    var systemAudio = true
    var microphone: String? = nil  // id de `CaptureSources.Device`; nil = sem microfone
    var camera: String? = nil
    var countdown = 3              // segundos antes de começar; 0 = direto
    var showsOwnApp = false        // as janelas do Foca aparecem no vídeo; muda no meio com `setShowsOwnApp`
    var showsMirror: Bool?
    var maximumQuality = false
    var excludedWindows: Set<CGWindowID> = []  // fora do vídeo mesmo com `showsOwnApp` (ex.: espelho da câmera)

    var startsCountdownDuringSetup: Bool {
        if case .window = target { return false }
        return countdown > 0
    }
}

/// Uma gravação de cada vez. Ao parar, devolve o projeto completo no disco
/// (`screen.mov`, `events.json`, `recording.json` e os opcionais), pronto para o editor.
@MainActor @Observable
final class RecordingSession {
    enum State: Equatable {
        case idle
        case countingDown(Int)
        case warmingUp  // preparando a janela ou ligando a câmera sem contagem
        case recording(since: Date)
        case finishing
    }

    private(set) var state = State.idle
    /// Muda a cada início e cancelamento: um `start` cancelado não mexe no estado de quem veio depois.
    private(set) var id = UUID()
    private(set) var config: RecordingConfig?
    private(set) var hasFrame = false
    var activityOutside: Bool {
        guard !isPaused, let active else { return false }
        return active.events.activityOutside(since: partial?.manifest.pauses.last?.upperBound ?? 0)
    }

    func preview() async -> (png: Data, time: Double)? {
        await active?.engine.preview()
    }

    /// Gravando e parado nas pausas: a captura segue ligada, mas nada vai para os arquivos. Não é um `State` para não
    /// mexer em quem já faz `switch` nele.
    private(set) var isPaused = false
    /// Por que a última gravação parou sozinha (o stream caiu); o que foi gravado até ali fica salvo.
    private(set) var interruption: String?
    /// Passaram 3 s sem som no microfone escolhido (mudo, aparelho errado): a barra de menus avisa. Pausado, volta a false.
    private(set) var microphoneSilent = false
    /// Passaram 3 s sem imagem da câmera escolhida (desconectada, o iPhone recebeu uma ligação): a barra de menus avisa.
    private(set) var cameraStalled = false
    /// Sessão da câmera ativa enquanto grava, para o espelho mostrar o mesmo fluxo sem abrir outra captura.
    var cameraSession: AVCaptureSession? { active?.engine.camera }
    /// Recebe a câmera antes de ela ligar: quem for mostrar a imagem dela (o espelho) se liga nela aqui. Ligar depois,
    /// com a câmera rodando, faz o macOS reconfigurá-la: a imagem para por uns 0,2 s e volta com outra exposição.
    @ObservationIgnored var willStartCamera: ((AVCaptureSession) -> Void)?

    private struct Active {
        let project: Project
        let engine: CaptureEngine
        let events: EventRecorder
        let createdAt: Date
    }

    @ObservationIgnored private var active: Active?
    /// O que está em disco para recuperar a gravação se o app cair (`PartialRecording`); criado antes de a captura ligar,
    /// porque o primeiro quadro pode chegar antes de `active` existir. `pausedViaMouse` e `resumedViaMouse`: por pausa,
    /// na ordem, se começou/terminou pelo menu da foca (uma pausa que acaba no parar não tem entrada em `resumedViaMouse`).
    @ObservationIgnored private var partial: (project: Project, manifest: PartialRecording)?
    @ObservationIgnored private var activity: NSObjectProtocol?  // o Mac não dorme nem apaga a tela gravando
    @ObservationIgnored private var inputsWatch: Task<Void, Never>?
    @ObservationIgnored private var inputsSince = 0.0  // relógio do host: o começo da gravação ou da última volta de uma pausa
    @ObservationIgnored private var tick: Task<Void, Error>?
    @ObservationIgnored private var pausedBefore: TimeInterval = 0  // soma das pausas já terminadas
    @ObservationIgnored private var pausedSince: Date?

    func start(_ config: RecordingConfig, promptForAccessibility: Bool = true) async throws {
        guard state == .idle else { throw FocaError.message(String(localized: "Já existe uma gravação em andamento."), expected: true) }
        try Self.checkFreeSpace(in: Library.folder)
        interruption = nil
        id = UUID()
        self.config = config
        hasFrame = false
        let mine = id
        // A janela precisa sair do Organizador Visual antes de mostrar a contagem e a borda.
        state = config.startsCountdownDuringSetup ? .countingDown(config.countdown) : .warmingUp
        var project: Project?
        var warming: Task<Void, Never>?
        var engine: CaptureEngine?
        let first = ContinuousClock.now + (config.countdown > 0 ? .seconds(1) : .milliseconds(500))
        do {
            let created = try Project.create()
            project = created
            let made = try await CaptureEngine.make(config, project: created) { [weak self] message in
                if self?.id == mine { self?.interrupted(message) }
            }
            engine = made
            try checkNotCancelled(mine)
            if let camera = made.camera { willStartCamera?(camera) }
            // A câmera liga junto com a contagem, para estar pronta (e o editor abrir com ela) no primeiro quadro.
            warming = Task { await made.warmUpCamera() }
            for n in stride(from: config.countdown, to: 0, by: -1) {
                state = .countingDown(n)
                let started = n == config.countdown && config.startsCountdownDuringSetup
                try await wait(until: started ? first : .now + .seconds(1))
                try checkNotCancelled(mine)
            }
            // Sem contagem: meio segundo de animação, para o começo parecer instantâneo enquanto a câmera liga.
            if config.countdown <= 0 { try await wait(until: first) }
            tick = nil
            await warming?.value  // a tela só começa com a câmera mandando imagem
            try checkNotCancelled(mine)
            state = .countingDown(0)  // o número da contagem some antes do primeiro quadro
            if config.showsOwnApp { try await Task.sleep(for: .milliseconds(100)) }  // ele é janela do Foca e entraria no vídeo
            try checkNotCancelled(mine)
            let events = EventRecorder(area: made.area, cursorsFolder: created.cursorsFolder, journal: created.partialEventsURL)
            let createdAt = Date.now
            partial = (created, PartialRecording(createdAt: createdAt, kind: made.kind, pixelsPerPoint: made.pixelsPerPoint,
                                                 hasDesktop: true, displaySize: made.displaySize,
                                                 start: Self.hostNow().seconds, maximumQuality: config.maximumQuality))
            persistPartial()
            events.onNewCursor = { [weak self] cursors in
                guard self?.id == mine else { return }
                self?.partial?.manifest.cursors = cursors
                self?.persistPartial()
            }
            made.onFirstFrame { [weak self] seconds in
                guard let self, self.id == mine, self.partial != nil else { return }
                self.hasFrame = true
                self.partial?.manifest.start = seconds
                self.persistPartial()
            }
            // Só a câmera: não há tela onde cliques e cursor façam sentido.
            if config.target != .camera {
                if promptForAccessibility {
                    AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                }
                events.start()
            }
            do {
                try await made.start()
            } catch {
                _ = events.stop()
                throw error
            }
            if id != mine {  // cancelado enquanto a captura ligava
                _ = events.stop()
                _ = await made.stop(at: Self.hostNow())
                throw CancellationError()
            }
            active = Active(project: created, engine: made, events: events, createdAt: createdAt)
            pausedBefore = 0
            activity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated],
                                                             reason: "Gravando a tela")
            watchInputs(made, microphone: config.microphone != nil, camera: config.camera != nil)
            state = .recording(since: .now)
        } catch {
            await warming?.value
            await engine?.stopCamera()  // desliga a luz da câmera se a contagem foi cancelada
            if let project {
                if partial?.project == project { partial = nil }
                try? FileManager.default.removeItem(at: project.folder)
            }
            try checkNotCancelled(mine)
            tick = nil
            state = .idle
            throw error
        }
    }

    func mark(_ text: String) throws -> RecordingMark {
        guard case .recording = state, hasFrame, !isPaused, var journal = partial else {
            throw FocaError.message("Só dá para marcar com a gravação em curso e o primeiro quadro pronto.")
        }
        let mark = RecordingMark(t: journal.manifest.markTime(at: Self.hostNow().seconds), text: text)
        journal.manifest.marks = (journal.manifest.marks ?? []) + [mark]
        try journal.project.save(journal.manifest)
        partial = journal
        return mark
    }

    func stop() async throws -> Project {
        guard case .recording = state, let active, let journal = partial else { throw FocaError.message(String(localized: "Nenhuma gravação em andamento.")) }
        self.active = nil
        clearRecording()
        state = .finishing
        defer { state = .idle }
        return try await Self.finish(active, manifest: journal.manifest, at: Self.hostNow())
    }

    /// Pausa a gravação: a tela, o som e a câmera deixam de ir para os arquivos até `resume`. `viaMouse`: a pessoa
    /// foi até o menu da foca, e essa ida não conta como mouse "mostrando algo" nos eventos salvos.
    func pause(viaMouse: Bool) {
        guard case .recording = state, !isPaused, active != nil else { return }
        let now = Self.hostNow()
        active?.engine.pause(at: now)
        partial?.manifest.openPause = now.seconds
        partial?.manifest.pausedViaMouse.append(viaMouse)
        persistPartial()
        pausedSince = .now
        isPaused = true
    }

    /// `viaMouse`: continuou pelo menu da foca; a volta da mão ao que fazia não conta como mouse "mostrando algo".
    func resume(viaMouse: Bool) {
        guard case .recording = state, isPaused else { return }
        let now = Self.hostNow()
        active?.engine.resume(at: now)
        if let open = partial?.manifest.openPause {
            partial?.manifest.pauses.append(open..<max(open, now.seconds))
            partial?.manifest.openPause = nil
        }
        partial?.manifest.resumedViaMouse.append(viaMouse)
        persistPartial()
        inputsSince = now.seconds
        if let pausedSince { pausedBefore += Date.now.timeIntervalSince(pausedSince) }
        clearPause()
    }

    /// O tempo gravado até `now`, sem as pausas; só para mostrar na barra de menus.
    func elapsed(at now: Date) -> TimeInterval {
        guard case .recording(let since) = state else { return 0 }
        return now.timeIntervalSince(since) - pausedBefore - (pausedSince.map { now.timeIntervalSince($0) } ?? 0)
    }

    private func clearPause() {
        isPaused = false
        pausedSince = nil
    }

    /// Tudo que a gravação em andamento mantinha: pausa, manifesto de recuperação, vigia do microfone e da câmera e a atividade que
    /// segura o Mac acordado. Em todo caminho que termina.
    private func clearRecording() {
        clearPause()
        partial = nil
        inputsWatch?.cancel()
        inputsWatch = nil
        microphoneSilent = false
        cameraStalled = false
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private func persistPartial() {
        guard let partial else { return }
        do { try partial.project.save(partial.manifest) } catch { log.error("manifesto parcial: \(error.localizedDescription, privacy: .public)") }
    }

    /// Uma vez por segundo vê há quanto tempo o microfone não ouve nada e a câmera não manda imagem.
    private func watchInputs(_ engine: CaptureEngine, microphone: Bool, camera: Bool) {
        guard microphone || camera else { return }
        inputsSince = Self.hostNow().seconds
        inputsWatch = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                let last = await engine.lastInputs()
                guard !Task.isCancelled else { return }
                let now = Self.hostNow().seconds
                microphoneSilent = microphone && Self.isQuiet(last: last.sound, since: inputsSince, now: now, paused: isPaused)
                cameraStalled = camera && Self.isQuiet(last: last.image, since: inputsSince, now: now, paused: isPaused)
            }
        }
    }

    /// Sem som (ou sem imagem) há `limit` s, contando do último ou do começo (da gravação ou da volta de uma pausa), o que
    /// for mais tarde. Pausado não conta.
    nonisolated static func isQuiet(last: Double?, since: Double, now: Double, paused: Bool, limit: Double = 3) -> Bool {
        !paused && now - max(last ?? since, since) >= limit
    }

    /// Abaixo disto a gravação nem começa: uma tela 4K enche 1,2 GB a cada 10 min, e disco cheio no meio perde tempo.
    nonisolated static let minimumFreeSpace: Int64 = 2_000_000_000

    nonisolated static func spaceError(available: Int64) -> FocaError? {
        guard available < minimumFreeSpace else { return nil }
        let free = ByteCountFormatter.string(fromByteCount: available, countStyle: .file)
        return .message(String(localized: "Só há \(free) livres no disco das gravações; o Foca pede pelo menos 2 GB. Uma tela 4K grava cerca de 1,2 GB a cada 10 minutos. Libere espaço e grave de novo."), expected: true)
    }

    /// O espaço livre do volume de `folder` (que pode ainda não existir). Se o sistema não responde, não bloqueia.
    private static func checkFreeSpace(in folder: URL) throws {
        var url = folder
        while !FileManager.default.fileExists(atPath: url.path), url.pathComponents.count > 1 { url.deleteLastPathComponent() }
        guard let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]),
              let free = freeSpace(important: values.volumeAvailableCapacityForImportantUsage, plain: values.volumeAvailableCapacity) else { return }
        if let error = spaceError(available: free) { throw error }
    }

    /// `important` conta também o que o macOS pode apagar para abrir espaço, mas vem 0 fora do APFS (HD externo em exFAT): aí vale `plain`.
    nonisolated static func freeSpace(important: Int64?, plain: Int?) -> Int64? {
        if let important, important > 0 { return important }
        return plain.map(Int64.init) ?? important
    }

    /// Mostra ou esconde as janelas do Foca no vídeo, sem parar a gravação.
    func setShowsOwnApp(_ on: Bool) async {
        config?.showsOwnApp = on
        await active?.engine.setShowsOwnApp(on)
    }

    func setShowsMirror(_ on: Bool) { config?.showsMirror = on }

    /// Para e apaga a gravação em andamento.
    func cancel() {
        switch state {
        case .countingDown, .warmingUp:
            id = UUID()  // `start` vê, apaga a pasta e sai
            tick?.cancel()
            state = .idle
        case .recording:
            guard let active else { return }
            self.active = nil
            clearRecording()
            state = .idle
            Task {
                _ = active.events.stop()
                _ = await active.engine.stop(at: Self.hostNow())
                try? FileManager.default.removeItem(at: active.project.folder)
            }
        case .idle, .finishing:
            break
        }
    }

    private func wait(until deadline: ContinuousClock.Instant) async throws {
        let task = Task { try await Task.sleep(until: deadline, clock: .continuous) }
        tick = task
        try await task.value
    }

    private func checkNotCancelled(_ mine: UUID) throws {
        if id != mine { throw CancellationError() }
    }

    /// O stream parou sem pedirmos: fecha os arquivos para o que foi gravado continuar assistível.
    private func interrupted(_ message: String) {
        guard case .recording = state, let active, let journal = partial else { return }
        self.active = nil
        clearRecording()
        state = .finishing
        Task {
            do {
                _ = try await Self.finish(active, manifest: journal.manifest, at: Self.hostNow())
                interruption = String(localized: "A gravação parou sozinha (\(message)). O que foi gravado até ali foi salvo.")
            } catch {
                interruption = String(localized: "A gravação parou sozinha (\(message)) e não pôde ser salva: \(error.localizedDescription)")
            }
            state = .idle
        }
    }

    private static func finish(_ active: Active, manifest: PartialRecording, at end: CMTime) async throws -> Project {
        let events = active.events.stop()
        let summary = await active.engine.stop(at: end)
        do {
            try await save(active.project, summary: summary, events: events, cursors: active.events.cursorImages,
                           createdAt: active.createdAt, pixelsPerPoint: active.engine.pixelsPerPoint,
                           hasDesktop: true, kind: active.engine.kind,
                           displaySize: active.engine.displaySize, pausedViaMouse: manifest.pausedViaMouse,
                           resumedViaMouse: manifest.resumedViaMouse, marks: manifest.marks ?? [], maximumQuality: manifest.maximumQuality ?? false)
            return active.project
        } catch {
            // Sem nenhum quadro não há o que guardar; com quadros a pasta fica, e `recoverInterrupted` tenta de novo ao abrir.
            guard summary.start != nil else {
                try? FileManager.default.removeItem(at: active.project.folder)
                throw error
            }
            throw FocaError.message(String(localized: "\(error.localizedDescription) Os arquivos ficaram em \(active.project.folder.path); o Foca tenta recuperar a gravação quando abrir de novo."), cause: error)
        }
    }

    /// Refaz `events.json` e `recording.json` das gravações que caíram no meio (app fechado à força, Mac sem bateria):
    /// o `screen.mov` fragmentado abre até o último fragmento. Devolve quantas voltaram; a que não abre fica como está.
    nonisolated static func recoverInterrupted(in folder: URL = Library.folder) async -> Int {
        var recovered = 0
        for project in Library.interrupted(in: folder) {
            guard let manifest = try? project.loadPartial() else { continue }
            let audio = try? await AVURLAsset(url: project.screenURL).loadTracks(withMediaType: .audio)
            var summary = RecordingWriters.Summary(start: CMTime(seconds: manifest.start, preferredTimescale: 1_000_000_000))
            summary.systemAudio = audio?.isEmpty == false
            summary.pauses = manifest.allPauses
            do {
                try await save(project, summary: summary, events: project.loadPartialEvents(), cursors: manifest.cursors,
                               createdAt: manifest.createdAt, pixelsPerPoint: manifest.pixelsPerPoint, hasDesktop: manifest.hasDesktop,
                               kind: manifest.kind, displaySize: manifest.displaySize, pausedViaMouse: manifest.pausedViaMouse,
                               resumedViaMouse: manifest.resumedViaMouse, marks: manifest.marks ?? [], maximumQuality: manifest.maximumQuality ?? false)
                recovered += 1
            } catch {
                log.error("recuperar \(project.name, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        return recovered
    }

    /// Escreve `events.json` e `recording.json` depois que os arquivos de mídia foram fechados. O vídeo da tela vale se
    /// abre com duração, mesmo que o escritor tenha falhado no fim (disco cheio): o fragmentado abre até onde chegou.
    nonisolated static func save(_ project: Project, summary: RecordingWriters.Summary, events: [InputEvent],
                                 cursors: [CursorImage], createdAt: Date, pixelsPerPoint: Double, hasDesktop: Bool,
                                 kind: RecordingInfo.Kind? = nil, displaySize: CGSize? = nil,
                                 pausedViaMouse: [Bool] = [], resumedViaMouse: [Bool] = [], marks: [RecordingMark] = [],
                                 maximumQuality: Bool = false) async throws {
        guard let start = summary.start else {
            throw FocaError.message(String(localized: "Não foi possível salvar a gravação: \(summary.error ?? String(localized: "nenhum quadro da tela foi capturado"))."))
        }
        let asset = AVURLAsset(url: project.screenURL)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let size = try? await track.load(.naturalSize),
              let duration = try? await asset.load(.duration).seconds, duration > 0
        else {
            throw FocaError.message(String(localized: "Não foi possível salvar a gravação: o vídeo da tela não abre (\(summary.error ?? String(localized: "ficou vazio")))."))
        }
        let hasMicrophone = await keepsOptional(project.microphoneURL, closed: summary.microphone)
        let hasCamera = await keepsOptional(project.cameraURL, closed: summary.camera)
        // Eventos no relógio do host: primeiro a ida ao menu, depois as pausas, e só então o alinhamento ao primeiro frame.
        let trimmed = EventRecorder.droppingMenuTrips(events, pauses: summary.pauses, viaMouse: pausedViaMouse,
                                                      resumedViaMouse: resumedViaMouse)
        try project.save(EventRecorder.align(EventRecorder.closingPauses(trimmed, pauses: summary.pauses), start: start.seconds))
        try project.save(RecordingInfo(
            createdAt: createdAt, duration: duration, pixelWidth: Int(size.width), pixelHeight: Int(size.height),
            pixelsPerPoint: pixelsPerPoint, hasSystemAudio: summary.systemAudio, hasMicrophone: hasMicrophone,
            hasCamera: hasCamera, cursors: cursors, hasDesktop: hasDesktop, kind: kind,
            displayPixelWidth: displaySize.map { Int($0.width) }, displayPixelHeight: displaySize.map { Int($0.height) },
            marks: marks.filter { $0.t >= 0 && $0.t < duration }, maximumQuality: maximumQuality))
        try? FileManager.default.removeItem(at: project.partialEventsURL)
        try? FileManager.default.removeItem(at: project.partialInfoURL)
    }

    /// Um arquivo opcional que o escritor não fechou vale se ainda abre; senão é apagado: meio arquivo só atrapalharia o editor.
    private nonisolated static func keepsOptional(_ url: URL, closed: Bool) async -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        if closed { return true }
        if let seconds = try? await AVURLAsset(url: url).load(.duration).seconds, seconds > 0 { return true }
        try? FileManager.default.removeItem(at: url)
        return false
    }

    /// Agora no relógio do host, o mesmo do PTS dos frames e de `NSEvent.timestamp`.
    nonisolated static func hostNow() -> CMTime { CMClockGetTime(CMClockGetHostTimeClock()) }
}
