import AppKit
import CoreGraphics
import Foundation
import ServiceManagement

// Lógica sem interface da casca do app: preferências e geometria de telas.

/// Chaves do UserDefaults. Os menus (@AppStorage) e o atalho global leem as mesmas.
enum SettingsKey {
    static let systemAudio = "systemAudio"
    static let microphone = "microphone"
    static let camera = "camera"
    static let recordsMac = "recordsMac"          // grava a tela (ou a janela) do Mac; desligada, só a câmera
    static let cameraOn = "cameraOn"              // a chave da câmera; o aparelho escolhido fica em `camera` mesmo desligada
    static let microphoneOn = "microphoneOn"      // idem, para `microphone`
    static let recordingsFolder = "recordingsFolder"  // caminho da pasta das gravações; sem ele, Filmes/Foca
    static let countdown = "countdown"
    static let maximumQuality = "maximumQuality"
    static let lastTarget = "lastTarget"
    static let confirmTrash = "confirmTrash"  // perguntar antes de mover uma gravação para o Lixo
    static let showsFoca = "showsFoca"        // as janelas do Foca aparecem no vídeo
    static let showsInDock = "showsInDock"    // ícone no Dock e no ⌘Tab; desligado, o Foca fica só na barra de menus
    static let appearance = "appearance"      // Claro, Escuro ou Sistema (`AppAppearance`)
    static let showsMirror = "showsMirror"    // o espelho da câmera aparece enquanto grava
    static let agentSkills = "agentSkills"
    static let agentSetupComplete = "agentSetupComplete"
    static let claudeSkill = "claudeSkill"
    static let sharedSkill = "sharedSkill"
    static let codexSkill = "codexSkill"  // instalação anterior à pasta compartilhada
    // "Receber as novidades antes" nos Ajustes: recebe também as versões de pré-lançamento (`make release`, antes do `make promote`).
    static let testChannel = "testChannel"
    // Só no build local, sem controle na tela: `defaults write app.foca.Foca.dev fakeUpdate 9.9.9` finge uma versão nova.
    static let fakeUpdate = "fakeUpdate"
    static let sharesUsage = "sharesUsage"    // manda dados anônimos de uso e de falhas (`Telemetry`); ausente: nunca perguntado
}

/// Abrir o Foca ao iniciar o Mac (Ajustes do Sistema > Geral > Itens de Início). Quem guarda a escolha é o macOS,
/// não as preferências do Foca: a pessoa também pode mudar por lá.
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Liga ou desliga. Se o macOS pedir a aprovação da pessoa, abre os Ajustes do Sistema no lugar certo.
    static func set(_ on: Bool) throws {
        if on {
            try SMAppService.mainApp.register()
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    /// Se o macOS abriu o Foca sozinho, ao iniciar a sessão: aí ele vai direto para a barra de menus, sem janela.
    @MainActor static var launchedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent, event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}

/// Um Foca de cada vez: o segundo trataria a gravação em andamento do primeiro como interrompida e apagaria os arquivos de
/// recuperação dela. Digitar `foca` sem comando ou abrir o app do `.dmg` criava esse segundo.
enum SingleInstance {
    static var lock: URL { Telemetry.support.appending(path: "foca.lock") }

    /// Segura a trava até o processo acabar (o sistema a solta mesmo se ele cair). Falso: já há um Foca aberto.
    static func claim(_ lock: URL = lock) -> Bool {
        try? FileManager.default.createDirectory(at: lock.deletingLastPathComponent(), withIntermediateDirectories: true)
        let file = open(lock.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard file >= 0 else { return true }  // sem como travar, abre como sempre abriu
        if flock(file, LOCK_EX | LOCK_NB) == 0 { return true }
        let taken = errno == EWOULDBLOCK
        close(file)
        return !taken
    }

    /// Traz para a frente o Foca que já está aberto, com a janela dele, como um clique no ícone.
    static func showOther() {
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        guard let app = others.first(where: { $0.processIdentifier != getpid() })?.bundleURL else { return }
        _ = try? Process.run(URL(filePath: "/usr/bin/open"), arguments: ["-a", app.path])
    }
}

/// O Foca fica o dia todo na barra de menus. Fechado o editor, o macOS não pega de volta tudo o que ele usou (memória
/// salpicada, quadros que os frameworks guardam): parado e pesado, ele abre de novo, limpo, e sai.
enum Relaunch {
    /// Aberto pelo próprio Foca para ficar leve: vai direto para a barra, sem janela, como ao iniciar o Mac.
    static let argument = "--leve"
    /// Recém-aberto, o Foca usa uns 50 MB; acima disso, depois de um editor, vale reabrir.
    static let heavy = 100 * 1024 * 1024
    static let idleDelay = Duration.seconds(120)

    /// A memória do processo como o Monitor de Atividade mostra.
    static var footprint: Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint) : 0
    }

    /// Abre outra cópia do app quando esta terminar de sair (duas ao mesmo tempo brigariam pelo atalho) e sai. `quiet`: volta
    /// só para a barra de menus, sem janela (para ficar leve); sem ele, abre como a pessoa abriria (trocar o idioma).
    /// `path`: o app a abrir; só difere do atual quando uma atualização o trocou de lugar.
    @MainActor static func now(quiet: Bool = true, path: String = Bundle.main.bundlePath) {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        let open = quiet ? "exec /usr/bin/open -g -a \"$0\" --args \(argument)" : "exec /usr/bin/open -a \"$0\""
        process.arguments = ["-c", "while kill -0 \(getpid()) 2>/dev/null; do sleep 0.1; done; \(open)", path]
        guard (try? process.run()) != nil else { return }
        NSApp.terminate(nil)
    }
}


