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
        if let mine = applied.frame.background.file, let theirs = edits.frame.background.file, BackgroundGallery.isSameFile(mine, theirs) {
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
    // shortcut: apagar o estilo deixa a cópia no disco (no APFS ela divide os dados com o original); limpar se a pasta pesar.
    private func backgroundFolder(in library: URL) -> URL {
        BackgroundGallery.folder(in: library).appending(path: "styles/\(id.uuidString)", directoryHint: .isDirectory)
    }

    /// Guarda uma cópia do fundo que mora numa gravação: ela pode ir para o Lixo, e o estilo continua.
    mutating func keepBackground(in library: URL) throws {
        guard let file = frame.background.file, Self.isInRecording(file), FileManager.default.fileExists(atPath: file.path) else { return }
        let folder = backgroundFolder(in: library), copy = folder.appending(path: file.lastPathComponent)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: copy.path) { try FileManager.default.removeItem(at: copy) }
        try FileManager.default.copyItem(at: file, to: copy)
        frame.background = frame.background.replacingFile(copy)
    }

    /// Se a pasta das gravações mudou de lugar, a cópia do fundo foi junto e o caminho salvo ficou velho.
    fileprivate mutating func findBackground(in library: URL) {
        guard let file = frame.background.file else { return }
        let copy = backgroundFolder(in: library).appending(path: file.lastPathComponent)
        if FileManager.default.fileExists(atPath: copy.path) { frame.background = frame.background.replacingFile(copy) }
    }

    /// O fundo que cada vídeo copia para si: a cópia do estilo ou, num estilo antigo, o arquivo da gravação de onde ele saiu.
    /// Um vídeo do macOS (~300 MB) continua valendo de onde está.
    fileprivate var copiesBackground: Bool {
        guard let file = frame.background.file, FileManager.default.fileExists(atPath: file.path) else { return false }
        return file.deletingLastPathComponent().lastPathComponent == id.uuidString || Self.isInRecording(file)
    }

    private static func isInRecording(_ file: URL) -> Bool { file.pathComponents.contains { $0.hasSuffix(".foca") } }
}

extension Project {
    /// `style` com o fundo já copiado para esta gravação, pronto para `Edits.apply`.
    func adopt(_ style: Style) throws -> Style {
        guard style.copiesBackground else { return style }
        var style = style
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

    /// Guarda o visual de `edits` num estilo novo.
    mutating func add(_ name: String, from edits: Edits, in library: URL = Library.folder) throws {
        var style = Style(name: name, from: edits)
        try style.keepBackground(in: library)
        styles.append(style)
    }

    mutating func replace(_ id: UUID, from edits: Edits, in library: URL = Library.folder) throws {
        guard let i = styles.firstIndex(where: { $0.id == id }) else { return }
        var style = Style(name: styles[i].name, from: edits)
        style.id = id
        try style.keepBackground(in: library)
        styles[i] = style
    }

    mutating func remove(_ id: UUID) {
        styles.removeAll { $0.id == id }
        if forNewVideos == id { forNewVideos = nil }
    }

    /// Lê, muda e grava de novo: duas janelas abertas não apagam o que a outra salvou.
    @discardableResult
    static func update(at url: URL = url, _ change: (inout StyleBook) throws -> Void) throws -> StyleBook {
        var book = try read(from: url)
        try change(&book)
        try book.save(to: url)
        return book
    }
}
