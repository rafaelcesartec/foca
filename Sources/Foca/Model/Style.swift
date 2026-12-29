import Foundation

/// Um visual salvo para reaproveitar em outros vídeos: tudo que não depende do conteúdo da gravação (fundo,
/// moldura, cursor, teclas, câmera, legenda, exportação). Cortes, zooms e o texto das legendas são de cada vídeo.
struct Style: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var frame = FrameStyle()
    var cursor = CursorStyle()
    var keystrokes = KeystrokeStyle()
    var camera = CameraStyle()
    var export = ExportSettings()
    var captionSize = 1.0

    /// O visual de `edits`, com este nome.
    init(name: String, from edits: Edits) {
        self.name = name
        frame = edits.frame
        cursor = edits.cursor
        keystrokes = edits.keystrokes
        camera = edits.camera
        export = edits.export
        captionSize = edits.captions?.size ?? 1
    }

    /// Se `edits` já está com este visual (para marcar o estilo em uso).
    func isApplied(to edits: Edits, hasCamera: Bool) -> Bool {
        var applied = edits
        applied.apply(self, hasCamera: hasCamera)
        // Cada um guarda a sua cópia do fundo: vale o arquivo, não o caminho.
        if let mine = applied.frame.background.file,
           edits.frame.background.file.map({ BackgroundGallery.isSameFile(mine, $0) }) == true || !FileManager.default.fileExists(atPath: mine.path) {
            applied.frame.background = edits.frame.background
        }
        return applied == edits
    }

    static let focaName = "Padrão do Foca"  // o nome que o comando `foca` entende, sempre em português; a tela mostra `String(localized:)` em `foca(for:)`

    /// O visual que `Project.loadEdits` dá a uma gravação nova sem estilo escolhido.
    static func foca(for info: RecordingInfo, background: Background?) -> Style {
        var edits = Edits.initial(info: info, events: [])
        if let background { edits.frame.background = background }
        return Style(name: String(localized: "Padrão do Foca"), from: edits)
    }
}

extension Style {
    /// A pasta com a cópia do fundo deste estilo, ao lado do `styles.json`.
    private func backgroundFolder(in library: URL) -> URL {
        BackgroundGallery.folder(in: library).appending(path: "styles/\(id.uuidString)", directoryHint: .isDirectory)
    }

    /// O estilo ainda não tem a sua cópia do fundo, que mora numa gravação ou na galeria e pode sair de lá.
    fileprivate func needsCopy(in library: URL) -> Bool {
        copiesBackground && frame.background.file?.deletingLastPathComponent().standardizedFileURL != backgroundFolder(in: library).standardizedFileURL
    }

    fileprivate mutating func keepBackground(in library: URL) throws {
        guard needsCopy(in: library), let file = frame.background.file else { return }
        let folder = backgroundFolder(in: library), copy = folder.appending(path: file.lastPathComponent)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: copy.path) { try FileManager.default.removeItem(at: copy) }
        try FileManager.default.copyItem(at: file, to: copy)
        frame.background = frame.background.replacingFile(copy)
    }

    /// Tira do disco a cópia que `now`, este estilo depois da mudança (nil: apagado), não usa mais.
    fileprivate func removeOldCopies(now: Style?, in library: URL) {
        let files = FileManager.default, folder = backgroundFolder(in: library)
        let used = now?.frame.background.file
        guard used?.deletingLastPathComponent().standardizedFileURL == folder.standardizedFileURL else {
            try? files.removeItem(at: folder)
            return
        }
        for file in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.lastPathComponent != used?.lastPathComponent {
            try? files.removeItem(at: file)
        }
    }

    /// Onde o fundo está agora: a cópia do estilo (a pasta das gravações pode ter mudado de lugar) ou, se a gravação de onde ele
    /// saiu foi apagada antes de haver cópia, a mesma peça na galeria.
    fileprivate mutating func findBackground(in library: URL) {
        guard let file = frame.background.file else { return }
        let exists = { (url: URL) in FileManager.default.fileExists(atPath: url.path) }
        let copy = backgroundFolder(in: library).appending(path: file.lastPathComponent)
        if exists(copy) { return frame.background = frame.background.replacingFile(copy) }
        guard !exists(file) else { return }
        let gallery = ["images", "videos"].map { BackgroundGallery.folder(in: library).appending(path: "\($0)/\(file.lastPathComponent)") }
        if let piece = gallery.first(where: exists) { frame.background = frame.background.replacingFile(piece) }
    }

    /// O fundo que se copia: o que mora numa gravação ou na pasta `backgrounds` (galeria e estilos). Um vídeo do macOS (~300 MB)
    /// continua valendo de onde está.
    fileprivate var copiesBackground: Bool {
        guard let file = frame.background.file, FileManager.default.fileExists(atPath: file.path) else { return false }
        return file.pathComponents.contains { $0.hasSuffix(".foca") || $0 == "backgrounds" }
    }
}

