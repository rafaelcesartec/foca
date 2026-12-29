import AppKit
import AVFoundation
import CoreImage

extension FocaCommand {
    static func permissionReport(_ status: (Permission) -> PermissionStatus) -> [String: String] {
        var report = ["process": "cli"]
        for permission in Permission.allCases {
            let limited = permission == .screen || permission == .accessibility
            report[permission.rawValue] = switch status(permission) {
            case .granted: "granted"
            case .notDetermined: limited ? "unavailable" : "notDetermined"
            case .denied: limited ? "unavailable" : "denied"
            }
        }
        return report
    }

    static func sourceReport(_ sources: CaptureSources) -> [String: Any] {
        func devices(_ list: [CaptureSources.Device]) -> [[String: String]] {
            list.map { ["id": $0.id, "name": $0.name] }
        }
        return ["displays": sources.displays.map { ["id": $0.id, "name": $0.name, "width": $0.width, "height": $0.height] as [String: Any] },
                "windows": sources.windows.map { ["id": $0.id, "app": $0.app, "title": $0.title] as [String: Any] },
                "microphones": devices(sources.microphones), "cameras": devices(sources.cameras)]
    }

    static func timelineClips(_ edits: Edits) -> [[String: Any]] {
        zip(edits.keep, edits.clipEditedStarts).map { clip, start in
            ["start": start, "end": start + clip.editedDuration, "speed": clip.speed, "sources": sourceNames(clip),
             "originalStart": clip.start, "originalEnd": clip.end]
        }
    }

    // MARK: Peças

    /// Pares `<início> <fim>…` em segundos da gravação, na ordem dada e sem se sobrepor.
    static func timeRanges(_ values: [String], duration: Double) throws -> [TimeRange] {
        guard !values.isEmpty, values.count.isMultiple(of: 2) else { throw FocaError.message("Os tempos vêm em pares: <início> <fim>.") }
        let numbers = try values.map { value in
            guard let number = Double(value), number >= 0 else { throw FocaError.message("Tempo inválido: \(value).") }
            return number
        }
        let ranges = stride(from: 0, to: numbers.count, by: 2).map { TimeRange(start: numbers[$0], end: numbers[$0 + 1]) }
        if let bad = ranges.first(where: { $0.end <= $0.start }) {
            throw FocaError.message("O fim precisa vir depois do início: \(bad.start) \(bad.end).")
        }
        if let bad = ranges.first(where: { $0.end > duration + 0.01 }) {
            throw FocaError.message("A gravação tem \(Format.elapsed(duration)) (\(String(format: "%.2f", duration)) s); \(bad.start)–\(bad.end) passa do fim. "
                                    + "Os tempos são da gravação, não do vídeo editado.")
        }
        let sorted = ranges.sorted { $0.start < $1.start }
        if let (a, b) = zip(sorted, sorted.dropFirst()).first(where: { $1.start < $0.end }) {
            throw FocaError.message("Os trechos \(a.start)–\(a.end) e \(b.start)–\(b.end) se sobrepõem.")
        }
        return ranges
    }

    /// Os trechos e a duração do vídeo editado: a resposta de quem mexe nos trechos.
    static func clips(_ edits: Edits) -> [String: Any] {
        // para dentro: um segundo devolvido aqui nunca cai num corte (o *100 sozinho erra por 1 ulp, daí o ajuste)
        let keep = edits.keep.map { clip -> [Double] in
            let start = (clip.start * 100).rounded(.up) / 100, end = (clip.end * 100).rounded(.down) / 100
            return [start < clip.start ? start + 0.01 : start, end > clip.end ? end - 0.01 : end]
        }
        return ["keep": keep, "speeds": edits.keep.map(\.speed), "duration": Timeline(keep: edits.keep).duration]
    }

