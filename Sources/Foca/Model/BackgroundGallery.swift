import Foundation
import UniformTypeIdentifiers

/// Os fundos da pessoa, para todos os projetos: a pasta `backgrounds` ao lado das gravações. Imagens e vídeos são
/// arquivos (`images/`, `videos/`); cores e degradês ficam em `gallery.json`, do mais velho ao mais novo.
/// Um projeto que usa uma peça guarda a própria cópia (`Project.adopt`): remover da galeria nunca muda um vídeo.
enum BackgroundGallery {
    static func folder(in library: URL = Library.folder) -> URL { library.appending(path: "backgrounds", directoryHint: .isDirectory) }

    /// Um degradê da pessoa: de 2 a 5 cores, igualmente espaçadas.
    struct Gradient: Codable, Equatable, Hashable, Sendable {
        var colors: [String]
        var angle: Double
        static let colorCounts = 2...5
        static let defaultAngle = 135.0
        var background: Background { .custom(colors, angle: angle) }
    }

    private struct Saved: Codable {
        var colors: [String] = []
        var gradients: [Gradient] = []

        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            colors = try c.decodeIfPresent([String].self, forKey: .colors) ?? []
            gradients = try c.decodeIfPresent([Gradient].self, forKey: .gradients) ?? []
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

    /// As cores da pessoa, a mais nova primeiro.
    static func colors(in library: URL = Library.folder) -> [String] { saved(library).colors.reversed() }

    /// Os degradês da pessoa, o mais novo primeiro.
    static func gradients(in library: URL = Library.folder) -> [Gradient] { saved(library).gradients.reversed() }

    /// As imagens da pessoa, a mais nova primeiro: quem adiciona uma imagem quer usar ela.
    static func images(in library: URL = Library.folder) -> [URL] { files("images", in: library).reversed() }

    /// Os vídeos da pessoa, o mais novo primeiro.
    static func videos(in library: URL = Library.folder) -> [URL] { files("videos", in: library).reversed() }

    private static func files(_ kind: String, in library: URL) -> [URL] {
        let folder = folder(in: library).appending(path: kind, directoryHint: .isDirectory)
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey],
                                                                 options: .skipsHiddenFiles)) ?? []
        func date(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast }
        return urls.sorted { (date($0), $0.lastPathComponent) < (date($1), $1.lastPathComponent) }
    }

    /// Cor repetida (sem diferenciar maiúsculas) não entra duas vezes.
    static func add(color hex: String, in library: URL = Library.folder) throws {
        var list = saved(library)
        guard !list.colors.contains(where: { $0.caseInsensitiveCompare(hex) == .orderedSame }) else { return }
        list.colors.append(hex)
        try save(list, library)
    }

    static func add(_ gradient: Gradient, in library: URL = Library.folder) throws {
        var list = saved(library)
        guard !list.gradients.contains(gradient) else { return }
        list.gradients.append(gradient)
        try save(list, library)
    }

    /// Copia uma imagem ou um vídeo para a galeria e devolve o fundo que aponta para a cópia.
    static func add(file: URL, in library: URL = Library.folder) throws -> Background {
        let isVideo = UTType(filenameExtension: file.pathExtension)?.conforms(to: .movie) == true
        let folder = folder(in: library).appending(path: isVideo ? "videos" : "images", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let base = file.deletingPathExtension().lastPathComponent, ext = file.pathExtension
        var destination = folder.appending(path: file.lastPathComponent), n = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            destination = folder.appending(path: "\(base) \(n)" + (ext.isEmpty ? "" : ".\(ext)"))
            n += 1
        }
        try FileManager.default.copyItem(at: file, to: destination)
        // A cópia herda a data do original; a ordem da galeria é a da chegada.
        try FileManager.default.setAttributes([.creationDate: Date()], ofItemAtPath: destination.path)
        return isVideo ? .video(destination) : .image(destination)
    }

    /// Tira uma peça da galeria; só as da pessoa saem, e outro tipo de fundo não faz nada.
    static func remove(_ background: Background, in library: URL = Library.folder) throws {
        switch background {
        case .color(let hex):
            var list = saved(library)
            list.colors.removeAll { $0.caseInsensitiveCompare(hex) == .orderedSame }
            try save(list, library)
        case .custom(let colors, let angle):
            var list = saved(library)
            list.gradients.removeAll { $0 == Gradient(colors: colors, angle: angle) }
            try save(list, library)
        case .image(let url), .video(let url):
            guard url.standardizedFileURL.path.hasPrefix(folder(in: library).standardizedFileURL.path) else { return }
            try FileManager.default.removeItem(at: url)
        case .gradient, .wallpaper:
            break
        }
    }

    /// O mesmo arquivo ou uma cópia dele: vale pelo nome e pelo tamanho.
    static func isSameFile(_ a: URL, _ b: URL) -> Bool {
        if a.standardizedFileURL == b.standardizedFileURL { return true }
        guard a.lastPathComponent == b.lastPathComponent else { return false }
        func size(_ url: URL) -> Int? { (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize }
        return size(a) == size(b)
    }

    /// Se a peça está na galeria da pessoa (e tem o "×").
    static func contains(_ background: Background, in library: URL = Library.folder) -> Bool {
        switch background {
        case .color(let hex): colors(in: library).contains { $0.caseInsensitiveCompare(hex) == .orderedSame }
        case .custom(let colors, let angle): gradients(in: library).contains(Gradient(colors: colors, angle: angle))
        case .image(let url): images(in: library).contains { $0.standardizedFileURL == url.standardizedFileURL }
        case .video(let url): videos(in: library).contains { $0.standardizedFileURL == url.standardizedFileURL }
        case .gradient, .wallpaper: false
        }
    }
}
