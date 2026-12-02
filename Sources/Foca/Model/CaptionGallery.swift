import Foundation

/// Os estilos de legenda da pessoa, para todos os projetos: `captions/gallery.json` ao lado das gravações, do mais velho
/// ao mais novo. Um projeto que usa um estilo guarda a própria cópia (os campos ficam no edits.json): remover da galeria
/// nunca muda um vídeo.
enum CaptionGallery {
    static func folder(in library: URL = Library.folder) -> URL { library.appending(path: "captions", directoryHint: .isDirectory) }

    private struct Saved: Codable {
        var styles: [Captions.Look] = []

        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            styles = try c.decodeIfPresent([Captions.Look].self, forKey: .styles) ?? []
        }
    }

    private static func listURL(_ library: URL) -> URL { folder(in: library).appending(path: "gallery.json") }

    private static func saved(_ library: URL) -> Saved {
        (try? Data(contentsOf: listURL(library))).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    }

    private static func save(_ saved: Saved, _ library: URL) throws {
        try FileManager.default.createDirectory(at: folder(in: library), withIntermediateDirectories: true)
        try JSONEncoder.foca.encode(saved).write(to: listURL(library), options: .atomic)
    }

    /// Os estilos da pessoa, do mais velho ao mais novo.
    static func styles(in library: URL = Library.folder) -> [Captions.Look] { saved(library).styles }

    /// Um estilo igual a outro já guardado não entra duas vezes.
    static func add(_ look: Captions.Look, in library: URL = Library.folder) throws {
        var list = saved(library)
        guard !list.styles.contains(look) else { return }
        list.styles.append(look)
        try save(list, library)
    }

    static func remove(_ look: Captions.Look, in library: URL = Library.folder) throws {
        var list = saved(library)
        list.styles.removeAll { $0 == look }
        try save(list, library)
    }
}