    /// A faixa da gravação: fontes ligadas no vídeo todo, a câmera automática com os trechos de tela parada dela
    /// (`still`, índices em keep) e só os trechos que escolheram à mão (`clip` é o índice em keep; o que não aparece segue a faixa).
    static func sources(_ edits: Edits) -> [String: Any] {
        let chosen = edits.keep.enumerated().filter { !$0.element.sources.isEmpty }.map { i, clip -> [String: Any] in
            (sourceNames(clip) as [String: Any]).merging(["clip": i]) { $1 }
        }
        return ["shown": edits.shown.map(\.rawValue).sorted(), "autoCamera": edits.autoCamera,
                "still": edits.keep.indices.filter { edits.keep[$0].still }, "sources": chosen]
    }

    static func sourceNames(_ clip: TimeRange) -> [String: Bool] {
        Dictionary(uniqueKeysWithValues: clip.sources.map { ($0.key.rawValue, $0.value) })
    }

    /// O índice `value` numa lista de `count` itens, com erro em português.
    static func index(_ value: String, in count: Int, _ what: String) throws -> Int {
        guard let i = Int(value), (0..<count).contains(i) else {
            throw FocaError.message("\(what) não encontrado: \(value). " + (count == 0 ? "Não há nenhum." : "Vai de 0 a \(count - 1)."))
        }
        return i
    }

    /// O número depois de `name`; nil sem a opção.
    static func number(_ name: String, in arguments: [String]) throws -> Double? {
        guard let raw = try option(name, in: arguments) else { return nil }
        guard let value = Double(raw) else { throw FocaError.message("\(name) precisa de um número.") }
        return value
    }

    /// Um item do edits.json como ele fica no arquivo.
    static func json<T: Encodable>(_ value: T) -> Any {
        (try? JSONEncoder().encode(value)).flatMap { try? JSONSerialization.jsonObject(with: $0, options: .fragmentsAllowed) } ?? NSNull()
    }

    // MARK: foca set

    /// Caminhos que têm comando próprio com regra (índices tirados): `foca set` manda para ele em vez de pular a regra.
    private static let ownCommand: [(path: String, command: String)] = [
        ("frame.aspect", "foca aspect"), ("keep.start", "foca trim"), ("keep.end", "foca trim"), ("keep.speed", "foca speed"),
        ("speed", "foca speed"), ("zoomScale", "foca zoom <gravação> scale"), ("zoom", "foca zoom"), ("sounds", "foca media"),
    ]

    /// O que saiu do edits.json: os arquivos antigos ainda abrem com isso (o decoder ignora ou traduz calado), mas um pedido
    /// novo é engano. `value` nil: o campo inteiro saiu.
    private static let removed: [(path: String, value: String?, message: String)] = [
        ("keystrokes.display", nil, "A opção keystrokes.display não existe mais: as teclas na tela mostram sempre os atalhos e as teclas especiais, e nunca o texto digitado."),
        ("keystrokes.applyModifiers", nil, "A opção keystrokes.applyModifiers não existe mais: o ⇧ aparece no atalho (⇧⌘A), e um símbolo já mostra o caractere dele (?)."),
        ("camera.show", nil, "camera.show saiu: a aparência do apresentador agora é camera.look (standard, soft, hidden ou orb). "
            + "O contorno da aura em volta da câmera não existe mais; o orbe (orb) fica sobre a tela, no lugar da câmera."),
        ("camera.corner", nil, "camera.corner saiu: a posição agora é camera.position, numa grade 3×3 (topLeft, topCenter, topRight, "
            + "middleLeft, middleCenter, middleRight, bottomLeft, bottomCenter, bottomRight)."),
        ("camera.shape", "roundedRect", "camera.shape roundedRect saiu: use square (quadrado arredondado), wide (retângulo largo), tall (retângulo alto) ou circle."),
    ]

    private enum Step { case key(String), index(Int) }

