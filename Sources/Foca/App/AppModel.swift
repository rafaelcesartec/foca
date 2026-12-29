import AppKit
import AVFoundation
import Observation
import os
import SwiftUI

private let log = Logger(subsystem: "app.foca.Foca", category: "app")

enum AppWindow {
    case home, permissions, settings
    case editor(URL)
}

/// Estado e ações do app que não pertencem a uma janela só: gravar, parar, abrir janelas.
@MainActor @Observable
final class AppModel {
    let session = RecordingSession()
    let updater = Updater()
    private(set) var sources = CaptureSources()
    private(set) var hotKeyActive = false
    private(set) var recordingTime = Format.elapsed(0)
    /// Muda quando a biblioteca em disco muda; a janela da biblioteca recarrega.
    private(set) var libraryRevision = 0
    /// O projeto aberto na janela; nil é a página Início. Um só de cada vez: o editor de um projeto não fica vivo atrás de outro.
    var openProject: URL? { didSet { reportActivity() } }
    /// As gravações estão indo para a pasta nova (entre discos é uma cópia, de minutos): nada grava, abre ou sai até acabar.
    private(set) var movingFolder = false
    static let movingError = FocaError.message(String(localized: "Espere a mudança da pasta das gravações terminar."), expected: true)
    /// A página Início mostra os Ajustes no lugar dos projetos (o item Ajustes da barra lateral).
    var showsSettingsAtHome = false

    // `openWindow` só existe dentro de views; elas o entregam aqui assim que aparecem.
    @ObservationIgnored var openWindow: OpenWindowAction?
    @ObservationIgnored private var hotKey: HotKey?
    @ObservationIgnored private var pauseKey: HotKey?
    @ObservationIgnored private let countdownOverlay = CountdownOverlay()
    @ObservationIgnored private let targetHighlight = TargetHighlight()
    @ObservationIgnored private let cameraMirror = CameraMirror()
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var relaunch: Task<Void, Never>?
    @ObservationIgnored private var statusItem: StatusItem?
    @ObservationIgnored private var shownInterruption: String?
    @ObservationIgnored private var currentTarget = CaptureTarget.display(CGMainDisplayID())
    @ObservationIgnored private var sourcesLoaded = false
    @ObservationIgnored private var starting = false
    @ObservationIgnored private var commandListener: DispatchSourceRead?
    @ObservationIgnored private var copying: Set<Project> = []
    @ObservationIgnored private var didLaunchCheck = false
    @ObservationIgnored private var askedSharesUsage = false
    // Reaberto sozinho para ficar leve, a pessoa não abriu nada: não pergunta de novo, sobra o botão.
    @ObservationIgnored private var askedUpdate = CommandLine.arguments.contains(Relaunch.argument)
    /// A recuperação das gravações interrompidas ao abrir; devolve quantas voltaram.
    @ObservationIgnored private var recovery: Task<Int, Never>?