extension Project {
    /// `style` com o fundo já copiado para esta gravação, pronto para `Edits.apply`. O arquivo que não existe mais em lugar
    /// nenhum não apaga o fundo que o vídeo tem (`current`).
    func adopt(_ style: Style, over current: Background) throws -> Style {
        var style = style
        if let file = style.frame.background.file, !FileManager.default.fileExists(atPath: file.path) { style.frame.background = current }
        guard style.copiesBackground else { return style }
        style.frame.background = try adopt(style.frame.background)
        return style
    }
}

extension Style {
    // Campo que falta fica no padrão: um estilo escrito à mão por um agente não derruba o styles.json inteiro.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Style(name: "", from: Edits(keep: [], zoom: []))
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        frame = try c.decodeIfPresent(FrameStyle.self, forKey: .frame) ?? d.frame
        cursor = try c.decodeIfPresent(CursorStyle.self, forKey: .cursor) ?? d.cursor
        keystrokes = try c.decodeIfPresent(KeystrokeStyle.self, forKey: .keystrokes) ?? d.keystrokes
        camera = try c.decodeIfPresent(CameraStyle.self, forKey: .camera) ?? d.camera
        export = try c.decodeIfPresent(ExportSettings.self, forKey: .export) ?? d.export
        captionSize = try c.decodeIfPresent(Double.self, forKey: .captionSize) ?? 1
    }
}

extension Edits {
    /// Aplica só o visual de `style`: o que aparece em cada trecho (tela, câmera) é do vídeo, não do estilo.
    mutating func apply(_ style: Style, hasCamera: Bool) {
        frame = style.frame
        cursor = style.cursor
        keystrokes = style.keystrokes
        camera = style.camera
        export = style.export
        captions?.size = style.captionSize
    }
}

/// Os estilos da pessoa e qual deles vale para as gravações novas (nenhum = o padrão do Foca). Num arquivo ao lado
/// das gravações, para um agente também ler e mudar.
struct StyleBook: Codable, Equatable, Sendable {
    var styles: [Style] = []
    var forNewVideos: UUID?
    /// A última exportação escolhida no editor: o próximo vídeo novo abre com ela, porque é gosto da pessoa.
    var lastExport: ExportSettings?

    static var url: URL { Library.folder.appending(path: "styles.json") }

    /// O estilo das gravações novas, se ainda existe.
    var newVideoStyle: Style? { styles.first { $0.id == forNewVideos } }

    /// Sem arquivo (ou ilegível), a lista vazia: o padrão do Foca vale. Só para mostrar; quem grava usa `read`.
    static func load(from url: URL = url) -> StyleBook {
        (try? read(from: url)) ?? StyleBook()
    }

    /// Sem arquivo, a lista vazia; um arquivo que existe e não dá para ler é erro, para não ser gravado por cima.
    static func read(from url: URL = url) throws -> StyleBook {
        guard FileManager.default.fileExists(atPath: url.path) else { return StyleBook() }
        do {
            var book = try JSONDecoder().decode(StyleBook.self, from: Data(contentsOf: url))
            for i in book.styles.indices { book.styles[i].findBackground(in: url.deletingLastPathComponent()) }
            return book
        } catch {
            throw FocaError.message(String(localized: "Não foi possível ler styles.json (\(error.localizedDescription)). Corrija o arquivo ou apague-o para começar uma lista nova: \(url.path)"))
        }
    }

    func save(to url: URL = url) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder.foca.encode(self).write(to: url, options: .atomic)
    }

    mutating func replace(_ id: UUID, from edits: Edits) {
        guard let i = styles.firstIndex(where: { $0.id == id }) else { return }
        var style = Style(name: styles[i].name, from: edits)
        style.id = id
        styles[i] = style
    }

    mutating func remove(_ id: UUID) {
        styles.removeAll { $0.id == id }
        if forNewVideos == id { forNewVideos = nil }
    }

    /// Lê, muda e grava de novo: duas janelas abertas não apagam o que a outra salvou.
    @discardableResult
    static func update(at url: URL = url, _ change: (inout StyleBook) throws -> Void) throws -> StyleBook {
        let before = try read(from: url), library = url.deletingLastPathComponent()
        var book = before
        try change(&book)
        for i in book.styles.indices { try book.styles[i].keepBackground(in: library) }
        try book.save(to: url)
        for style in before.styles { style.removeOldCopies(now: book.styles.first { $0.id == style.id }, in: library) }
        return book
    }

    /// Os estilos de antes de cada um ter a sua cópia do fundo ganham a deles enquanto a gravação de origem ainda existe.
    static func keepBackgrounds(at url: URL = url) throws {
        let library = url.deletingLastPathComponent()
        guard try read(from: url).styles.contains(where: { $0.needsCopy(in: library) }) else { return }
        try update(at: url) { _ in }
    }
}
