import Foundation

/// Preferências para as próximas gravações pelo painel ou atalho. A CLI só muda as chaves explícitas.
enum SettingsCommand {
    static func report(_ defaults: UserDefaults = .standard) -> [String: Any] {
        func flag(_ key: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: key) as? Bool ?? fallback
        }
        return [
            SettingsKey.countdown: defaults.object(forKey: SettingsKey.countdown) as? Int ?? Settings.defaultCountdown,
            SettingsKey.maximumQuality: defaults.bool(forKey: SettingsKey.maximumQuality),
            SettingsKey.showsFoca: defaults.bool(forKey: SettingsKey.showsFoca),
            SettingsKey.showsMirror: flag(SettingsKey.showsMirror, Settings.defaultShowsMirror),
            SettingsKey.systemAudio: flag(SettingsKey.systemAudio, Settings.defaultSystemAudio),
            SettingsKey.recordsMac: flag(SettingsKey.recordsMac, Settings.defaultRecordsMac),
            SettingsKey.cameraOn: defaults.bool(forKey: SettingsKey.cameraOn),
            SettingsKey.microphoneOn: defaults.bool(forKey: SettingsKey.microphoneOn),
            SettingsKey.camera: defaults.string(forKey: SettingsKey.camera) ?? "",
            SettingsKey.microphone: defaults.string(forKey: SettingsKey.microphone) ?? "",
            SettingsKey.lastTarget: defaults.string(forKey: SettingsKey.lastTarget) ?? "",
            SettingsKey.appearance: AppAppearance(stored: defaults.string(forKey: SettingsKey.appearance)).rawValue,
            SettingsKey.showsInDock: flag(SettingsKey.showsInDock, true),
        ]
    }

    static func changes(_ args: [String], sources: CaptureSources, defaults: UserDefaults = .standard) throws -> [String: Any] {
        let usage = FocaError.message("Use: foca settings set <chave> <valor> [<chave> <valor>…]. Veja: foca settings")
        guard args.first == "set", args.count >= 3, !args.count.isMultiple(of: 2) else { throw usage }
        var values: [String: Any] = [:]
        for i in stride(from: 1, to: args.count, by: 2) {
            let key = args[i], value = args[i + 1]
            guard values[key] == nil else { throw FocaError.message("Ajuste repetido: \(key).") }
            switch key {
            case SettingsKey.countdown:
                guard let seconds = Int(value), Settings.countdownOptions.contains(seconds) else {
                    throw FocaError.message("Contagem inválida. Use 0, 3 ou 5.")
                }
                values[key] = seconds
            case SettingsKey.appearance:
                guard let appearance = AppAppearance(rawValue: value) else { throw FocaError.message("Use system, light ou dark.") }
                values[key] = appearance.rawValue
            case SettingsKey.camera, SettingsKey.microphone:
                let devices = key == SettingsKey.camera ? sources.cameras : sources.microphones
                guard value == "default" || devices.contains(where: { $0.id == value }) else {
                    throw FocaError.message("Dispositivo indisponível. Confira foca record sources.")
                }
                values[key] = value == "default" ? "" : value
            case SettingsKey.lastTarget:
                guard let target = CaptureTarget(stored: value) else { throw FocaError.message("Use display:ID ou window:ID.") }
                try RecordCommand.validate(RecordingConfig(target: target), sources: sources)
                values[key] = target.stored
            case SettingsKey.maximumQuality, SettingsKey.systemAudio, SettingsKey.showsMirror, SettingsKey.showsFoca, SettingsKey.showsInDock,
                 SettingsKey.recordsMac, SettingsKey.cameraOn, SettingsKey.microphoneOn:
                guard ["on", "off"].contains(value) else { throw FocaError.message("Use on ou off para \(key).") }
                values[key] = value == "on"
            default: throw FocaError.message("Ajuste indisponível: \(key). Veja: foca settings")
            }
        }
        if values[SettingsKey.microphoneOn] as? Bool == true, sources.microphones.isEmpty {
            throw FocaError.message("Nenhum microfone disponível.")
        }
        let mac = values[SettingsKey.recordsMac] as? Bool, camera = values[SettingsKey.cameraOn] as? Bool
        if mac != nil || camera != nil {
            if mac == false && camera == false { throw FocaError.message("Escolha o Mac ou a câmera para gravar.") }
            if (mac == false || camera == true) && sources.cameras.isEmpty { throw FocaError.message("Nenhuma câmera disponível.") }
            let currentMac = defaults.object(forKey: SettingsKey.recordsMac) as? Bool ?? Settings.defaultRecordsMac
            let currentCamera = defaults.bool(forKey: SettingsKey.cameraOn)
            let next = if let mac {
                Settings.switching(.mac, to: mac, mac: currentMac, camera: camera ?? currentCamera)
            } else {
                Settings.switching(.camera, to: camera ?? currentCamera, mac: currentMac, camera: currentCamera)
            }
            values[SettingsKey.recordsMac] = next.mac
            values[SettingsKey.cameraOn] = next.camera
        }
        return values
    }

    @MainActor
    static func run(_ args: [String], on model: AppModel) async throws -> [String: Any] {
        if !args.isEmpty {
            let needsDevices = stride(from: 1, to: args.count - 1, by: 2).contains { i in
                switch args[i] {
                case SettingsKey.camera, SettingsKey.microphone: args[i + 1] != "default"
                case SettingsKey.cameraOn, SettingsKey.microphoneOn: args[i + 1] == "on"
                case SettingsKey.recordsMac: args[i + 1] == "off"
                case SettingsKey.lastTarget: true
                default: false
                }
            }
            var sources = CaptureSources()
            if needsDevices {
                guard Permission.screen.status == .granted else { throw FocaError.message("Libere a gravação de tela para consultar as fontes.") }
                sources = try await CaptureSources.load()
            }
            let values = try changes(args, sources: sources)
            for (key, value) in values {
                if key == SettingsKey.showsInDock, let on = value as? Bool {
                    model.setShowsInDock(on)
                } else {
                    UserDefaults.standard.set(value, forKey: key)
                }
            }
            if values[SettingsKey.appearance] != nil { AppAppearance.applyStored() }
        }
        var result = report()
        result["recordingsFolder"] = Library.folder.path
        return result
    }
}