    /// `keep[2].transition` ou `captions.tracks["pt-BR"][5]` em passos.
    private static func steps(_ path: String) throws -> [Step] {
        let part = /\[(\d+)\]|\["([^"]+)"\]|([^.\[\]]+)/
        guard path.wholeMatch(of: /(?:\.?([^.\[\]]+)|\[\d+\]|\["[^"]+"\])+/) != nil else {
            throw FocaError.message("Caminho inválido: \(path). Use pontos e índices, como frame.blur ou keep[2].transition.")
        }
        return path.matches(of: part).map { match in
            if let i = match.output.1 { .index(Int(i) ?? 0) } else { .key(String(match.output.2 ?? match.output.3 ?? "")) }
        }
    }

    private static func value(at steps: ArraySlice<Step>, in node: Any) -> Any? {
        guard let step = steps.first else { return node }
        let child: Any? = switch step {
        case .key(let key): (node as? [String: Any])?[key]
        case .index(let i): (node as? [Any]).flatMap { $0.indices.contains(i) ? $0[i] : nil }
        }
        return child.flatMap { value(at: steps.dropFirst(), in: $0) }
    }

    private static func replacing(at steps: ArraySlice<Step>, in node: Any, with new: Any) -> Any? {
        guard let step = steps.first else { return new }
        switch step {
        case .key(let key):
            // a última chave pode faltar: o arquivo não grava o que está no padrão (keep[n].transition, por exemplo)
            guard var dictionary = node as? [String: Any], let child = dictionary[key] ?? (steps.count == 1 ? NSNull() : nil),
                  let replaced = replacing(at: steps.dropFirst(), in: child, with: new) else { return nil }
            dictionary[key] = replaced
            return dictionary
        case .index(let i):
            guard var array = node as? [Any], array.indices.contains(i),
                  let replaced = replacing(at: steps.dropFirst(), in: array[i], with: new) else { return nil }
            array[i] = replaced
            return array
        }
    }

    /// Troca os valores nos caminhos do edits.json (`frame.blur`, `keep[2].transition`) e lê de volta pelo decoder do
    /// projeto, que prende nos limites e põe os padrões. O valor é JSON; o que não for JSON vira texto (`ripple`, `#FF0000`).
    static func setting(_ edits: Edits, _ pairs: [(String, String)]) throws -> Edits {
        var edits = edits
        for (path, raw) in pairs {
            let steps = try steps(path)
            let plain = steps.compactMap { if case .key(let key) = $0 { key } else { nil } }.joined(separator: ".")
            if let own = ownCommand.first(where: { plain == $0.path || plain.hasPrefix($0.path + ".") }) {
                throw FocaError.message("\(path) tem comando próprio, que cuida das regras dele: use \(own.command).")
            }
            let parsed = (try? JSONSerialization.jsonObject(with: Data(raw.utf8), options: .fragmentsAllowed)) ?? raw
            if let gone = removed.first(where: { plain == $0.path && ($0.value == nil || $0.value == parsed as? String) }) {
                throw FocaError.message(gone.message)
            }
            let new = try captionValue(plain, raw: raw, parsed)
            let object = try JSONSerialization.jsonObject(with: JSONEncoder.foca.encode(edits))
            let missing = FocaError.message("O caminho \(path) não existe no edits.json (ou já vale \(raw)). Veja os campos com "
                                            + "foca edits <gravação>; um campo opcional que ainda não existe (captions, pack…) só se muda editando o JSON.")
            guard let changed = replacing(at: steps[...], in: object, with: new) else { throw missing }
            do { edits = try JSONDecoder().decode(Edits.self, from: JSONSerialization.data(withJSONObject: changed)) } catch {
                throw FocaError.message("O valor \(raw) não serve para \(path): o tipo ou a opção não bate com a do campo. Veja foca edits <gravação>.")
            }
            // Como o seletor de Fonte do editor: a família apaga o `serif`, que só vale na do sistema.
            if plain == "captions.font", edits.captions?.font != nil { edits.captions?.serif = false }
            // Uma opção que o decoder não conhece volta ao padrão calada (o arquivo à mão sempre abre); pedida aqui, é erro.
            if let asked = new as? String, let kept = stored(edits, path) as? String, asked.caseInsensitiveCompare(kept) != .orderedSame {
                throw FocaError.message("O valor \(raw) não serve para \(path): não é uma das opções do campo. Veja docs/comando-foca.md.")
            }
            // Campo que faltava e continua sem mudar nada: nome errado, que o decoder ignora calado.
            if value(at: steps[...], in: object) == nil, (object as AnyObject).isEqual(try JSONSerialization.jsonObject(with: JSONEncoder.foca.encode(edits))) {
                throw missing
            }
        }
        return edits
    }

