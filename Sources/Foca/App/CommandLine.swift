import AppKit
import AVFoundation
import Foundation

/// Ponto de entrada: com um subcomando (`Foca export …`), roda sem janela e sai; sem, abre o app.
@main
enum Main {
    static func main() {
        // Pelo link ~/.local/bin/foca o Bundle.main não acha o .app: as preferências (pasta, idioma) viram outro
        // domínio. Roda de novo pelo caminho real, antes de ler qualquer preferência.
        if let path = Bundle.main.executablePath, case let real = URL(filePath: path).resolvingSymlinksInPath().path, real != path {
            execv(real, CommandLine.unsafeArgv)
        }
        let arguments = Array(CommandLine.arguments.dropFirst())
        // O app e o comando `foca` são este executável: os dois leem a pasta das gravações das mesmas preferências.
        Library.use(UserDefaults.standard.string(forKey: SettingsKey.recordingsFolder).map { URL(filePath: $0, directoryHint: .isDirectory) })
        // O macOS passa "-psn_…" e opções "-Chave valor" ao abrir o app pelo Finder: isso não é comando.
        guard FocaCommand.isCommand(arguments.first) else {
            guard SingleInstance.claim() else {
                if !arguments.contains(Relaunch.argument) { SingleInstance.showOther() }
                return
            }
            return FocaApp.main()
        }
        Task { @MainActor in
            let code = await FocaCommand.run(arguments)
            exit(code)
        }
        dispatchMain()
    }
}

extension FocaCommand {
    /// Sem argumento, ou com uma opção "-…", é o app abrindo (o macOS passa "-psn_…" e "-Chave valor" pelo Finder);
    /// as opções de ajuda e de versão são comando.
    static func isCommand(_ first: String?) -> Bool {
        guard let first else { return false }
        return !first.hasPrefix("-") || ["-h", "--help", "-v", "--version"].contains(first)
    }

    /// "foca 0.2.1": só a versão deste executável.
    static func versionLine(_ info: [String: Any]? = Bundle.main.infoDictionary) -> String {
        "foca \(info?["CFBundleShortVersionString"] as? String ?? "?")"
    }
}

/// O comando `foca`, para agentes (Claude Code, Codex) e scripts editarem e exportarem gravações sem abrir o
/// app. Respostas em JSON na saída padrão; mensagens e erros em português na saída de erro. Ver docs/comando-foca.md.
enum FocaCommand {
    @MainActor
    static func run(_ arguments: [String]) async -> Int32 {
        do {
            try await dispatch(arguments)
            return 0
        } catch let error as FocaError {
            fail(error.localizedDescription)
            return 1
        } catch {
            fail(error.localizedDescription)
            return 1
        }
    }

    /// Os marcadores no tempo do vídeo editado, com o nome quando têm: o que o `foca timeline` e o `foca marker` devolvem.
    private static func markers(_ edits: Edits, _ marks: [RecordingMark]) -> [[String: Any]] {
        edits.markerPositions(marks).map { mark in
            var item: [String: Any] = ["t": MarkerCommand.seconds(mark.t), "original": MarkerCommand.seconds(mark.original)]
            item["text"] = mark.text
            return item
        }
    }

