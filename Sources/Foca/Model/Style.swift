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
            return try JSONDecoder().decode(StyleBook.self, from: Data(contentsOf: url))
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
        var book = try read(from: url)
        try change(&book)
        try book.save(to: url)
        return book
    }
}