    /// Os campos da legenda que o desenho aceitaria errados, caindo calado no padrão: a cor fora do formato, o peso que não
    /// existe e a fonte que não está no Mac. A cor sai como o seletor grava (com `#`, em maiúsculas: "#ffffff" não seria a
    /// Clássica), a fonte com o nome da família. `null` passa: volta ao automático.
    private static func captionValue(_ path: String, raw: String, _ value: Any) throws -> Any {
        guard path.hasPrefix("captions."), !(value is NSNull) else { return value }
        let text = value as? String ?? raw  // 000000 sem o # chega como número
        switch path {
        case "captions.textColor", "captions.highlight", "captions.boxColor":
            return try hexColor(text, alpha: true)
        case "captions.strokeColor":
            guard let hex = try? hexColor(text, alpha: true) else {
                throw FocaError.message("Cor inválida: \(raw). Use #RRGGBB, como #FF0000, ou null para a borda automática (a oposta à letra).")
            }
            return hex
        case "captions.weight":
            guard Captions.Weight(rawValue: text) != nil else {
                throw FocaError.message("Peso inválido: \(raw). Use " + Captions.Weight.allCases.map(\.rawValue).joined(separator: ", ") + ".")
            }
            return text
        case "captions.font":
            // As que começam com "." são internas do sistema: o seletor do editor as esconde.
            let families = (CTFontManagerCopyAvailableFontFamilyNames() as? [String] ?? []).filter { !$0.hasPrefix(".") }
            guard let family = families.first(where: { $0.caseInsensitiveCompare(text) == .orderedSame }) else {
                throw FocaError.message("A fonte \(raw) não está instalada neste Mac. Use o nome da família como no Catálogo de Fontes "
                                        + "(Helvetica Neue, Georgia…), ou null para a do sistema.")
            }
            return family
        default:
            return value
        }
    }

    /// O valor que ficou gravado em `path` (já preso nos limites), para a resposta de `foca set`.
    static func stored(_ edits: Edits, _ path: String) -> Any {
        let object = (try? JSONEncoder.foca.encode(edits)).flatMap { try? JSONSerialization.jsonObject(with: $0) }
        return object.flatMap { object in (try? steps(path)).flatMap { value(at: $0[...], in: object) } } ?? NSNull()
    }

    // MARK: foca background