    @MainActor
    private static func dispatch(_ arguments: [String]) async throws {
        let command = arguments[0], rest = Array(arguments.dropFirst())
        try checkOptions(command, rest)
        switch command {
        case "help", "--help", "-h":
            print(usage)
        case "version", "--version", "-v":
            print(versionLine())
        case "record":
            let action = try RecordCommand(rest)
            var reply = try await AppChannel.send(arguments)
            if case .preview = action {
                guard let png = reply.removeValue(forKey: "png") as? Data else { throw FocaError.message("Prévia indisponível.") }
                let url = file(rest[2])
                try png.write(to: url, options: .withoutOverwriting)
                reply["file"] = url.path
            }
            output(reply, precise: reply["time"] != nil)
        case "project", "settings":
            output(try await AppChannel.send(arguments))
        case "permissions":
            guard rest.isEmpty else { throw FocaError.message("Use: foca permissions") }
            output(permissionReport { $0.status })
        case "sources":
            guard rest.isEmpty else { throw FocaError.message("Use: foca sources") }
            guard Permission.screen.status == .granted else {
                throw FocaError.message("Este comando precisa de acesso à gravação de tela. Confira Privacidade e Segurança nos Ajustes do Sistema.")
            }
            output(sourceReport(try await CaptureSources.load()))
        case "list":
            let items = try LibraryItem.list(await LibraryItem.loadAll(), options: rest)
            output(items.compactMap { item -> [String: Any]? in
                let project = item.project
                guard let info = item.info else { return nil }
                return entryFields(item.entry).merging(["name": project.name, "folder": project.folder.path, "duration": info.duration,
                                                     "camera": info.hasCamera, "microphone": info.hasMicrophone]) { $1 }
            })
        case "info":
            let (project, info, events, edits) = try open(rest)
            let size = RenderLayout.outputSize(edits.export, aspect: edits.frame.aspect, original: info.originalSize)
            // O tamanho e o fps do vídeo exportado: uma animação feita assim encaixa 1:1. O GIF não tem: o `GIFFit` escolhe ao exportar.
            var exported: [String: Any] = ["format": edits.export.format.rawValue]
            if edits.export.format == .mp4 { exported.merge(["width": Int(size.width), "height": Int(size.height), "fps": edits.export.fps, "maximumQuality": edits.export.maximumQuality]) { $1 } }
            let edited: [String: Any] = ["duration": Timeline(keep: edits.keep).duration, "clips": edits.keep.count,
                                         "zooms": edits.zoom.count, "aspect": edits.frame.aspect.rawValue, "denoise": edits.audio.denoise,
                                         "normalize": edits.audio.normalize,
                                         "captions": edits.captions.map { Array($0.tracks.keys).sorted() } ?? [],
                                         "zoomScale": edits.zoomScale]
            output(entryFields(project.loadEntry()).merging(["name": project.name, "folder": project.folder.path, "duration": info.duration,
                    "size": [info.pixelWidth, info.pixelHeight], "camera": info.hasCamera, "microphone": info.hasMicrophone,
                    "systemAudio": info.hasSystemAudio, "maximumQuality": info.maximumQuality, "events": events.count,
                    "edited": edited.merging(sources(edits)) { $1 },
                    "output": exported,
                    "editsFile": project.editsURL.path]) { $1 })
        case "rename":
            guard rest.count >= 2 else { throw FocaError.message("Use: foca rename <gravação> <título>") }
            let (project, _, _, _) = try open(rest)
            try Library.rename(project, to: rest.dropFirst().joined(separator: " "))
            output(entryFields(project.loadEntry()).merging(["name": project.name]) { $1 })
        case "transcript":
            let (project, info, events, edits) = try open(rest)
            var lines = edits.captions.flatMap { $0.tracks[$0.language] }
            if lines == nil {
                guard #available(macOS 26, *) else { throw FocaError.message("A transcrição precisa do macOS 26 ou mais novo.") }
                let language = if rest.count > 1 { rest[1] } else { await Transcriber.detectLanguage(project, info: info) }
                note("Transcrevendo em \(Transcriber.name(of: language))…")
                let transcribed = try await Transcriber.transcribe(project, info: info, language: language)
                try save(project, edits, events: events, info: info) { $0.startCaptions(spoken: language, lines: transcribed) }
                lines = transcribed
            }
            output((lines ?? []).map { line in
                var item: [String: Any] = ["start": line.start, "end": line.end, "text": line.text]
                if let source = line.source { item["source"] = source.rawValue }
                if let words = line.words { item["words"] = words.map { ["text": $0.text, "start": $0.start, "end": $0.end] } }
                return item
            })
        case "cut-silences":
            let (project, info, events, edits) = try open(rest)
            var minimum = 0.8
            if let raw = rest.dropFirst().first(where: { $0 != "--ignore-activity" }) {
                guard let value = Double(raw), value > 0 else { throw FocaError.message("Pausa inválida: \(raw). Use segundos, como 0.8.") }
                minimum = value
            }
            let cuts = try await SilenceCuts.analyze(project, info: info, events: events, minimum: minimum,
                                                     keepActivity: !rest.contains("--ignore-activity"))
            var before = 0.0
            let after = try save(project, edits, events: events, info: info) {
                before = Timeline(keep: $0.keep).duration
                guard $0.cutsTouchingKeep(cuts) == 0 || $0.cutSilences(cuts) else { throw FocaError.message("Isso cortaria o vídeo inteiro; nada mudou.") }
            }
            output(clips(after).merging(["before": before, "cuts": cuts.map { [$0.start, $0.end] }]) { $1 })
        case "auto-camera": try autoCamera(rest)
        case "keep", "cut":
            guard rest.count >= 3 else { throw FocaError.message("Use: foca \(command) <gravação> <início> <fim> [<início> <fim>…]") }
            let (project, info, _, edits) = try open(rest)
            let ranges = try timeRanges(Array(rest.dropFirst()), duration: info.duration)
            var after = edits
            if command == "keep" {
                after.keepOnly(ranges)
            } else {
                guard after.cut(ranges) else { throw FocaError.message("Isso cortaria o vídeo inteiro; nada mudou.") }
            }
            try project.save(after)
            output(clips(after).merging(["before": Timeline(keep: edits.keep).duration]) { $1 })
        case "move":
            guard rest.count >= 3 else { throw FocaError.message("Use: foca move <gravação> <trecho> <posição>") }
            let (project, _, _, edits) = try open(rest)
            let i = try index(rest[1], in: edits.keep.count, "Trecho"), to = try index(rest[2], in: edits.keep.count, "Posição")
            var after = edits
            after.moveClip(i, to: to > i ? to + 1 : to)  // moveClip conta junções: depois do trecho de destino
            try project.save(after)
            output(clips(after))
        case "split":
            guard rest.count >= 2, let t = Double(rest[1]) else {
                throw FocaError.message("Use: foca split <gravação> <segundo> [sounds[i]]")
            }
            let (project, _, _, edits) = try open(rest)
            var after = edits
            if rest.count >= 3 {
                guard case .media(let kind, let i)? = EditorContext.selection(rest[2], in: edits) else {
                    throw FocaError.message("Clipe não encontrado: \(rest[2]). Use sounds[i]; veja foca edits.")
                }
                guard after.splitMedia(kind, i, at: t) != nil else {
                    throw FocaError.message("O segundo \(t) do vídeo editado fica fora de \(rest[2]) ou rente a uma ponta.")
                }
                try project.save(after)
                output(after[keyPath: kind.clips].map(json))
            } else {
                guard let edited = Timeline(keep: edits.keep).editedTime(t) else {
                    throw FocaError.message("O segundo \(t) foi cortado; ele não aparece no vídeo editado.")
                }
                guard after.split(atEdited: edited) else { throw FocaError.message("O segundo \(t) fica rente à ponta de um trecho.") }
                try project.save(after)
                output(clips(after))
            }
        case "duplicate":
            guard rest.count >= 2 else { throw FocaError.message("Use: foca duplicate <gravação> <trecho>") }
            let (project, _, _, edits) = try open(rest)
            var after = edits
            let copy = after.duplicateClip(try index(rest[1], in: edits.keep.count, "Trecho"))
            try project.save(after)
            output(clips(after).merging(["copy": copy ?? 0]) { $1 })
        case "trim":
            guard rest.count >= 4, let start = Double(rest[2]), let end = Double(rest[3]), end > start else {
                throw FocaError.message("Use: foca trim <gravação> <trecho> <início> <fim>")
            }
            let (project, info, _, edits) = try open(rest)
            var after = edits
            after.trimClip(try index(rest[1], in: edits.keep.count, "Trecho"), start: start, end: end, duration: info.duration)
            try project.save(after)
            output(clips(after))
        case "speed":
            // `foca speed g 2`: a faixa inteira; `foca speed g 1 4`: só o trecho 1; `foca speed g track`: todos seguem a faixa.
            guard rest.count >= 2 else {
                throw FocaError.message("Use: foca speed <gravação> <velocidade>, <trecho> <velocidade> ou track")
            }
            let (project, _, _, edits) = try open(rest)
            var after = edits
            if rest[1] == "track" {
                after.applySpeed()
            } else {
                guard let speed = Double(rest[rest.count >= 3 ? 2 : 1]), TimeRange.speeds.contains(speed) else {
                    throw FocaError.message("Velocidade \(rest[rest.count >= 3 ? 2 : 1]) não existe. Use 0.1, 0.25, 0.5, 1, 1.25, 1.5, 2, 4, 8 ou 20.")
                }
                if rest.count >= 3 { after.setSpeed(try index(rest[1], in: edits.keep.count, "Trecho"), speed) } else { after.setSpeed(speed) }
            }
            try project.save(after)
            output(clips(after))
        case "zoom":
            guard rest.count >= 2 else {
                throw FocaError.message("Use: foca zoom <gravação> add <segundo>|<n> [--start s] [--end s] [--x x] [--y y] [--scale s], "
                                        + "generate, clear ou scale <ampliação> [--all]")
            }
            let (project, info, events, edits) = try open(rest)
            var after = edits
            switch rest[1] {
            case "generate": after.regenerateZoom(events: events)
            case "clear": after.zoom = []
            case "scale":
                guard rest.count >= 3, let scale = Double(rest[2]), Edits.zoomScales.contains(scale) else {
                    throw FocaError.message("Use: foca zoom <gravação> scale <ampliação de 1.25 a 4> [--all]")
                }
                after.setZoomScale(scale)
                if rest.contains("--all") { after.applyZoomScale() }
            default: break
            }
            if ["generate", "clear", "scale"].contains(rest[1]) {
                try project.save(after)
                return output(["zoomScale": after.zoomScale, "zoom": after.zoom.map(json)])
            }
            let start = try number("--start", in: rest), end = try number("--end", in: rest)
            let x = try number("--x", in: rest), y = try number("--y", in: rest), scale = try number("--scale", in: rest)
            guard [x, y].allSatisfy({ $0.map { (0...1).contains($0) } ?? true }) else { throw FocaError.message("--x e --y vão de 0 a 1.") }
            if let scale, !Edits.zoomScales.contains(scale) { throw FocaError.message("--scale vai de 1.25 a 4.") }
            let i: Int
            if rest[1] == "add" {
                guard rest.count >= 3, let t = Double(rest[2]) else { throw FocaError.message("Use: foca zoom <gravação> add <segundo> [opções]") }
                guard (0...info.duration).contains(t), Timeline(keep: edits.keep).editedTime(t) != nil else { throw FocaError.message("O segundo \(t) foi cortado ou fica fora da gravação.") }
                guard let added = after.addZoom(at: t, events: events, duration: info.duration) else {
                    throw FocaError.message("Já tem um zoom no segundo \(t), ou não sobra espaço para outro ali.")
                }
                i = added
            } else {
                i = try index(rest[1], in: edits.zoom.count, "Zoom")
            }
            if start != nil || end != nil { after.resizeZoom(i, start: start, end: end, duration: info.duration) }
            // Como escolher o foco clicando no vídeo: sem as panorâmicas do texto.
            if x != nil || y != nil { after.updateZoom(i) { $0.pin(x: x ?? $0.x, y: y ?? $0.y) } }
            if let scale { after.setZoomScale(scale, zoom: i) }
            try project.save(after)
            output(["index": i, "zoom": json(after.zoom[i])])
        case "caption":
            guard rest.count >= 2 else {
                throw FocaError.message("Use: foca caption <gravação> add <segundo>|<frase> [--text \"…\"] [--start s] [--end s], "
                                        + "split <frase> <segundo> ou join <frase>")
            }
            let (project, info, _, edits) = try open(rest)
            // Dividir e juntar frases, como o botão direito e o painel da frase no editor.
            if rest[1] == "split" || rest[1] == "join" {
                guard rest.count >= 3, let lines = edits.captions.flatMap({ $0.tracks[$0.language] }) else {
                    throw FocaError.message(edits.captions == nil ? "Gere as legendas antes: foca transcript <gravação>"
                                            : "Use: foca caption <gravação> split <frase> <segundo> ou join <frase>")
                }
                let i = try index(rest[2], in: lines.count, "Frase")
                var after = edits
                if rest[1] == "split" {
                    guard rest.count >= 4, let t = Double(rest[3]) else { throw FocaError.message("Use: foca caption <gravação> split <frase> <segundo>") }
                    guard after.splitCaption(i, at: t) else {
                        throw FocaError.message("O segundo \(t) não fica dentro da frase \(i), a pelo menos \(Edits.minCaption) s das pontas.")
                    }
                } else {
                    guard after.joinCaption(i) else { throw FocaError.message("A frase \(i) não tem uma próxima da mesma fonte para juntar.") }
                }
                try project.save(after)
                let language = after.captions?.language ?? ""
                let result = after.captions?.tracks[language] ?? []
                return output(["index": i, "language": language,
                               "captions": result[i...min(i + (rest[1] == "split" ? 1 : 0), result.count - 1)].map(json)])
            }
            let start = try number("--start", in: rest), end = try number("--end", in: rest)
            var after = edits
            let i: Int
            if rest[1] == "add" {
                guard rest.count >= 3, let t = Double(rest[2]) else { throw FocaError.message("Use: foca caption <gravação> add <segundo> [opções]") }
                guard (0...info.duration).contains(t), Timeline(keep: edits.keep).editedTime(t) != nil else { throw FocaError.message("O segundo \(t) foi cortado ou fica fora da gravação.") }
                guard let added = after.addCaption(at: t, duration: info.duration, language: Transcriber.defaultLanguage) else {
                    throw FocaError.message("Já tem uma frase no segundo \(t), ou não sobra espaço para outra ali.")
                }
                i = added
            } else {
                guard let lines = edits.captions.flatMap({ $0.tracks[$0.language] }) else {
                    throw FocaError.message("Gere as legendas antes: foca transcript <gravação>")
                }
                i = try index(rest[1], in: lines.count, "Frase")
            }
            if start != nil || end != nil { after.resizeCaption(i, start: start, end: end, duration: info.duration) }
            if let text = try option("--text", in: rest) { after.setCaptionText(i, text) }
            try project.save(after)
            let language = after.captions?.language ?? ""
            output(["index": i, "language": language, "caption": json(after.captions?.tracks[language]?[i])])
        case "media":
            guard rest.count >= 3 else {
                throw FocaError.message("Use: foca media <gravação> sounds[i] [--start s] [--from s] [--to s] [--volume v] [--file <arquivo>]")
            }
            let (project, info, events, edits) = try open(rest)
            guard case .media(let kind, let i)? = EditorContext.selection(rest[1], in: edits) else {
                throw FocaError.message("Clipe não encontrado: \(rest[1]). Use sounds[i]; veja foca edits.")
            }
            let start = try number("--start", in: rest), from = try number("--from", in: rest), to = try number("--to", in: rest)
            let volume = try number("--volume", in: rest)
            if let volume, !(0...1).contains(volume) { throw FocaError.message("--volume vai de 0 a 1.") }
            let original = edits.sounds[i]
            if original.presenter != nil {
                var flags = rest.dropFirst(2), seen = Set<String>()
                while let flag = flags.popFirst() {
                    guard seen.insert(flag).inserted else { throw FocaError.message("Opção repetida: \(flag).") }
                    if flag == "--sync" { continue }
                    guard ["--start", "--from", "--to", "--volume", "--audio", "--file"].contains(flag),
                          let value = flags.popFirst(), !value.hasPrefix("--") else {
                        throw FocaError.message("Opção inválida ou sem valor: \(flag).")
                    }
                }
                guard [start, from, to].compactMap({ $0 }).allSatisfy({ $0.isFinite && $0 >= 0 }) else {
                    throw FocaError.message("Use tempos válidos em segundos.")
                }
            }
            let audio = try option("--audio", in: rest)
            let sync = rest.contains("--sync")
            if let audio, !["on", "off"].contains(audio) { throw FocaError.message("Use --audio on ou off.") }
            if original.presenter == nil && (sync || audio != nil) { throw FocaError.message("Escolha um clipe de apresentador.") }
            var length: Double?
            if from != nil || to != nil {
                let url = project.mediaFolder.appending(path: edits[keyPath: kind.clips][i].file)
                length = try await AVURLAsset(url: url).load(.duration).seconds
            }
            var presenter: PresenterImport?
            var replacement: (name: String, length: Double, old: Double)?
            if let path = try option("--file", in: rest) {
                // Arquivo novo em media/ (o antigo fica para o Desfazer), no mesmo lugar.
                if original.presenter != nil {
                    guard from == nil, to == nil, start == nil else { throw FocaError.message("Troque o vídeo antes de movê-lo ou apará-lo.") }
                    presenter = try await PresenterImport.copy(file(path), into: project, at: original.start, edits: edits,
                                                                audio: audio.map { $0 == "on" }, replacing: i)
                } else {
                    let old = try await AVURLAsset(url: project.mediaFolder.appending(path: original.file)).load(.duration).seconds
                    let (name, newLength) = try await MediaImport.copy(file(path), into: project)
                    replacement = (name, newLength, old)
                }
            }
            let after = try save(project, edits, events: events, info: info) { after in
                guard after.sounds[safe: i] == original else {
                    throw FocaError.message("O clipe \(rest[1]) mudou enquanto o comando rodava; veja foca edits.")
                }
                if let start { after.moveMedia(kind, i, toStart: start, videoDuration: Timeline(keep: after.keep).duration) }
                if let length {
                    after.resizeMedia(kind, i, start: from, end: to, fileLength: length, videoDuration: Timeline(keep: after.keep).duration)
                }
                if let volume { after[keyPath: kind.clips][i].volume = volume }
                if let presenter {
                    after.sounds[i].file = presenter.file
                    after.sounds[i].offset = 0
                    after.sounds[i].length = presenter.length
                    after.sounds[i].presenter?.hasAudio = presenter.hasAudio
                    if !presenter.hasAudio { after.sounds[i].presenter?.usesAudio = false }
                    after.alignPresenter(i)
                }
                if let audio {
                    guard audio == "off" || after.sounds[i].presenter?.hasAudio == true else {
                        throw FocaError.message("Esse vídeo não tem áudio.")
                    }
                    after.sounds[i].presenter?.usesAudio = audio == "on"
                }
                if original.presenter != nil {
                    try after.checkPresenter(after.sounds[i].span, except: i)
                    if sync { after.alignPresenter(i) }
                }
                if let replacement {
                    after.replaceMedia(kind, i, file: replacement.name, fileLength: replacement.length, oldFileLength: replacement.old,
                                       videoDuration: Timeline(keep: after.keep).duration)
                }
            }
            output(["path": rest[1], "clip": json(after[keyPath: kind.clips][i]), "needsSync": after.needsSync(i)])
        case "fade":
            guard rest.count >= 4, let fadeIn = Double(rest[2]), let fadeOut = Double(rest[3]) else {
                throw FocaError.message("Use: foca fade <gravação> audio|sounds[i] <entrada> <saída>")
            }
            let (project, _, _, edits) = try open(rest)
            var after = edits
            if rest[1] == "audio" {
                after.setRecordingFade(in: fadeIn, out: fadeOut)
                try project.save(after)
                return output(["path": "audio", "fadeIn": after.audio.fadeIn, "fadeOut": after.audio.fadeOut])
            }
            guard case .media(let kind, let i)? = EditorContext.selection(rest[1], in: edits) else {
                throw FocaError.message("Clipe não encontrado: \(rest[1]). Use audio ou sounds[i].")
            }
            after.setFade(kind, i, in: fadeIn, out: fadeOut)
            try project.save(after)
            output(["path": rest[1], "clip": json(after[keyPath: kind.clips][i])])
        case "marker":
            guard rest.count >= 3 else { throw MarkerCommand.usage }
            let (project, info, _, edits) = try open(rest)
            var after = edits
            try MarkerCommand.change(&after, args: Array(rest.dropFirst()), marks: info.marks)
            try project.save(after)
            output(["markers": markers(after, info.marks)])
        case "delete":
            guard rest.count >= 2 else { throw FocaError.message("Use: foca delete <gravação> <caminho>…") }
            let (project, _, _, edits) = try open(rest)
            let items = try rest.dropFirst().map { path in
                guard let item = EditorContext.selection(path, in: edits) else {
                    throw FocaError.message("Item não encontrado: \(path). Caminhos: keep[1], zoom[3], sounds[0], " +
                                            "captions.tracks[\"\(edits.captions?.language ?? "pt-BR")\"][5].")
                }
                return item
            }
            var after = edits
            after.delete(Set(items))  // como o ⌫ do editor: de uma vez, e sempre sobra um trecho
            try project.save(after)
            output(clips(after).merging(["zooms": after.zoom.count, "sounds": after.sounds.count,
                                         "captions": after.captions.flatMap { $0.tracks[$0.language]?.count } ?? 0]) { $1 })
        case "aspect":
            guard rest.count >= 2, let aspect = FrameStyle.Aspect(argument: rest[1]) else {
                throw FocaError.message("Use: foca aspect <gravação> auto|16:9|1:1|4:5|9:16 (original é o mesmo que auto)")
            }
            let (project, info, events, edits) = try open(rest)
            let after = try save(project, edits, events: events, info: info) { $0.setAspect(aspect) }
            output(["aspect": after.frame.aspect.rawValue])
        case "source":
            guard rest.count >= 3, let source = Edits.Source(rawValue: rest[1]), ["on", "off", "track"].contains(rest[2]),
                  rest[2] != "track" || rest.count == 3 else {
                throw FocaError.message("Use: foca source <gravação> screen|camera|system|microphone on|off [início fim]…, ou track")
            }
            let (project, info, events, edits) = try open(rest)
            if [.screen, .camera].contains(source), info.kind == .camera {
                throw FocaError.message("Esta gravação é só da câmera: ela é o vídeo, e a tela e a câmera não se ligam nem desligam.")
            }
            if [.screen, .camera].contains(source), !info.hasCamera {
                throw FocaError.message("Esta gravação não tem câmera: a tela é o vídeo e aparece o tempo todo. "
                                        + "O orbe (camera.look \"orb\") fica sobre a tela, no lugar da câmera.")
            }
            if source == .camera, rest[2] == "on", rest.count == 3, !edits.camera.look.showsCamera, edits.onInTrack(.screen, hasCamera: true) {
                throw FocaError.message("camera.look \(edits.camera.look.rawValue) tira a câmera do vídeo todo, e a faixa não tem o que ligar. "
                                        + "Para ela voltar, use foca set <gravação> camera.look standard; só num trecho, foca source <gravação> camera on <início> <fim>.")
            }
            let ranges = try rest.count > 3
                ? timeRanges(Array(rest.dropFirst(3)), duration: info.duration).map { TimeRange(start: $0.start, end: min(info.duration, $0.end)) }
                : []
            guard ranges.allSatisfy({ $0.end > $0.start }) else { throw FocaError.message("O fim precisa vir depois do início.") }
            let after = try save(project, edits, events: events, info: info) { edits in
                if rest[2] == "track" { return edits.applyTrack(source) }
                if ranges.isEmpty { return edits.setSource(source, rest[2] == "on", hasCamera: info.hasCamera) }
                for range in ranges { edits.setSource(source, rest[2] == "on", in: range, hasCamera: info.hasCamera) }
            }
            if [.screen, .camera].contains(source), rest[2] == "off" {
                note("Tela e câmera nunca saem juntas: onde uma sai, a outra fica ligada.")
            }
            output(clips(after).merging(sources(after)) { $1 })
        case "events":
            let (_, info, events, _) = try open(rest)
            let from = rest.dropFirst().first.flatMap(Double.init) ?? 0
            let to = rest.dropFirst(2).first.flatMap(Double.init) ?? info.duration
            guard from <= to else { throw FocaError.message("O fim precisa vir depois do início.") }
            output(events.filter { [.down, .key, .caret].contains($0.kind) && ($0.kind != .key || $0.isTyping) && $0.t >= from && $0.t <= to }.map { event in
                var item: [String: Any] = ["t": event.t, "kind": event.kind == .down ? "click" : event.kind.rawValue,
                                           "x": event.x, "y": event.y]
                if let role = event.role { item["role"] = role }
                if let clicks = event.clicks, clicks > 1 { item["clicks"] = clicks }
                if let extent = event.extent { item["extent"] = extent }
                if let menu = event.menu { item["menu"] = ["x": menu.x, "y": menu.y, "extent": menu.extent] }
                return item
            })
        case "timeline":
            let (_, info, events, edits) = try open(rest)
            output(["duration": Timeline(keep: edits.keep).duration,
                    "clips": timelineClips(edits), "presenters": presenters(edits),
                    "markers": markers(edits, info.marks),
                    "words": edits.editedWords().map { ["text": $0.text, "start": $0.start, "end": $0.end] as [String: Any] },
                    "clicks": edits.editedClicks(events).map { ["t": $0.t, "x": $0.x, "y": $0.y] },
                    "zooms": edits.editedZooms().map { ["start": $0.start, "end": $0.end, "x": $0.x, "y": $0.y, "scale": $0.scale] }])
        case "frame":
            let times = rest.dropFirst(2).compactMap(Double.init)
            guard rest.count >= 3, !times.isEmpty else { throw FocaError.message("Use: foca frame <gravação> <saída.png> <segundo>… [--raw]") }
            let (project, info, events, edits) = try open(rest)
            let base = file(rest[1])
            let raw = rest.contains("--raw")
            let video = raw ? nil : try await editedVideo(project, info: info, events: events, edits: edits)
            let shown = video.map { v in times.filter { v.timeline.editedTime($0) != nil } } ?? times
            guard !shown.isEmpty else {
                throw FocaError.message(times.count == 1 ? "O segundo \(times[0]) foi cortado; ele não aparece no vídeo final."
                                                          : "Todos esses segundos foram cortados; nenhum aparece no vídeo final.")
            }
            for t in times where !shown.contains(t) { note("O segundo \(t) foi cortado; ficou de fora.") }
            var files: [String] = []
            for t in shown {
                let url = times.count == 1 ? base : base.deletingPathExtension()
                    .appendingPathExtension(String(format: "%.2f", t)).appendingPathExtension("png")
                try await FrameGrabber.write(project: project, video: video, at: t, to: url)
                files.append(url.path)
            }
            output(files)
        case "context":
            let editors = await EditorContext.ask()
            if editors.isEmpty { note("Nenhuma gravação aberta no editor do Foca.") }
            output(editors)
        case "open":
            let (project, _, _, _) = try open(rest)
            output(try await showInEditor(project))
        case "seek":
            guard rest.count >= 2, let t = Double(rest[1]) else { throw FocaError.message("Use: foca seek <gravação> <segundo> [--play]") }
            let (project, _, _, _) = try open(rest)
            var request = ["action": "seek", "folder": project.folder.path, "time": String(t)]
            if rest.contains("--play") { request["play"] = "1" }
            output(try await askEditor(project, request))
        case "select":
            guard rest.count >= 2 else { throw FocaError.message("Use: foca select <gravação> <caminho>") }
            let (project, _, _, _) = try open(rest)
            output(try await askEditor(project, ["action": "select", "folder": project.folder.path, "path": rest[1]]))
        case "edits":
            let (project, info, events, edits) = try open(rest)
            try save(project, edits, events: events, info: info) { _ in }
            print(String(decoding: try Data(contentsOf: project.editsURL), as: UTF8.self))
        case "captions":
            guard rest.count >= 2, ["on", "off", "clear", "generate", "sources", "style"].contains(rest[1]) else {
                throw FocaError.message("Use: foca captions <gravação> on|off|clear|generate [idioma]|sources|style [<estilo>|<n>|add]")
            }
            let (project, info, events, edits) = try open(rest)
            if rest[1] == "style" {
                // Sem estilo, só lê.
                let after = rest.count == 2 ? edits : try save(project, edits, events: events, info: info) { $0 = try captionStyle(rest, edits: $0) }
                guard let captions = after.captions else { throw FocaError.message("Gere as legendas antes: foca transcript <gravação>") }
                return output(captionStyleFields(captions))
            }
            if rest[1] == "clear" {
                try save(project, edits, events: events, info: info) { $0.clearCaptions() }
                return output(["lines": 0])
            }
            if rest[1] == "sources" {
                guard let captions = edits.captions, let spoken = captions.tracks[captions.spoken], !spoken.isEmpty else {
                    throw FocaError.message("Gere as legendas antes: foca transcript <gravação>")
                }
                let tagged = await Transcriber.tagSources(spoken, project: project, info: info)
                guard tagged.contains(where: { $0.source != nil }) else { throw FocaError.message("Não foi possível ler o volume do áudio da gravação.") }
                try save(project, edits, events: events, info: info) { $0.applyCaptionSources(tagged.map(\.source)) }
                let microphone = tagged.filter { $0.source == .microphone }.count
                return output(["microphone": microphone, "system": tagged.filter { $0.source == .system }.count])
            }
            if rest[1] == "generate" {
                guard #available(macOS 26, *) else { throw FocaError.message("A transcrição precisa do macOS 26 ou mais novo.") }
                guard info.hasMicrophone else { throw FocaError.message("Esta gravação não tem microfone.") }
                let language = if rest.count > 2 { rest[2] } else { await Transcriber.detectLanguage(project, info: info) }
                note("Transcrevendo em \(Transcriber.name(of: language))…")
                let lines = try await Transcriber.transcribe(project, info: info, language: language)
                try save(project, edits, events: events, info: info) { $0.startCaptions(spoken: language, lines: lines) }
                return output(["language": language, "lines": lines.count])
            }
            guard edits.captions != nil else { throw FocaError.message("Gere as legendas antes: foca transcript <gravação>") }
            let after = try save(project, edits, events: events, info: info) { $0.captions?.visible = rest[1] == "on" }
            output(["visible": after.captions?.visible ?? false, "language": after.captions?.language ?? ""])
        case "caption-styles":
            output(try captionStyles(rest))
        case "srt":
            try srt(rest)
        case "denoise":
            guard rest.count >= 2, ["on", "off"].contains(rest[1]) else { throw FocaError.message("Use: foca denoise <gravação> on|off") }
            let (project, info, events, edits) = try open(rest)
            guard info.hasMicrophone else { throw FocaError.message("Esta gravação não tem microfone.") }
            if rest[1] == "on", !FileManager.default.fileExists(atPath: project.cleanMicrophoneURL.path) {
                note("Removendo o ruído do microfone…")
                try await VoiceCleaner.prepare(project)
            }
            let after = try save(project, edits, events: events, info: info) { $0.audio.denoise = rest[1] == "on" }
            output(["denoise": after.audio.denoise, "file": project.microphone(denoised: after.audio.denoise).path])
        case "styles":
            if rest.isEmpty { output(try StyleCommand.report(StyleBook.read())) }
            else { output(try await AppChannel.send(arguments)) }
        case "style":
            guard rest.count >= 2 else { throw FocaError.message("Use: foca style <gravação> <estilo>. Veja: foca styles") }
            let (project, info, events, edits) = try open(rest)
            let name = rest[1]
            guard let style = name == Style.focaName
                    ? Style.foca(for: info, background: MacWallpapers.current(for: project).map(Background.image))
                    : try StyleBook.read().styles.first(where: { $0.name == name || $0.id.uuidString == name }) else {
                throw FocaError.message("Estilo não encontrado: \(name). Veja: foca styles")
            }
            let own = try project.adopt(style, over: edits.frame.background)
            let after = try save(project, edits, events: events, info: info) { $0.apply(own, hasCamera: info.hasCamera) }
            output(["style": style.name, "aspect": after.frame.aspect.rawValue])
        case "set":
            guard rest.count >= 3, !rest.count.isMultiple(of: 2) else {
                throw FocaError.message("Use: foca set <gravação> <caminho> <valor> [<caminho> <valor>…], como foca set last frame.blur 2")
            }
            let (project, info, events, edits) = try open(rest)
            let pairs = stride(from: 1, to: rest.count, by: 2).map { (rest[$0], rest[$0 + 1]) }
            let after = try save(project, edits, events: events, info: info) { $0 = try setting($0, pairs) }
            output(Dictionary(pairs.map { ($0.0, stored(after, $0.0)) }) { $1 })
        case "backgrounds":
            output(["colors": BackgroundGallery.colors(), "gradients": BackgroundGallery.gradients().map { json($0) },
                    "images": BackgroundGallery.images().map(\.path), "videos": BackgroundGallery.videos().map(\.path)] as [String: Any])
        case "background":
            guard rest.count >= 2 else { throw FocaError.message("Use: foca background <gravação> color|gradient|image|video|default …") }
            let (project, info, events, edits) = try open(rest)
            var background = rest[1] == "default" && rest.count == 2
                ? MacWallpapers.current(for: project).map(Background.image) ?? FrameStyle().background  // o das gravações novas
                : try await Self.background(Array(rest.dropFirst()))
            background = try project.adopt(background)  // como o editor ao escolher uma peça da galeria: a gravação guarda a cópia dela
            let chosen = background
            try save(project, edits, events: events, info: info) { $0.frame.background = chosen }
            output(["background": json(chosen), "recording": project.name] as [String: Any])
        case "cursor":
            guard rest.count >= 2, rest[0] == "add" else { throw FocaError.message("Use: foca cursor add <pasta> [<gravação>]") }
            let folder = try CursorPack.install([file(rest[1])])
            var answer: [String: Any] = ["pack": folder.lastPathComponent, "name": try CursorPack.load(from: folder).name, "folder": folder.path]
            if rest.count >= 3 {
                let (project, info, events, edits) = try open(Array(rest.dropFirst(2)))
                let pack = try project.adoptCursorPack(folder)
                try save(project, edits, events: events, info: info) { $0.cursor.pack = pack }
                answer["recording"] = project.name
            }
            output(answer)
        case "click":
            guard rest.count >= 2, rest[0] == "add" else { throw FocaError.message("Use: foca click add <arquivo-ou-pasta> [<gravação>]") }
            let folder = try ClickPack.install(file(rest[1]), check: ClickAnimation.validate)
            var answer: [String: Any] = ["pack": folder.lastPathComponent, "name": try ClickPack.load(from: folder).name, "folder": folder.path]
            if rest.count >= 3 {
                let (project, info, events, edits) = try open(Array(rest.dropFirst(2)))
                let pack = try project.adoptClickPack(folder)
                try save(project, edits, events: events, info: info) { $0.cursor.clickPack = pack; $0.cursor.clickEffect = true }
                answer["recording"] = project.name
            }
            output(answer)
        case "add-presenter":
            try await addPresenter(rest)
        case "narration":
            guard rest.count == 1 else { throw FocaError.message("Use: foca narration <gravação>") }
            let (_, info, events, edits) = try open(rest)
            output(narration(edits, events: events, marks: info.marks), precise: true)
        case "add-audio":
            guard rest.count >= 2 else { throw FocaError.message("Use: foca add-audio <gravação> <arquivo> [segundo] [volume]") }
            let (project, info, events, edits) = try open(rest)
            let extras = rest.dropFirst(2)
            let at = try extras.first.map { value -> Double in
                guard let t = Double(value) else { throw FocaError.message("Segundo inválido: \(value).") }
                return t
            } ?? 0
            let volume = try extras.dropFirst().first.map { value -> Double in
                guard let v = Double(value), (0...1).contains(v) else { throw FocaError.message("O volume vai de 0 a 1.") }
                return v
            }
            let (name, length) = try await MediaImport.copy(file(rest[1]), into: project)
            let after = try save(project, edits, events: events, info: info) {
                let i = $0.addMedia(.audio, file: name, fileLength: length, at: at, videoDuration: Timeline(keep: $0.keep).duration)
                if let volume { $0.sounds[i].volume = volume }
            }
            output(after.sounds.map(json))
        case "export":
            guard rest.count >= 2 else { throw FocaError.message("Use: foca export <gravação> <saída.mp4|saída.gif|saída.jxl>") }
            let (project, info, events, saved) = try open(rest)
            for i in saved.sounds.indices where saved.sounds[i].presenter != nil {
                let clip = saved.sounds[i]
                guard FileManager.default.fileExists(atPath: project.mediaFolder.appending(path: clip.file).path) else {
                    throw FocaError.message("Apresentador ausente: \(clip.file). Troque o arquivo ou remova o clipe antes de exportar.")
                }
                try saved.checkPresenter(clip.span, except: i)
                if saved.needsSync(i) { note("Confira a sincronia de sounds[\(i)] com a tela.") }
            }
            var edits = saved
            if let raw = try option("--aspect", in: rest) {
                guard let aspect = FrameStyle.Aspect(argument: raw) else { throw FocaError.message("--aspect é auto (ou original), 16:9, 1:1, 4:5 ou 9:16.") }
                edits.setAspect(aspect)  // só nesta exportação: nada é salvo
            }
            // O pedaço, no tempo do vídeo editado (o de `foca timeline`): também só numa cópia.
            let from = try option("--start", in: rest), to = try option("--end", in: rest)
            if from != nil || to != nil {
                guard let start = from.flatMap(Double.init), let end = to.flatMap(Double.init) else {
                    throw FocaError.message("--start e --end vão juntos, em segundos do vídeo editado (veja: foca timeline).")
                }
                edits = try edits.excerpt(fromEdited: start, to: end)
            }
            let url = file(rest[1])
            var settings = edits.export
            // A extensão decide o formato; o `export.format` salvo no editor não vale aqui.
            guard let format = ExportSettings.Format(rawValue: url.pathExtension.lowercased()) else {
                throw FocaError.message("A saída precisa ser um arquivo .mp4, .gif ou .jxl: \(url.path)")
            }
            settings.format = format
            if let raw = try option("--resolution", in: rest) {
                guard let value = raw == "original" ? .original : Int(raw).flatMap(ExportSettings.Resolution.init) else {
                    throw FocaError.message("--resolution é original, 720, 1080, 1440 ou 2160.")
                }
                settings.resolution = value
            }
            if let raw = try option("--fps", in: rest) {
                guard let value = Int(raw), ExportSettings.fpsChoices.contains(value) else { throw FocaError.message("--fps é 24, 30 ou 60.") }
                settings.fps = value
            }
            if let raw = try option("--maximum-quality", in: rest) {
                guard format == .mp4, ["on", "off"].contains(raw) else {
                    throw FocaError.message("Use --maximum-quality on ou off na exportação em MP4.")
                }
                settings.maximumQuality = raw == "on"
            }
            if let raw = try option("--codec", in: rest) {
                guard let value = ExportSettings.Codec(rawValue: raw) else { throw FocaError.message("--codec é h264 ou hevc.") }
                settings.codec = value
            }
            if format == .mp4 {
                let size = RenderLayout.outputSize(settings, aspect: edits.frame.aspect, original: info.originalSize)
                if settings.codec != settings.codec(at: size) {
                    // Pedido agora é erro; salvo no projeto, sai em HEVC, como no editor.
                    guard try option("--codec", in: rest) == nil else {
                        throw FocaError.message("O H.264 vai até 4096 × 2304 e este vídeo sai em \(Int(size.width)) × \(Int(size.height)). Use --codec hevc ou uma --resolution menor.")
                    }
                    note("O H.264 vai até 4096 × 2304; este vídeo sai em HEVC.")
                }
            }
            if let raw = try option("--loop", in: rest) {
                guard ["on", "off"].contains(raw) else { throw FocaError.message("--loop é on ou off.") }
                settings.gif.loops = raw == "on"
            }
            let video = try await editedVideo(project, info: info, events: events, edits: edits)
            // Só o GIF ajusta o lado menor e o fps para tentar caber em 10 MB.
            var choice: GIFFit.Choice?
            if format == .gif {
                note("Escolhendo o tamanho e o fps do GIF para caber em 10 MB…")
                choice = try await GIFFit.choose(video, from: 0, to: video.composition.duration.seconds)
                if choice?.fits == false { note("O GIF não cabe em 10 MB, o limite do GitHub: encurte o trecho (--start e --end) ou use MP4.") }
            }
            note("Exportando \(Format.elapsed(Timeline(keep: edits.keep).duration)) para \(url.path)…")
            try await Exporter.export(video, settings: settings, gif: choice?.option, to: url) { _ in }
            do { try Library.markExported(project) } catch { note("Exportado, mas não deu para marcar no Início: \(error.localizedDescription)") }
            let shown = edits.captions.flatMap { $0.visible && $0.tracks[$0.language]?.isEmpty == false ? $0.language : nil }
            var result: [String: Any] = ["captions": shown ?? NSNull(), "aspect": edits.frame.aspect.rawValue, "format": format.rawValue,
                                         "file": url.path, "duration": Timeline(keep: edits.keep).duration]
            if let from, let to { (result["start"], result["end"]) = (Double(from), Double(to)) }
            if format == .mp4 { result["maximumQuality"] = settings.maximumQuality }
            if format == .jxl {
                let option = JXLWriter.option(for: video)
                result["jxl"] = ["shortSide": option.shortSide, "fps": option.fps,
                                 "bytes": (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0]
            }
            if let choice {  // o peso real, lido do disco, ao lado do que o Foca estimou
                let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                result["gif"] = ["shortSide": choice.option.shortSide, "fps": choice.option.fps, "bytes": bytes,
                                 "estimatedBytes": choice.bytes, "fits": choice.fits] as [String: Any]
            }
            output(result)
        default:
            throw FocaError.message("Comando desconhecido: \(command). Veja: foca help")
        }
    }
}