enum Settings {
    static let defaultSystemAudio = true
    static let defaultRecordsMac = true
    static let defaultShowsMirror = true
    static let defaultAgentSkills = AgentSetup.Scope.everywhere
    static let defaultCountdown = 3
    static let countdownOptions = [0, 3, 5]

    enum Input { case mac, camera }

    /// O que vai ser gravado do Mac e da câmera: nunca nenhum dos dois, e sem câmera conectada, só o Mac.
    static func inputs(mac: Bool, camera: Bool, hasCamera: Bool) -> (mac: Bool, camera: Bool) {
        guard hasCamera else { return (true, false) }
        return mac || camera ? (mac, camera) : (true, false)
    }

    static func inputs(defaults: UserDefaults, hasCamera: Bool) -> (mac: Bool, camera: Bool) {
        inputs(mac: defaults.object(forKey: SettingsKey.recordsMac) as? Bool ?? defaultRecordsMac,
               camera: defaults.bool(forKey: SettingsKey.cameraOn), hasCamera: hasCamera)
    }

    /// “Só a câmera” salvo: o Mac desligado de propósito.
    static func recordsOnlyCamera(defaults: UserDefaults) -> Bool {
        !(defaults.object(forKey: SettingsKey.recordsMac) as? Bool ?? defaultRecordsMac)
    }

    /// Só vale o aparelho escolhido ou, sem escolha salva, o primeiro disponível.
    static func cameraReady(in sources: CaptureSources?, defaults: UserDefaults) -> Bool {
        guard defaults.bool(forKey: SettingsKey.cameraOn), let cameras = sources?.cameras, !cameras.isEmpty else { return false }
        let saved = defaults.string(forKey: SettingsKey.camera) ?? ""
        return saved.isEmpty || cameras.contains { $0.id == saved }
    }

    /// As chaves depois de mudar uma: desligar o Mac liga a câmera e desligar a câmera liga o Mac.
    static func switching(_ input: Input, to on: Bool, mac: Bool, camera: Bool) -> (mac: Bool, camera: Bool) {
        switch input {
        case .mac: (on, on ? camera : true)
        case .camera: (on ? mac : true, on)
        }
    }

    /// O aparelho salvo; sem escolha, ou se ele sumiu (desconectado), o primeiro da lista, que é o padrão do sistema; nil sem nenhum.
    static func device(_ id: String, in list: [CaptureSources.Device]) -> String? {
        list.contains { $0.id == id } ? id : list.first?.id
    }