    /// O fundo que `foca background` pede (`color`, `gradient`, `image`, `video`), guardado na galeria da pessoa como o "+" da Cena.
    /// Imagem e vídeo voltam apontando para a cópia da galeria; quem chama copia para a gravação (`Project.adopt`).
    static func background(_ arguments: [String], in library: URL = Library.folder) async throws -> Background {
        let usage = "Use: foca background <gravação> color <#RRGGBB> | gradient <#cor> <#cor>… [--angle <graus>] | image <arquivo> | video <arquivo> | default"
        guard let kind = arguments.first else { throw FocaError.message(usage) }
        var values = Array(arguments.dropFirst())
        let angle = try number("--angle", in: values) ?? BackgroundGallery.Gradient.defaultAngle
        if let i = values.firstIndex(of: "--angle") { values.removeSubrange(i...i + 1) }
        switch kind {
        case "color":
            guard values.count == 1 else { throw FocaError.message(usage) }
            let hex = try hexColor(values[0])
            try BackgroundGallery.add(color: hex, in: library)
            return .color(hex)
        case "gradient":
            let colors = try values.map { try hexColor($0) }
            guard BackgroundGallery.Gradient.colorCounts.contains(colors.count) else {
                throw FocaError.message("O degradê tem de \(BackgroundGallery.Gradient.colorCounts.lowerBound) a "
                                        + "\(BackgroundGallery.Gradient.colorCounts.upperBound) cores: \(colors.count) dadas.")
            }
            let gradient = BackgroundGallery.Gradient(colors: colors, angle: angle)
            try BackgroundGallery.add(gradient, in: library)
            return gradient.background
        case "image", "video":
            guard values.count == 1 else { throw FocaError.message(usage) }
            let url = file(values[0])
            guard FileManager.default.fileExists(atPath: url.path) else { throw FocaError.message("Arquivo não encontrado: \(url.path)") }
            if kind == "image", CIImage(contentsOf: url) == nil {
                throw FocaError.message("Não foi possível abrir \(url.lastPathComponent) como imagem. Use PNG, JPEG ou HEIC.")
            }
            if kind == "video", (try? await AVURLAsset(url: url).loadTracks(withMediaType: .video))?.isEmpty != false {
                throw FocaError.message("Não foi possível abrir \(url.lastPathComponent) como vídeo. Use MOV ou MP4.")
            }
            return try BackgroundGallery.add(file: url, in: library)
        default:
            throw FocaError.message(usage)
        }
    }

    /// `#RRGGBB` (o `#` é opcional: no shell ele abre comentário) em maiúsculas, como o seletor do editor grava; com `alpha`,
    /// também `#RRGGBBAA`.
    static func hexColor(_ value: String, alpha: Bool = false) throws -> String {
        let digits = value.hasPrefix("#") ? String(value.dropFirst()) : value
        guard digits.count == 6 || alpha && digits.count == 8, digits.allSatisfy(\.isHexDigit) else {
            throw FocaError.message("Cor inválida: \(value). Use #RRGGBB" + (alpha ? " ou #RRGGBBAA (o alfa no fim)" : "") + ", como #FF0000.")
        }
        return "#" + digits.uppercased()
    }

    /// Pede ao editor aberto nessa gravação (só ele responde) e devolve o contexto dele depois do pedido.
    @MainActor
    static func askEditor(_ project: Project, _ request: [String: String]) async throws -> [String: Any] {
        // Um app de versão antiga responde a todo pedido com o contexto, sem agir: só vale a resposta desta gravação.
        let replies = await EditorContext.ask(EditorContext.request, request)
        guard let reply = replies.first(where: { ($0["folder"] as? String).map { EditorContext.same(project.folder, $0) } == true }) else {
            throw FocaError.message("\(project.name) não está aberta no editor. Abra com: foca open \(project.name)")
        }
        if let error = reply["error"] as? String { throw FocaError.message(error) }
        guard reply["handled"] as? String == request["action"] else {
            throw FocaError.message("O Foca aberto é de uma versão antiga e não entende este pedido: feche e abra de novo.")
        }
        return reply
    }

    /// Abre a gravação no editor do app, abrindo o app se ele estiver fechado, e espera o editor carregar.
    @MainActor
    static func showInEditor(_ project: Project) async throws -> [String: Any] {
        let request = ["folder": project.folder.path]
        func ask() async throws -> Bool {
            let replies = await EditorContext.ask(EditorContext.open, request)
            if let error = replies.lazy.compactMap({ $0["error"] as? String }).first { throw FocaError.message(error) }
            return !replies.isEmpty
        }
        var answered = try await ask()
        if !answered {
            guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "app.foca.Foca") else {
                throw FocaError.message("Não achei o Foca para abrir. Abra o app e tente de novo.")
            }
            _ = try await NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
        // Cada pergunta espera meio segundo: uns 20 s para o app abrir e outros 20 para o editor carregar.
        for _ in 0..<40 where !answered { answered = try await ask() }
        guard answered else {
            throw FocaError.message("O Foca não respondeu. Se ele estava aberto numa versão antiga, feche e abra de novo.")
        }
        for _ in 0..<40 {
            let editors = await EditorContext.ask()
            if let editor = editors.first(where: { ($0["folder"] as? String).map { EditorContext.same(project.folder, $0) } == true }) {
                return editor
            }
        }
        throw FocaError.message("O Foca não abriu o editor de \(project.name) a tempo.")
    }

