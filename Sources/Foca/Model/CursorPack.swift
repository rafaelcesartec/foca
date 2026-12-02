import Foundation

/// O papel de um cursor, com o nome do CSS/W3C (`cursor: pointer`): o pacote traz uma imagem por papel e o Foca troca,
/// em cada instante, o cursor gravado pelo do pacote com o mesmo papel.
enum CursorRole: String, CaseIterable, Sendable {
    case `default`, pointer, text, grab, grabbing, crosshair, help, copy, alias
    case contextMenu = "context-menu", notAllowed = "not-allowed", verticalText = "vertical-text"
    case colResize = "col-resize", rowResize = "row-resize", ewResize = "ew-resize", nsResize = "ns-resize"
    case nResize = "n-resize", sResize = "s-resize", eResize = "e-resize", wResize = "w-resize"

    /// O papel que vale por este: `col-resize` e `ew-resize` são o mesmo cursor, e `row-resize` e `ns-resize` também.
    var synonym: CursorRole? {
        switch self {
        case .colResize: .ewResize
        case .ewResize: .colResize
        case .rowResize: .nsResize
        case .nsResize: .rowResize
        default: nil
        }
    }

    /// A ponta sem `hotspot` no pacote: no canto de cima à esquerda nas setas e menus, no meio nos outros (fração da imagem).
    var defaultHotspot: [Double] {
        [.default, .contextMenu, .copy, .alias, .help].contains(self) ? [0, 0] : [0.5, 0.5]
    }
}

/// Um pacote de cursor: uma pasta com uma imagem PNG ou SVG por papel e, opcional, o `cursor.json` abaixo.
/// Sem o JSON, o papel sai do nome do arquivo (`pointer.png`; nome que não é papel vira `default`) e a ponta, de `defaultHotspot`.
struct CursorPack: Codable, Equatable, Sendable {
    var name = ""  // vazio: o nome da pasta
    var author: String?
    /// Papel (`CursorRole.rawValue`) → imagem. Papel que o Foca não conhece fica de fora (`entries`).
    var cursors: [String: Entry] = [:]

    struct Entry: Codable, Equatable, Sendable {
        var file: String        // dentro da pasta do pacote
        var hotspot: [Double]?  // [x, y]: o ponto de clique em fração da imagem, de 0 a 1, origem em cima à esquerda
        var height: Double?     // em pontos; sem ela, a altura do cursor do macOS daquele papel
    }

    var entries: [CursorRole: Entry] {
        Dictionary(uniqueKeysWithValues: cursors.compactMap { key, entry in CursorRole(rawValue: key).map { ($0, entry) } })
    }

    static let fileName = "cursor.json"