    /// Preferências de antes das chaves: câmera e microfone já escolhidos ficam ligados. Roda ao abrir o app.
    static func migrate(defaults: UserDefaults = .standard) {
        for (on, device) in [(SettingsKey.cameraOn, SettingsKey.camera), (SettingsKey.microphoneOn, SettingsKey.microphone)]
        where defaults.object(forKey: on) == nil {
            defaults.set(!(defaults.string(forKey: device) ?? "").isEmpty, forKey: on)
        }
    }

    /// Monta a configuração de gravação a partir das preferências. `target` é a tela ou janela do Mac: com o Mac
    /// desligado, grava só a câmera. Um microfone ou câmera salvo que não existe mais (dispositivo desconectado)
    /// vira o primeiro da lista (o padrão do sistema), e a gravação não falha.
    static func config(for target: CaptureTarget, sources: CaptureSources, excludedWindows: Set<CGWindowID> = [],
                       defaults: UserDefaults = .standard) -> RecordingConfig {
        let on = inputs(defaults: defaults, hasCamera: !sources.cameras.isEmpty)
        return RecordingConfig(
            target: on.mac ? target : .camera,
            systemAudio: on.mac && (defaults.object(forKey: SettingsKey.systemAudio) as? Bool ?? defaultSystemAudio),
            microphone: defaults.bool(forKey: SettingsKey.microphoneOn)
                ? device(defaults.string(forKey: SettingsKey.microphone) ?? "", in: sources.microphones) : nil,
            camera: on.camera ? device(defaults.string(forKey: SettingsKey.camera) ?? "", in: sources.cameras) : nil,
            countdown: defaults.object(forKey: SettingsKey.countdown) as? Int ?? defaultCountdown,
            showsOwnApp: on.mac && target.isDisplay && defaults.bool(forKey: SettingsKey.showsFoca),
            maximumQuality: on.mac && defaults.bool(forKey: SettingsKey.maximumQuality),
            excludedWindows: excludedWindows
        )
    }
}

extension CaptureTarget {
    var isDisplay: Bool {
        if case .display = self { return true }
        return false
    }

    /// A mesma área valida a fonte antes de gravar e posiciona o contorno.
    var bounds: CGRect? {
        switch self {
        case .display(let id):
            // Uma tela desconectada pode devolver -1 e o ID nulo representa a principal.
            guard id != kCGNullDirectDisplay, CGDisplayIsActive(id) > 0 else { return nil }
            return CGDisplayBounds(id)
        case .window(let id):
            let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]]
            return (info?.first?[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0 as CFDictionary) }
        case .camera: return nil
        }
    }

    /// Forma textual para guardar a última fonte no UserDefaults.
    var stored: String {
        switch self {
        case .display(let id): "display:\(id)"
        case .window(let id): "window:\(id)"
        case .camera: "camera"  // não é uma escolha do painel: `init(stored:)` não o lê de volta
        }
    }

    /// Área e câmera, das versões de antes, não existem mais: viram nil e o painel volta para a tela.
    init?(stored: String) {
        let parts = stored.split(separator: ":", omittingEmptySubsequences: false)
        switch (parts.first, parts.count) {
        case ("display", 2): guard let id = UInt32(parts[1]) else { return nil }; self = .display(id)
        case ("window", 2): guard let id = UInt32(parts[1]) else { return nil }; self = .window(id)
        default: return nil
        }
    }
}

enum Geometry {
    /// De coordenadas globais do CoreGraphics (origem no topo da tela principal) para as do AppKit (origem embaixo).
    static func appKitRect(fromGlobal rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    static func rect(from a: CGPoint, to b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// A tela que mais contém `bounds` (ambos no espaço global do CoreGraphics, origem no topo).
    static func displayID(for bounds: CGRect, in displays: [(id: CGDirectDisplayID, bounds: CGRect)]) -> CGDirectDisplayID? {
        func area(_ d: (id: CGDirectDisplayID, bounds: CGRect)) -> CGFloat {
            let r = d.bounds.intersection(bounds)
            return r.isNull ? 0 : r.width * r.height
        }
        guard let best = displays.max(by: { area($0) < area($1) }), area(best) > 0 else { return nil }
        return best.id
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    static func screen(for id: CGDirectDisplayID) -> NSScreen? {
        screens.first { $0.displayID == id }
    }
}