    /// O vídeo editado com o rosto da câmera já achado e a câmera automática já nos trechos (mede a tela parada, se falta), como no editor.
    static func editedVideo(_ project: Project, info: RecordingInfo, events: [InputEvent], edits: Edits) async throws -> EditedVideo {
        if edits.audio.denoise, info.hasMicrophone {
            do { try await VoiceCleaner.prepare(project) } catch { note("Sem remover o ruído: \(error.localizedDescription)") }
        }
        if edits.audio.normalize, info.hasMicrophone {
            let voice = project.microphone(denoised: edits.audio.denoise)
            do { try await AudioNormalizer.prepare(voice, in: project) } catch { note("Sem normalizar o áudio: \(error.localizedDescription)") }
        }
        var edits = edits
        if edits.autoCamera, info.hasCamera, !edits.keep.contains(where: \.still) {
            if project.loadStill() == nil { note("Procurando onde a tela ficou parada (uma vez só)…") }
            do { edits.markStill(try await StillScreen.load(project, info: info, events: events)) } catch {
                note("Sem a câmera automática: \(error.localizedDescription)")
            }
        }
        let video = try await EditedVideo.make(project: project, info: info, events: events, edits: edits)
        if info.hasCamera, let track = await FaceDetector.load(project) {
            video.setFace(FacePath(track, duration: info.duration), edits: edits)
        }
        return video
    }

    /// A gravação pelo nome, pela pasta ou "last", com as edições salvas (ou as iniciais).
    @MainActor
    static func open(_ arguments: [String]) throws -> (Project, RecordingInfo, [InputEvent], Edits) {
        guard let name = arguments.first else { throw FocaError.message("Diga qual gravação. Veja: foca list") }
        let projects = Library.projects()
        let project: Project? = if name == "last" {
            projects.max { ((try? $0.loadInfo())?.createdAt ?? .distantPast) < ((try? $1.loadInfo())?.createdAt ?? .distantPast) }
        } else if name.hasSuffix(".foca") || name.contains("/") {
            Project(folder: URL(filePath: name).standardizedFileURL)
        } else {
            projects.first { $0.name == name }
        }
        guard let project, FileManager.default.fileExists(atPath: project.infoURL.path) else {
            throw FocaError.message("Gravação não encontrada: \(name). Veja: foca list")
        }
        let info = try project.loadInfo()
        let events = (try? project.loadEvents()) ?? []
        return try (project, info, events, project.loadEdits(info: info, events: events,
                                                              background: MacWallpapers.current(for: project).map(Background.image)))
    }

    /// Título e última exportação, quando há, do library.json.
    static func entryFields(_ entry: LibraryEntry) -> [String: Any] {
        var fields: [String: Any] = [:]
        fields["title"] = entry.title
        fields["exportedAt"] = entry.exportedAt?.ISO8601Format()
        return fields
    }

    /// Aplica `change` e grava o edits.json; o editor aberto nessa gravação mostra a mudança na hora.
    @discardableResult
    static func save(_ project: Project, _ edits: Edits, events: [InputEvent], info: RecordingInfo,
                     _ change: (inout Edits) throws -> Void) throws -> Edits {
        // relê: um comando demorado não grava por cima do que a pessoa mudou no editor enquanto ele rodava
        try project.lockingEdits {
            var edits = FileManager.default.fileExists(atPath: project.editsURL.path) ? try project.loadEdits(info: info, events: events) : edits
            try change(&edits)
            try project.save(edits)
            return edits
        }
    }