    init() {
        AgentSetup.migrate(defaults: .standard, home: FileManager.default.homeDirectoryForCurrentUser)
        Settings.migrate()
        hotKey = HotKey(keyCode: HotKey.record.keyCode, modifiers: HotKey.record.modifiers) { [weak self] in
            self?.toggle()
        }
        hotKeyActive = hotKey != nil
        pauseKey = HotKey(keyCode: HotKey.pause.keyCode, modifiers: HotKey.pause.modifiers) { [weak self] in
            self?.togglePause(viaMouse: false)
        }
        // Gravando (ou salvando), exportando ou mudando a pasta, o app não pode ser trocado: o atualizador espera.
        updater.isBusy = { [weak self] in self?.session.state != .idle || ExportJob.running > 0 || self?.movingFolder == true }
        updater.found = { [weak self] in self?.askUpdate(manual: $0) }
        updater.start()
        session.willStartCamera = { [cameraMirror] in cameraMirror.prepare($0) }
        cameraMirror.onClose = { [weak self] in self?.setShowsMirror(false) }
        observeState()
        answerOpenRequests()
        Task.detached(priority: .utility) { AgentSetup.apply() }
        recoverInterrupted()
        do { commandListener = try AppChannel.listen(model: self) }
        catch { log.error("Canal do Foca: \(error.localizedDescription, privacy: .public)") }
        NotificationCenter.default.addObserver(forName: ExportJob.runningChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reportActivity() }
        }
        // Com o Dock desligado, o ícone ainda aparece enquanto houver uma janela aberta: abrir ou fechar uma recalcula.
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.willCloseNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in  // depois do fechamento, a janela já sumiu
                    self?.applyDockVisibility()
                    if name == NSWindow.willCloseNotification { self?.lightenIfNoWindow() }
                }
            }
        }
        // O NSApp ainda não terminou de abrir aqui; a política e o ícone na barra valem depois.
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.applyDockVisibility()
                let item = StatusItem(model: self)
                self.statusItem = item
                // Na primeira vez, as opções aparecem sozinhas: o clique na foca grava o que foi escolhido aqui.
                if !CommandLine.arguments.contains(Relaunch.argument), UserDefaults.standard.bool(forKey: SettingsKey.agentSetupComplete),
                   self.savedTarget == nil, CGPreflightScreenCaptureAccess() { item.showPanel() }
            }
        }
    }

    /// Liga ou desliga o Foca no Dock (e no ⌘Tab) quando não há janela aberta, sem fechar nenhuma.
    func setShowsInDock(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: SettingsKey.showsInDock)
        applyDockVisibility()
    }

    /// Janela com título é do app (projeto, editor, ajustes); painéis e sobreposições não contam.
    private var hasWindow: Bool {
        NSApp.windows.contains { ($0.isVisible || $0.isMiniaturized) && $0.styleMask.contains(.titled) }
    }

    /// Só na barra de menus, o Foca fica leve: solta os caches do editor e da biblioteca. O próximo a abrir refaz.
    private func lightenIfNoWindow() {
        guard !hasWindow, session.state == .idle else { return }
        RenderContext.releaseCaches()
        Task {
            await Thumbnails.shared.clear()
            // O que foi solto continua contado no Foca até o macOS apertar; devolve já. Espera o SwiftUI desmontar o editor.
            try? await Task.sleep(for: .seconds(1))
            malloc_zone_pressure_relief(nil, 0)
        }
        relaunch?.cancel()
        relaunch = Task {
            while true {
                try? await Task.sleep(for: Relaunch.idleDelay)
                // Uma janela aberta no meio do caminho chama de novo ao fechar.
                guard !Task.isCancelled, !hasWindow, session.state == .idle else { return }
                if NSApp.windows.contains(where: { $0.isVisible && $0 is NSPanel }) { continue }  // o painel do ícone aberto
                if Relaunch.footprint > Relaunch.heavy { Relaunch.now() }
                return
            }
        }
    }

    private func applyDockVisibility() {
        let always = UserDefaults.standard.object(forKey: SettingsKey.showsInDock) as? Bool ?? true
        let policy: NSApplication.ActivationPolicy = always || hasWindow ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        // Sair do Dock desativa o app por um instante e o macOS manda as janelas dele para trás das de outros
        // apps; ao reativar, só a da frente voltava. Guarda a ordem e traz todas de volta nela.
        let windows = NSApp.orderedWindows.filter(\.isVisible)
        let key = NSApp.keyWindow
        NSApp.setActivationPolicy(policy)
        guard !windows.isEmpty else { return }  // sem janelas, ativar só roubaria o foco do app da frente
        DispatchQueue.main.async {
            NSApp.activate()
            windows.reversed().forEach { $0.orderFront(nil) }
            key?.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: Janelas

    func show(_ window: AppWindow) {
        NSApp.activate()
        let closes = Self.closesProject(openProject, showing: window)
        if closes, ExportJob.running > 0, !Dialogs.confirmInterruptExport() { return }
        switch window {
        case .home, .settings:
            // Os Ajustes moram no Início, na mesma janela: o projeto aberto fecha (o editor salva ao sair).
            openProject = nil
            if case .settings = window { showsSettingsAtHome = true } else { showsSettingsAtHome = false }
            openWindow?(id: "main")
        case .permissions: openWindow?(id: "permissions")
        case .editor(let folder):
            // O projeto já aberto (mesmo por link simbólico) só traz a janela; outro troca o aberto, que salva ao sair.
            guard !movingFolder else { return }
            if openProject == nil || closes {
                openProject = URL(filePath: folder.path, directoryHint: .isDirectory)
            }
            openWindow?(id: "main")
        }
    }

    /// Mostrar `window` fecha o projeto aberto, e com ele a exportação em curso.
    nonisolated static func closesProject(_ open: URL?, showing window: AppWindow) -> Bool {
        guard let open else { return false }
        return switch window {
        case .home, .settings: true
        case .permissions: false
        case .editor(let folder): !EditorContext.same(open, folder.path)
        }
    }

    /// Sair pergunta antes de interromper uma exportação, e espera a gravação ser salva e a pasta acabar de mudar.
    nonisolated static func quit(recording: Bool, exporting: Bool, movingFolder: Bool) -> (asks: Bool, waits: Bool) {
        (exporting, recording || movingFolder)
    }

    /// Por que o `foca open` não pode abrir `window` agora: o agente recebe o motivo, em vez de um alerta na tela da pessoa.
    private func openBlocker(_ window: AppWindow) -> String? {
        if movingFolder { return Self.movingError.localizedDescription }
        guard ExportJob.running > 0, Self.closesProject(openProject, showing: window) else { return nil }
        return "O Foca está exportando o projeto aberto. Espere a exportação terminar para abrir outro."
    }

    /// O `foca open` pede para abrir uma gravação no editor. Só responde quando já dá para abrir janela: antes disso
    /// (o app acabou de abrir) o comando pede de novo.
    private func answerOpenRequests() {
        let center = DistributedNotificationCenter.default()
        center.addObserver(forName: EditorContext.open, object: nil, queue: .main) { [weak self] note in
            guard let token = note.object as? String, let folder = (note.userInfo as? [String: String])?["folder"] else { return }
            MainActor.assumeIsolated {
                guard let self, self.openWindow != nil else { return }
                let window = AppWindow.editor(URL(filePath: folder)), error = self.openBlocker(window)
                if error == nil { self.show(window) }
                let reply = (try? JSONEncoder().encode(error.map { ["error": $0] } ?? [:])) ?? Data("{}".utf8)
                center.postNotificationName(EditorContext.reply, object: token,
                                            userInfo: ["context": String(decoding: reply, as: UTF8.self)], deliverImmediately: true)
            }
        }
    }

    /// Gravações que o app deixou pela metade (caiu, o Mac desligou) voltam para o Início ao abrir.
    private func recoverInterrupted() {
        let recovery = Task.detached(priority: .utility) { await RecordingSession.recoverInterrupted() }
        self.recovery = recovery
        Task {
            let count = await recovery.value
            guard count > 0 else { return }
            libraryRevision += 1
            Dialogs.info(count == 1 ? "1 gravação interrompida foi recuperada. Ela está no Início."
                                    : "\(count) gravações interrompidas foram recuperadas. Elas estão no Início.",
                         title: "Gravação recuperada")
        }
    }

    /// Quando a janela aparece: as permissões uma vez por execução; a pergunta dos dados de uso, até ser feita.
    func launchCheck() {
        if !didLaunchCheck {
            didLaunchCheck = true
            let screen = CGPreflightScreenCaptureAccess()
            log.notice("Permissões ao abrir: tela=\(screen) acessibilidade=\(AXIsProcessTrusted())")
            if !screen && !CommandLine.arguments.contains(Relaunch.argument) { show(.permissions) }
        }
        askSharesUsage()
        askUpdate()
    }

    /// "Quer atualizar?", no meio da tela: uma vez por execução, com a janela aberta e uma versão nova à espera (ao achar a
    /// versão na abertura e quando a janela aparece). Quem diz "Agora não" fica com o botão. `manual`: a pessoa mandou procurar.
    private func askUpdate(manual: Bool = false) {
        guard manual || !askedUpdate, let release = updater.release else { return }
        // A pergunta dos dados de uso vem antes e sozinha: esta fica para a próxima janela aberta.
        if !manual, Telemetry.isConfigured, Telemetry.sharesUsage() == nil { return }
        Task {
            // Como em `askSharesUsage`: espera o fechamento da janela na abertura sem janela se assentar.
            if !manual { try? await Task.sleep(for: .seconds(1)) }
            guard Updater.asks(manual: manual, asked: askedUpdate, hasWindow: hasWindow, busy: updater.isBusy()),
                  manual || !NSApp.windows.contains(where: { $0.isVisible && $0 is NSPanel }) else { return }
            // Fora da fila principal, como em `askSharesUsage`. Com outro aviso na tela, fica para a próxima janela aberta.
            RunLoop.main.perform {
                MainActor.assumeIsolated {
                    // De novo aqui: a versão achada e a janela aberta chegam juntas, e só uma pergunta.
                    guard manual || !self.askedUpdate, NSApp.modalWindow == nil, self.updater.phase == .available else { return }
                    self.askedUpdate = true
                    if Dialogs.askUpdate(release.version) { self.updater.update() }
                }
            }
        }
    }

    /// Uma vez por execução, com a janela aberta: se pode mandar dados anônimos. Vale para quem instala agora (já na primeira
    /// abertura, antes das permissões) e para quem atualiza de uma versão sem a pergunta. Aberto sem janela, pergunta quando
    /// uma abrir; com outro aviso ou o painel de opções na tela, fica para a próxima abertura.
    private func askSharesUsage() {
        guard !askedSharesUsage, Telemetry.isConfigured, Telemetry.sharesUsage() == nil else { return }
        Task {
            // Espera o painel da primeira vez e o fechamento da janela na abertura sem janela se assentarem.
            try? await Task.sleep(for: .seconds(1))
            guard !askedSharesUsage, hasWindow else { return }
            askedSharesUsage = true
            // Nunca no meio de uma gravação (a primeira janela pode abrir depois de um começo pelo atalho).
            guard session.state == .idle, await recovery?.value == 0, NSApp.modalWindow == nil,
                  !NSApp.windows.contains(where: { $0.isVisible && $0 is NSPanel }) else { return }
            // Fora da fila principal: um alerta modal aberto de dentro de uma Task segura todo o resto do MainActor até a resposta.
            RunLoop.main.perform { MainActor.assumeIsolated { Telemetry.setSharesUsage(Dialogs.askSharesUsage()) } }
        }
    }

    // MARK: Gravação

    private var storedTarget: CaptureTarget? {
        UserDefaults.standard.string(forKey: SettingsKey.lastTarget).flatMap(CaptureTarget.init(stored:))
    }

    var savedTarget: CaptureTarget? { storedTarget.flatMap { $0.bounds == nil ? nil : $0 } }

    /// "Nova gravação" da página Início: parado, abre o painel de escolher o que gravar (o do ícone da barra de menus);
    /// em outro estado, o mesmo que o atalho (parar ou cancelar).
    func newRecording() {
        if session.state == .idle { statusItem?.showPanel() } else { toggle() }
    }

    func toggle() {
        switch session.state {
        case .idle: start(storedTarget)
        case .recording: stop()
        case .countingDown, .warmingUp: cancel()
        case .finishing: break
        }
    }

    /// Pausa ou continua a gravação. `viaMouse`: veio pelo menu da foca, não pelo atalho.
    func togglePause(viaMouse: Bool) {
        if session.isPaused { session.resume(viaMouse: viaMouse) } else { session.pause(viaMouse: viaMouse) }
    }

    /// Pelo painel vale o modo mostrado no clique. Pelo atalho ou ícone vale a última escolha salva.
    func start(_ target: CaptureTarget?, confirmedMac: Bool? = nil) {
        guard session.state == .idle, !starting else { return }
        guard !movingFolder else { return Dialogs.error(Self.movingError, title: "Não foi possível gravar") }
        // A tela principal é só uma sugestão no painel. Nunca grave outra fonte sem confirmação.
        guard CGPreflightScreenCaptureAccess(), let target, target.bounds != nil else {
            statusItem?.showPanel()
            return
        }
        let mac = confirmedMac ?? !Settings.recordsOnlyCamera(defaults: .standard)
        starting = true
        UserDefaults.standard.set(target.stored, forKey: SettingsKey.lastTarget)
        Task {
            defer { starting = false }
            do {
                if confirmedMac == nil, !mac {
                    // A lista guardada pode ser velha: sem a câmera, o atalho gravaria o Mac e o som sem a pessoa pedir.
                    let fresh = await refreshSources() == nil ? nil : sources
                    guard Settings.cameraReady(in: fresh, defaults: .standard) else { statusItem?.showPanel(); return }
                } else if !sourcesLoaded {
                    await refreshSources()
                }
                let config = Settings.config(for: target, sources: sources, excludedWindows: [cameraMirror.windowID])
                guard config.target == (mac ? target : .camera) else { statusItem?.showPanel(); return }
                try await begin(config, promptForAccessibility: true)
            } catch is CancellationError {
                // Cancelar a contagem é escolha da pessoa, não erro: só volta ao estado parado.
            } catch {
                Usage.recordingFailed.post(error: error)
                // O alerta modal bloqueia a tarefa que esconderia a contagem ao voltar para .idle.
                stateChanged()
                Dialogs.error(error, title: "Não foi possível gravar")
            }
        }
    }

    func startRecording(_ request: RecordingConfig) async throws {
        guard session.state == .idle, !starting else { throw FocaError.message("Já existe uma gravação em andamento.") }
        guard !movingFolder else { throw Self.movingError }
        starting = true
        defer { starting = false }
        _ = await recovery?.value
        guard Permission.screen.status == .granted else { throw FocaError.message("Libere a gravação de tela para o Foca.") }
        if request.camera != nil && Permission.camera.status != .granted { throw FocaError.message("Libere a câmera para o Foca.") }
        if request.microphone != nil && Permission.microphone.status != .granted { throw FocaError.message("Libere o microfone para o Foca.") }
        try RecordCommand.validate(request, sources: try await CaptureSources.load())
        var config = request
        config.excludedWindows = [cameraMirror.windowID]
        try await begin(config, promptForAccessibility: false)
    }

    private func begin(_ config: RecordingConfig, promptForAccessibility: Bool) async throws {
        targetHighlight.hide()
        currentTarget = config.target
        var config = config
        if config.camera != nil, config.showsMirror == nil { config.showsMirror = showsMirror }
        try await session.start(config, promptForAccessibility: promptForAccessibility)
        Usage.recordingStarted.post(["target": .name(TargetKind(config.target)), "camera": .flag(config.camera != nil),
                                     "microphone": .flag(config.microphone != nil), "system_audio": .flag(config.systemAudio),
                                     "countdown": .number(Double(config.countdown))])
    }

    func stopRecording() async throws -> Project {
        let seconds = session.elapsed(at: .now)
        let project = try await session.stop()
        Usage.recordingFinished.post(["seconds": .number(seconds.rounded())])
        libraryRevision += 1
        return project
    }

    func stop() {
        guard case .recording = session.state else { return }
        let id = session.id
        Task {
            guard session.id == id, case .recording = session.state else { return }
            do {
                let project = try await stopRecording()
                show(.editor(project.folder))
            } catch {
                Usage.recordingFailed.post(error: error)
                Dialogs.error(error, title: "Não foi possível salvar a gravação")
            }
        }
    }

    /// Liga ou desliga as janelas do Foca no vídeo: vale para a próxima gravação e para a que está rodando.
    func setShowsFoca(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: SettingsKey.showsFoca)
        Task { await session.setShowsOwnApp(on) }
    }

    var showsMirror: Bool {
        if session.state != .idle, let shown = session.config?.showsMirror { return shown }
        return UserDefaults.standard.object(forKey: SettingsKey.showsMirror) as? Bool ?? Settings.defaultShowsMirror
    }

    /// Liga ou desliga o espelho da câmera: some ou volta na hora se estiver gravando, e vale para as próximas.
    func setShowsMirror(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: SettingsKey.showsMirror)
        session.setShowsMirror(on)
        guard case .recording = session.state, let camera = session.cameraSession else { return }
        if on { cameraMirror.show(camera, on: displayID(for: currentTarget)) } else { cameraMirror.hide() }
    }

    func cancel() {
        session.cancel()
    }

    /// Antes de o app fechar (⌘Q, Sair do Foca) no meio de uma gravação: salva o que foi gravado, que aparece na
    /// biblioteca. Sem isto os arquivos ficavam sem fechar e a gravação se perdia.
    func finishBeforeQuit() async {
        switch session.state {
        case .recording: _ = try? await session.stop()
        case .countingDown, .warmingUp: session.cancel()
        case .finishing: while session.state == .finishing { try? await Task.sleep(for: .milliseconds(100)) }
        case .idle: break
        }
        while movingFolder { try? await Task.sleep(for: .milliseconds(100)) }
    }

    /// Devolve o conteúdo de onde a lista saiu, para a prévia do painel não consultar o sistema de novo.
    @discardableResult
    func refreshSources() async -> CaptureSources.Snapshot? {
        // Sem a permissão, carregar as fontes dispararia o pedido do sistema fora de hora.
        guard CGPreflightScreenCaptureAccess() else { return nil }
        guard let loaded = try? await CaptureSources.loadWithSnapshot() else { return nil }
        sources = loaded.sources
        sourcesLoaded = true
        return loaded.snapshot
    }

    // MARK: Pasta das gravações

    /// Por que a pasta não pode mudar agora; nil se pode. As gravações são movidas, e uma aberta ou em andamento escreve nela.
    private var recordingsFolderBlocker: String? {
        if session.state != .idle { return String(localized: "Termine a gravação em andamento antes de trocar a pasta.") }
        if openProject != nil { return String(localized: "Volte ao Início, para fechar o projeto aberto no editor, antes de trocar a pasta.") }
        return nil
    }

    /// Pergunta a pasta nova e, se a atual tem gravações, leva todas para ela depois de a pessoa confirmar.
    func chooseRecordingsFolder() async {
        func blocked() -> Bool {
            guard let reason = recordingsFolderBlocker else { return false }
            Dialogs.error(FocaError.message(reason), title: "Não dá para trocar a pasta agora")
            return true
        }
        guard !blocked() else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = Library.folder
        panel.message = String(localized: "Escolha a pasta das gravações")
        panel.prompt = String(localized: "Escolher")
        NSApp.activate()
        let old = Library.folder
        guard Usage.modal(panel.runModal) == .OK, let new = panel.url, new.standardizedFileURL.path != old.standardizedFileURL.path, !blocked() else { return }
        let count = Library.movables(in: old).filter { $0.pathExtension == "foca" }.count
        if count > 0, !Dialogs.confirmMove(count: count, to: new) { return }
        movingFolder = true
        defer { movingFolder = false }
        do {
            // Entre volumes diferentes, mover é copiar: sai do main para a janela não travar.
            try await Task.detached { try Library.move(from: old, to: new) }.value
        } catch {
            movingFolder = false  // antes do alerta, que segura esta tarefa até a resposta
            Dialogs.error(error, title: "Não foi possível trocar a pasta")
            return
        }
        UserDefaults.standard.set(new.path, forKey: SettingsKey.recordingsFolder)
        Library.use(new)
        AgentSetup.apply(previousFolder: old)
        libraryRevision += 1
    }

    // MARK: Biblioteca

    /// Move as gravações para o Lixo, com uma confirmação só (se a pessoa não desligou a pergunta). Uma que falha não
    /// para as outras: o erro aparece uma vez, no fim. Devolve quantas foram.
    @discardableResult
    func trash(_ projects: [Project]) -> Int {
        guard let first = projects.first,
              Dialogs.confirmTrash(count: projects.count, name: first.displayTitle()) else { return 0 }
        var failed = 0
        var firstError: Error?
        for project in projects {
            do { try Library.trash(project) }
            catch {
                failed += 1
                firstError = firstError ?? error
            }
        }
        libraryRevision += 1
        if let firstError {
            Dialogs.error(firstError, title: projects.count == 1 ? "Não foi possível mover para o Lixo"
                : failed == 1 ? "Não foi possível mover 1 projeto para o Lixo"
                : "Não foi possível mover \(failed) projetos para o Lixo")
        }
        return projects.count - failed
    }

    /// Devolve se moveu.
    @discardableResult
    func trash(_ project: Project) -> Bool { trash([project]) == 1 }

    func trashFromCommand(_ project: Project) throws {
        guard !copying.contains(project) else { throw FocaError.message("Espere a cópia terminar antes de mover para o Lixo.") }
        try Library.trash(project)
        libraryRevision += 1
    }

    func copyProject(_ project: Project) async throws -> Project {
        guard copying.insert(project).inserted else { throw FocaError.message("Este projeto já está sendo duplicado.") }
        defer { copying.remove(project) }
        let copy = try await Task.detached { try Library.duplicate(project) }.value
        libraryRevision += 1
        return copy
    }

    /// Outra edição da mesma gravação, ao lado da original; nil se não deu (o erro já apareceu).
    // shortcut: num disco que não é APFS a cópia é de verdade e demora sem mostrar progresso, mostrar quando alguém usar a biblioteca num disco assim.
    func duplicate(_ project: Project) async -> Project? {
        guard !copying.contains(project) else { return nil }
        do {
            return try await copyProject(project)
        } catch {
            Dialogs.error(error, title: "Não foi possível duplicar")
            return nil
        }
    }

    func setTitle(_ project: Project, to title: String) throws {
        try Library.rename(project, to: title)
        libraryRevision += 1
    }

    /// Dá um título à gravação; vazio volta a mostrar a data.
    func rename(_ project: Project, to title: String) {
        do {
            try setTitle(project, to: title)
        } catch {
            Dialogs.error(error, title: "Não foi possível renomear")
        }
    }

    // MARK: Estado da sessão

    private func observeState() {
        withObservationTracking {
            _ = session.state
            _ = session.isPaused
        } onChange: { [weak self] in
            // onChange dispara antes da mudança; o Task só roda depois dela.
            Task { @MainActor in
                self?.stateChanged()
                self?.observeState()
            }
        }
    }

    private func stateChanged() {
        ticker?.cancel()
        statusItem?.show(state: session.state, paused: session.isPaused)
        let interruption = Self.newInterruption(session.interruption, shown: &shownInterruption)
        switch session.state {
        case .countingDown(let n) where n > 0:
            cameraMirror.hide()
            countdownOverlay.show(n, on: displayID(for: currentTarget))
            showBorder(currentTarget)
        case .warmingUp:
            cameraMirror.hide()
            if session.config?.countdown == 0 {
                countdownOverlay.show(nil, on: displayID(for: currentTarget))
                if case .display = currentTarget { showBorder(currentTarget) }
            }
        case .countingDown:
            cameraMirror.hide()
            countdownOverlay.hide()  // 0: a captura vai ligar e o número não pode entrar no vídeo
            targetHighlight.hide()
        case .recording:
            countdownOverlay.hide()
            targetHighlight.hide()
            if let camera = session.cameraSession, showsMirror {
                cameraMirror.show(camera, on: displayID(for: currentTarget))
            } else {
                cameraMirror.hide()
            }
            let paused = session.isPaused
            ticker = Task {
                while !Task.isCancelled {
                    recordingTime = Format.elapsed(session.elapsed(at: .now))
                    statusItem?.show(elapsed: session.microphoneSilent ? String(localized: "Sem som")
                        : session.cameraStalled ? String(localized: "Sem câmera") : recordingTime)
                    if paused { return }  // pausado, o tempo para
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
        case .idle, .finishing:
            countdownOverlay.hide()
            targetHighlight.hide()
            cameraMirror.hide()
            if session.state == .idle { cameraMirror.release() }  // parando, a câmera ainda grava os últimos quadros
            // A gravação parou sozinha (o stream caiu): sem o aviso, só pareceria que voltou ao normal.
            if session.state == .idle, let message = interruption {
                libraryRevision += 1
                Dialogs.error(FocaError.message(message), title: "A gravação foi interrompida")
            }
        }
        reportActivity()
    }

    /// A interrupção que ainda não foi avisada. Uma gravação nova limpa `interruption`, então cair de novo pelo mesmo motivo avisa de novo.
    nonisolated static func newInterruption(_ message: String?, shown: inout String?) -> String? {
        defer { shown = message }
        return message == shown ? nil : message
    }

    /// O que o Foca está fazendo, para o contexto de uma falha (`Telemetry`).
    private func reportActivity() {
        Telemetry.setActivity(Telemetry.activity(recording: session.state != .idle, exporting: ExportJob.running > 0,
                                                 editing: openProject != nil))
    }

    // MARK: Telas e janelas do sistema

    private func displayID(for target: CaptureTarget) -> CGDirectDisplayID {
        switch target {
        case .display(let id):
            return id
        case .window:
            var count: UInt32 = 0
            var ids = [CGDirectDisplayID](repeating: 0, count: 16)
            CGGetActiveDisplayList(16, &ids, &count)
            let displays = ids.prefix(Int(count)).map { (id: $0, bounds: CGDisplayBounds($0)) }
            return target.bounds.flatMap { Geometry.displayID(for: $0, in: displays) } ?? CGMainDisplayID()
        case .camera:
            return CGMainDisplayID()
        }
    }

    // MARK: Borda de luz

    func highlightSavedTarget(_ inside: Bool) {
        guard session.state == .idle, !starting else { return }
        // Antes da primeira lista, respeita “Só a câmera” sem consultar dispositivos ao passar o mouse.
        let mac = Settings.inputs(defaults: .standard, hasCamera: !sourcesLoaded || !sources.cameras.isEmpty).mac
        showBorder(inside && mac ? savedTarget : nil)
    }

    /// Contorna de luz o que vai ser gravado (nil apaga). Some sozinha depois de `seconds`, se dado.
    func highlight(_ target: CaptureTarget?, for seconds: Double? = nil) {
        guard session.state == .idle, !starting else { return }  // começando, a borda é da contagem (`stateChanged`)
        showBorder(target, for: seconds)
    }

    private func showBorder(_ target: CaptureTarget?, for seconds: Double? = nil) {
        guard let target, let rect = screenRect(of: target) else { return targetHighlight.hide() }
        let isWindow = if case .window = target { true } else { false }
        targetHighlight.show(rect, cornerRadius: isWindow ? 12 : 0, for: seconds)
    }

    /// Onde o alvo está na tela, em coordenadas do AppKit; nil se a tela ou a janela sumiu.
    private func screenRect(of target: CaptureTarget) -> CGRect? {
        guard let global = target.bounds, let primary = NSScreen.screens.first else { return nil }
        return Geometry.appKitRect(fromGlobal: global, primaryHeight: primary.frame.height)
    }
}

@MainActor
enum Dialogs {
    static func error(_ error: Error, title: LocalizedStringResource) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: title)
        // As nossas mensagens já são escritas para a pessoa; as do sistema vêm em inglês e técnicas.
        alert.informativeText = error is FocaError
            ? error.localizedDescription
            : String(localized: "Tente de novo. Se continuar acontecendo, feche e abra o Foca.\n\nDetalhe: \(error.localizedDescription)")
        NSApp.activate()
        _ = Usage.modal(alert.runModal)
    }

    static func info(_ message: LocalizedStringResource, title: LocalizedStringResource) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = String(localized: title)
        alert.informativeText = String(localized: message)
        NSApp.activate()
        _ = Usage.modal(alert.runModal)
    }

    /// Fechar o projeto ou sair interrompe a exportação: devolve se a pessoa quer mesmo assim. Esperar é o padrão.
    static func confirmInterruptExport() -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Interromper a exportação?")
        alert.informativeText = String(localized: "O vídeo ainda está sendo exportado. Se você continuar, ele não será salvo.")
        alert.addButton(withTitle: String(localized: "Continuar exportando")).keyEquivalent = "\r"
        alert.addButton(withTitle: String(localized: "Interromper")).hasDestructiveAction = true
        NSApp.activate()
        return Usage.modal(alert.runModal) == .alertSecondButtonReturn
    }

    /// "Foca 1.2.0 disponível": devolve se a pessoa quer atualizar agora.
    static func askUpdate(_ name: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = String(localized: "Foca \(name) disponível")
        alert.informativeText = String(localized: "Quer atualizar agora? O Foca baixa a versão nova e abre de novo sozinho.")
        alert.addButton(withTitle: String(localized: "Atualizar"))
        alert.addButton(withTitle: String(localized: "Agora não")).keyEquivalent = "\u{1b}"  // Esc
        NSApp.activate()
        return Usage.modal(alert.runModal) == .alertFirstButtonReturn
    }

    /// "Ajudar a melhorar o Foca?": devolve se a pessoa aceitou. O botão de ajuda abre a política de privacidade.
    static func askSharesUsage() -> Bool {
        let alert = NSAlert()
        alert.messageText = String(localized: "Ajudar a melhorar o Foca?")
        alert.informativeText = String(localized: "O Foca pode enviar dados anônimos de uso e relatórios de falhas e travamentos. Eles nunca levam a sua tela, a sua voz, nomes de arquivos nem o que você digita. Dá para mudar depois nos Ajustes.")
        alert.addButton(withTitle: String(localized: "Compartilhar"))
        alert.addButton(withTitle: String(localized: "Não compartilhar")).keyEquivalent = "\u{1b}"  // Esc
        let help = PrivacyHelp()
        alert.showsHelp = true
        alert.delegate = help
        NSApp.activate()
        return withExtendedLifetime(help) { Usage.modal(alert.runModal) == .alertFirstButtonReturn }  // o delegate do alerta é fraco
    }

    /// "As N gravações vão junto para a nova pasta."
    static func confirmMove(count: Int, to folder: URL) -> Bool {
        let alert = NSAlert()
        alert.messageText = count == 1 ? String(localized: "A gravação vai junto para a nova pasta.") : String(localized: "As \(count) gravações vão junto para a nova pasta.")
        alert.informativeText = String(localized: "Elas saem de \((Library.folder.path as NSString).abbreviatingWithTildeInPath) e vão para \((folder.path as NSString).abbreviatingWithTildeInPath).")
        alert.addButton(withTitle: String(localized: "Mover"))
        alert.addButton(withTitle: String(localized: "Cancelar")).keyEquivalent = "\u{1b}"  // Esc
        NSApp.activate()
        return Usage.modal(alert.runModal) == .alertFirstButtonReturn
    }

    /// "Mover para o Lixo?" com a caixa "Não perguntar de novo"; a pergunta volta pelos Ajustes. Uma pergunta só para
    /// `count` gravações; `name` é a da única.
    static func confirmTrash(count: Int = 1, name: String, defaults: UserDefaults = .standard) -> Bool {
        guard defaults.object(forKey: SettingsKey.confirmTrash) as? Bool ?? true else { return true }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = count == 1 ? String(localized: "Mover a gravação de \(name) para o Lixo?") : String(localized: "Mover \(count) projetos para o Lixo?")
        alert.informativeText = count == 1
            ? String(localized: "Ela sai dos projetos. Se mudar de ideia, dá para recuperá-la no Lixo do Finder.")
            : String(localized: "Eles saem dos projetos. Se mudar de ideia, dá para recuperá-los no Lixo do Finder.")
        alert.addButton(withTitle: String(localized: "Mover para o Lixo")).hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancelar")).keyEquivalent = "\u{1b}"  // Esc
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = String(localized: "Não perguntar de novo")
        NSApp.activate()
        let confirmed = Usage.modal(alert.runModal) == .alertFirstButtonReturn
        // Só vale se confirmou: marcar a caixa e cancelar não deve fazer a próxima apagar sem perguntar.
        if confirmed, alert.suppressionButton?.state == .on { defaults.set(false, forKey: SettingsKey.confirmTrash) }
        return confirmed
    }
}

private final class PrivacyHelp: NSObject, NSAlertDelegate {
    func alertShowHelp(_ alert: NSAlert) -> Bool {
        NSWorkspace.shared.open(Telemetry.privacyURL)
    }
}

/// O tipo do que se grava, sem o id da tela ou da janela: é o que o `recording_started` leva.
private enum TargetKind: String, CaseIterable {
    case display, window, camera

    init(_ target: CaptureTarget) {
        switch target {
        case .display: self = .display
        case .window: self = .window
        case .camera: self = .camera
        }
    }
}
