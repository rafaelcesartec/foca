import Foundation

enum RecordCommand {
    case status, sources, start(RecordingConfig)
    case mark(UUID, String), preview(UUID), pause(UUID), resume(UUID), stop(UUID), cancel(UUID, discard: Bool)

    init(_ args: [String]) throws {
        if args == ["status"] { self = .status; return }
        if args == ["sources"] { self = .sources; return }
        if args.first == "start" {
            let usage = FocaError.message("Use: foca record start (--window ID | --display ID | --camera-only ID) [--countdown 0|3|5] [--maximum-quality on|off] [--microphone ID] [--camera ID] [--system-audio on|off] [--show-foca on|off] [--mirror on|off]")
            var options = [String: String]()
            var rest = args.dropFirst()
            while let key = rest.popFirst() {
                guard ["--window", "--display", "--camera-only", "--countdown", "--microphone", "--camera", "--system-audio", "--show-foca", "--mirror", "--maximum-quality"].contains(key),
                      options[key] == nil, let value = rest.popFirst(), !value.isEmpty, !value.hasPrefix("--") else { throw usage }
                options[key] = value
            }
            let targets = ["--window", "--display", "--camera-only"].filter { options[$0] != nil }
            guard targets.count == 1, let option = targets.first, let value = options[option],
                  let countdown = Int(options["--countdown"] ?? "0"), Settings.countdownOptions.contains(countdown),
                  ["--system-audio", "--show-foca", "--mirror", "--maximum-quality"].allSatisfy({ ["on", "off"].contains(options[$0] ?? "off") })
            else { throw usage }
            let target: CaptureTarget
            if option == "--camera-only" {
                guard options["--camera"] == nil, options["--system-audio"] != "on", options["--maximum-quality"] != "on" else { throw usage }
                target = .camera
            } else {
                guard let id = UInt32(value), id > 0 else { throw usage }
                target = option == "--display" ? .display(id) : .window(id)
            }
            let camera = options["--camera"] ?? options["--camera-only"]
            guard options["--mirror"] == nil || camera != nil, options["--show-foca"] == nil || option == "--display" else { throw usage }
            self = .start(RecordingConfig(target: target, systemAudio: options["--system-audio"] == "on",
                                          microphone: options["--microphone"], camera: camera, countdown: countdown,
                                          showsOwnApp: options["--show-foca"] == "on", showsMirror: options["--mirror"].map { $0 == "on" },
                                          maximumQuality: options["--maximum-quality"] == "on"))
            return
        }
        let usage = FocaError.message("Use: foca record status | sources | start | preview <sessão> <saída.png> | mark <sessão> <texto> | pause, resume, stop ou cancel <sessão> [--discard]")
        guard args.count >= 2, let id = UUID(uuidString: args[1]) else { throw usage }
        switch (args[0], args.count) {
        case ("mark", 3):
            let text = args[2].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, text.count <= 80, !text.contains(where: \.isNewline), text.utf8.count <= 1024 else {
                throw FocaError.message("Use uma linha de até 80 caracteres e 1024 bytes.")
            }
            self = .mark(id, text)
        case ("preview", 3) where args[2].lowercased().hasSuffix(".png"): self = .preview(id)
        case ("pause", 2): self = .pause(id)
        case ("resume", 2): self = .resume(id)
        case ("stop", 2): self = .stop(id)
        case ("cancel", 2): self = .cancel(id, discard: false)
        case ("cancel", 3) where args[2] == "--discard": self = .cancel(id, discard: true)
        default: throw usage
        }
    }

    static func validate(_ config: RecordingConfig, sources: CaptureSources) throws {
        let available = switch config.target {
        case .window(let id): sources.windows.contains { $0.id == id }
        case .display(let id): sources.displays.contains { $0.id == id }
        case .camera: config.camera != nil
        }
        guard available else { throw FocaError.message("Tela ou janela indisponível. Confira foca record sources.") }
        if let id = config.camera, !sources.cameras.contains(where: { $0.id == id }) {
            throw FocaError.message("Câmera indisponível. Confira foca record sources.")
        }
        if let id = config.microphone, !sources.microphones.contains(where: { $0.id == id }) {
            throw FocaError.message("Microfone indisponível. Confira foca record sources.")
        }
    }