    /// Lê a pasta de um pacote e confere que dá para usar; o que está errado vira um `FocaError` que diz o quê.
    static func load(from folder: URL) throws -> CursorPack {
        let files = FileManager.default, label = "“\(folder.lastPathComponent)”"
        var pack = CursorPack()
        let json = folder.appending(component: fileName)
        if files.fileExists(atPath: json.path) {
            do { pack = try JSONDecoder().decode(CursorPack.self, from: Data(contentsOf: json)) } catch {
                throw FocaError.message(String(localized: "Não foi possível ler o cursor.json de \(label) (\(error.localizedDescription)). Ele precisa de {\"cursors\": {\"default\": {\"file\": \"default.svg\"}}}."))
            }
            for (key, entry) in pack.cursors.sorted(by: { $0.key < $1.key }) where CursorRole(rawValue: key) != nil {
                guard files.fileExists(atPath: folder.appending(component: entry.file).path) else {
                    throw FocaError.message(String(localized: "O cursor.json de \(label) aponta “\(key)” para “\(entry.file)”, que não está na pasta."))
                }
                if let hotspot = entry.hotspot, hotspot.count != 2 || !hotspot.allSatisfy({ (0...1).contains($0) }) {
                    throw FocaError.message(String(localized: "O hotspot de “\(key)” em \(label) precisa ser [x, y], cada um de 0 a 1."))
                }
                if let height = entry.height, height <= 0 {
                    throw FocaError.message(String(localized: "A height de “\(key)” em \(label) precisa ser maior que zero."))
                }
            }
            guard !pack.entries.isEmpty else {
                let roles = CursorRole.allCases.prefix(4).map(\.rawValue).joined(separator: ", ")
                throw FocaError.message(String(localized: "O cursor.json de \(label) não tem nenhum papel conhecido (\(roles)…)."))
            }
        } else {
            let images = ((try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
                .filter { ["png", "svg"].contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            guard !images.isEmpty else {
                throw FocaError.message(String(localized: "A pasta \(label) não tem nenhuma imagem PNG ou SVG de cursor (default.svg, pointer.png, text.svg…)."))
            }
            func role(_ url: URL) -> CursorRole? { CursorRole(rawValue: url.deletingPathExtension().lastPathComponent.lowercased()) }
            for image in images { if let role = role(image) { pack.cursors[role.rawValue] = Entry(file: image.lastPathComponent) } }
            // O primeiro nome que não é papel vale como a seta, se a pasta não traz uma.
            if pack.cursors["default"] == nil, let other = images.first(where: { role($0) == nil }) {
                pack.cursors["default"] = Entry(file: other.lastPathComponent)
            }
        }
        if pack.name.isEmpty { pack.name = folder.lastPathComponent }
        return pack
    }
}

extension CursorPack {
    // Só `cursors` é obrigatório: um cursor.json escrito à mão não precisa de nome nem de autor.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        author = try c.decodeIfPresent(String.self, forKey: .author)
        cursors = try c.decode([String: Entry].self, forKey: .cursors)
    }

    /// Os pacotes da pessoa, para todos os projetos: a pasta `cursors` ao lado das gravações e dos fundos.
    static func folder(in library: URL = Library.folder) -> URL { library.appending(path: "cursors", directoryHint: .isDirectory) }

    /// As pastas dos pacotes da pessoa, a mais nova primeiro: quem traz um pacote quer usar ele.
    static func installed(in library: URL = Library.folder) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder(in: library), includingPropertiesForKeys: [.creationDateKey, .isDirectoryKey],
                                                                 options: .skipsHiddenFiles)) ?? []
        func date(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast }
        return urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
            .sorted { (date($0), $0.lastPathComponent) < (date($1), $1.lastPathComponent) }.reversed()
    }

    /// Guarda um pacote na biblioteca e devolve a pasta dele. `sources` é a pasta do pacote ou imagens soltas (um arquivo dá o
    /// nome ao pacote; vários, o nome da pasta onde estão). Um de mesmo nome é trocado: quem refaz o pacote o instala de novo.
    /// O que não presta falha antes de mexer na biblioteca.
    @discardableResult
    static func install(_ sources: [URL], in library: URL = Library.folder) throws -> URL {
        guard let first = sources.first else { throw FocaError.message(String(localized: "Escolha a pasta de um pacote de cursor ou as imagens.")) }
        let files = FileManager.default
        if let missing = sources.first(where: { !files.fileExists(atPath: $0.path) }) {
            throw FocaError.message(String(localized: "Não encontrei \(missing.path)."))
        }
        let isFolder = sources.count == 1 && (try? first.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
        let name = isFolder ? first.lastPathComponent
            : sources.count == 1 ? first.deletingPathExtension().lastPathComponent : first.deletingLastPathComponent().lastPathComponent
        // Monta numa pasta escondida com o nome final (as mensagens de erro dizem o nome certo) e só então troca o que havia.
        let root = folder(in: library), holder = root.appending(component: ".novo-\(UUID().uuidString)", directoryHint: .isDirectory)
        let staging = holder.appending(component: name, directoryHint: .isDirectory)
        try files.createDirectory(at: holder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: holder) }
        if isFolder {
            try files.copyItem(at: first, to: staging)
        } else {
            try files.createDirectory(at: staging, withIntermediateDirectories: true)
            for source in sources { try files.copyItem(at: source, to: staging.appending(component: source.lastPathComponent)) }
        }
        _ = try load(from: staging)
        let destination = root.appending(component: name, directoryHint: .isDirectory)
        if files.fileExists(atPath: destination.path) { try files.removeItem(at: destination) }
        try files.moveItem(at: staging, to: destination)
        return destination
    }

    /// Tira um pacote da biblioteca; só os de dentro dela saem. As gravações que o usam guardam a própria cópia.
    static func remove(_ pack: URL, in library: URL = Library.folder) throws {
        guard pack.standardizedFileURL.path.hasPrefix(folder(in: library).standardizedFileURL.path + "/") else { return }
        try FileManager.default.removeItem(at: pack)
    }
}