    /// Caminho dado no terminal, relativo à pasta atual. `currentDirectory()` termina em "/": sem isso a pasta atual
    /// seria tratada como arquivo e o caminho cairia na pasta de cima.
    static func file(_ path: String) -> URL {
        URL(filePath: path, relativeTo: .currentDirectory()).absoluteURL
    }

    /// As opções `--` de cada comando. De fora: os que conferem as suas (`record`, `list`, `add-presenter`…) e os que recebem
    /// texto livre, como um título (`rename`, `marker`, `set`, `style`).
    private static let knownOptions: [String: Set<String>] = [
        "export": ["--resolution", "--fps", "--codec", "--maximum-quality", "--aspect", "--loop", "--start", "--end"],
        "zoom": ["--start", "--end", "--x", "--y", "--scale", "--all"],
        "caption": ["--text", "--start", "--end"],
        "media": ["--start", "--from", "--to", "--volume", "--file", "--audio", "--sync"],
        "background": ["--angle"], "cut-silences": ["--ignore-activity"], "frame": ["--raw"], "seek": ["--play"],
        "info": [], "transcript": [], "auto-camera": [], "keep": [], "cut": [], "move": [], "split": [], "duplicate": [], "trim": [],
        "speed": [], "fade": [], "delete": [], "aspect": [], "source": [], "events": [], "timeline": [], "context": [], "open": [],
        "select": [], "edits": [], "captions": [], "srt": [], "denoise": [], "backgrounds": [], "cursor": [], "click": [], "add-audio": [],
    ]

    /// Uma opção que o comando não conhece é erro: ignorada, `--start=5` exportava o vídeo inteiro e respondia que deu certo.
    static func checkOptions(_ command: String, _ rest: [String]) throws {
        guard let known = knownOptions[command], let wrong = rest.first(where: { $0.hasPrefix("--") && !known.contains($0) }) else { return }
        let parts = wrong.split(separator: "=", maxSplits: 1).map(String.init)
        if parts.count == 2, known.contains(parts[0]) { throw FocaError.message("Separe o valor com um espaço: \(parts[0]) \(parts[1])") }
        throw FocaError.message("foca \(command) não tem a opção \(wrong). "
                                + (known.isEmpty ? "Ele não tem opções. Veja: foca help" : "As que ele tem: \(known.sorted().joined(separator: ", "))"))
    }

    /// O valor depois de `name`; nil sem a opção. Só o "--" conta como outra opção: um negativo (`--start -1`) é valor.
    static func option(_ name: String, in arguments: [String]) throws -> String? {
        guard let i = arguments.firstIndex(of: name) else { return nil }
        guard arguments.indices.contains(i + 1), !arguments[i + 1].hasPrefix("--") else { throw FocaError.message("\(name) precisa de um valor.") }
        return arguments[i + 1]
    }

    static func output(_ value: Any, precise: Bool = false) {
        guard let data = try? JSONSerialization.data(withJSONObject: precise ? value : rounded(value), options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8) else { return }
        print(text)
    }

    /// Tempos com 2 casas: 1.5000000000000002 só atrapalha quem lê.
    private static func rounded(_ value: Any) -> Any {
        switch value {
        // Booleano lido de um JSON é NSNumber e passaria como Double, virando 0 ou 1.
        case let flag as NSNumber where CFGetTypeID(flag) == CFBooleanGetTypeID(): flag
        // O tempo exato dos marcadores também passa como Double e perderia a precisão aqui.
        case let decimal as NSDecimalNumber: decimal
        case let number as Double: NSDecimalNumber(string: String(format: "%.2f", number))
        case let array as [Any]: array.map(rounded)
        case let dictionary as [String: Any]: dictionary.mapValues(rounded)
        default: value
        }
    }

    static func note(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }

    static func fail(_ message: String) {
        FileHandle.standardError.write(Data(("foca: " + message + "\n").utf8))
    }
}