    @MainActor
    func run(on model: AppModel) async throws -> [String: Any] {
        let session = model.session
        func check(_ id: UUID, counting: Bool = false) throws {
            guard session.id == id else { throw FocaError.message("Sessão diferente. Confira foca record status.") }
            switch session.state {
            case .recording: return
            case .warmingUp, .countingDown: if counting { return }
            default: break
            }
            throw FocaError.message("A sessão não está gravando. Confira foca record status.")
        }
        switch self {
        case .status: break
        case .sources:
            guard Permission.screen.status == .granted else { throw FocaError.message("Libere a gravação de tela para o Foca.") }
            return FocaCommand.sourceReport(try await CaptureSources.load())
        case .start(let config):
            try await model.startRecording(config)
            let id = session.id
            let deadline = ContinuousClock.now + .seconds(8)
            while !session.hasFrame {
                try check(id)
                guard ContinuousClock.now < deadline else {
                    throw FocaError.message("Ainda sem quadro na sessão \(id). Confira foca record status antes de continuar.")
                }
                try await Task.sleep(for: .milliseconds(40))
            }
            try check(id)
        case .pause(let id):
            try check(id)
            session.pause(viaMouse: false)
        case .resume(let id):
            try check(id)
            session.resume(viaMouse: false)
        case .mark(let id, let text):
            try check(id)
            let mark = try session.mark(text)
            return ["session": id.uuidString, "time": mark.t, "text": mark.text]
        case .preview(let id):
            try check(id)
            guard let frame = await session.preview() else { throw FocaError.message("Ainda não há quadro disponível para a prévia.") }
            try check(id)
            return ["session": id.uuidString, "time": frame.time, "paused": session.isPaused, "png": frame.png]
        case .stop(let id):
            try check(id)
            let project = try await model.stopRecording()
            return ["status": "saved", "session": id.uuidString, "recording": project.name, "folder": project.folder.path]
        case .cancel(let id, let discard):
            try check(id, counting: true)
            if case .recording = session.state, !discard {
                throw FocaError.message("A gravação começou. Use stop para salvar ou confirme o descarte com cancel <sessão> --discard.")
            }
            model.cancel()
            return ["status": "cancelled", "session": id.uuidString]
        }
        return Self.status(of: session)
    }

    @MainActor
    static func status(of session: RecordingSession) -> [String: Any] {
        var report: [String: Any] = [:]
        var permissions = FocaCommand.permissionReport { $0.status }
        permissions["process"] = "app"
        report["permissions"] = permissions
        var warnings: [String] = []
        if session.activityOutside { warnings.append("activity_outside_capture") }
        if session.microphoneSilent { warnings.append("microphone_silent") }
        if session.cameraStalled { warnings.append("camera_stalled") }
        if let reason = session.interruption {
            warnings.append("interrupted")
            report["interruption"] = reason
        }
        report["warnings"] = warnings
        switch session.state {
        case .idle:
            report["status"] = "idle"
            return report
        case .warmingUp: report["status"] = "preparing"
        case .countingDown(let n):
            report["status"] = "countdown"
            report["countdown"] = n
        case .recording: report["status"] = session.isPaused ? "paused" : "recording"
        case .finishing: report["status"] = "finishing"
        }
        report["session"] = session.id.uuidString
        report["ready"] = session.hasFrame
        report["elapsed"] = session.elapsed(at: .now)
        if let config = session.config {
            report["target"] = config.target.stored
            report["maximumQuality"] = config.maximumQuality
            report["camera"] = config.camera
            report["microphone"] = config.microphone
            report["systemAudio"] = config.systemAudio
            report["showsFoca"] = config.showsOwnApp
            report["showsMirror"] = config.showsMirror
        }
        return report
    }
}
