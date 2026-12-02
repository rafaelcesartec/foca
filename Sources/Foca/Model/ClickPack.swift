import Foundation

/// Um pacote de efeito de clique: uma pasta com a animação (JXL animado, ou WebP ou PNG animado, com transparência) e,
/// opcional, o `click.json` abaixo. A cada clique o Foca toca a animação inteira uma vez no ponto do clique.
/// Sem o JSON, a animação é o primeiro arquivo da pasta nessa ordem de formato, e o nome do efeito é o da pasta.
/// Uma pasta só com quadros PNG parados (001.png, 002.png…) também serve: ao instalar, o Foca junta os quadros num PNG animado.
struct ClickPack: Codable, Equatable, Sendable {
    var name = ""  // vazio: o nome da pasta
    var file = ""  // dentro da pasta do pacote; vazio: o primeiro arquivo de `extensions`
    /// O ponto da animação que fica sobre o clique, em fração da imagem de 0 a 1, origem em cima à esquerda; padrão o centro.
    var anchor: [Double]?
    /// A altura da animação, em fração do lado menor do vídeo; padrão 0,2.
    var size: Double?
    /// Desenhada em branco (ou em cinzas): o Foca pinta com a cor escolhida no painel, o branco vira a cor e o cinza um tom
    /// mais escuro dela. Sem ele, a animação traz as próprias cores e a escolha de cor fica travada.
    var tint: Bool?
    /// Quadros por segundo ao juntar quadros PNG soltos, de 1 a 60; padrão 30. Não vale para uma animação pronta.
    var fps: Double?

    static let fileName = "click.json"
    /// Os formatos, do principal aos alternativos: o Foca só lê (ImageIO); grava só ao juntar quadros soltos (`ClickAnimation.validate`).
    static let extensions = ["jxl", "webp", "png"]

    var anchorPoint: [Double] { anchor ?? [0.5, 0.5] }
    var height: Double { size ?? 0.2 }
    var tinted: Bool { tint ?? false }

    /// Lê a pasta de um pacote e confere que dá para usar; o que está errado vira um `FocaError` que diz o quê.
    /// Que a animação se mexe só o Render sabe (`ClickAnimation.validate`): aqui não se abre mídia.
    static func load(from folder: URL) throws -> ClickPack {
        let files = FileManager.default, label = "“\(folder.lastPathComponent)”"
        var pack = ClickPack()
        let json = folder.appending(component: fileName)
        if files.fileExists(atPath: json.path) {
            do { pack = try JSONDecoder().decode(ClickPack.self, from: Data(contentsOf: json)) } catch {
                throw FocaError.message(String(localized: "Não foi possível ler o click.json de \(label) (\(error.localizedDescription)). Ele é como {\"name\": \"Clique\", \"file\": \"clique.jxl\", \"anchor\": [0.5, 0.5], \"size\": 0.2}."))
            }
        }
        if pack.file.isEmpty {
            let names = ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).filter { !$0.hasPrefix(".") }
            func rank(_ name: String) -> Int? { extensions.firstIndex(of: (name as NSString).pathExtension.lowercased()) }
            guard let found = names.filter({ rank($0) != nil }).min(by: { (rank($0)!, $0) < (rank($1)!, $1) }) else {
                throw FocaError.message(String(localized: "A pasta \(label) não tem nenhuma animação .jxl, .webp ou .png."))
            }
            pack.file = found
        }
        guard extensions.contains((pack.file as NSString).pathExtension.lowercased()) else {
            throw FocaError.message(String(localized: "O arquivo “\(pack.file)” de \(label) precisa ser .jxl, .webp ou .png (animados)."))
        }
        guard files.fileExists(atPath: folder.appending(component: pack.file).path) else {
            throw FocaError.message(String(localized: "O click.json de \(label) aponta para “\(pack.file)”, que não está na pasta."))
        }
        if let anchor = pack.anchor, anchor.count != 2 || !anchor.allSatisfy({ (0...1).contains($0) }) {
            throw FocaError.message(String(localized: "O anchor de \(label) precisa ser [x, y], cada um de 0 a 1."))
        }
        if let size = pack.size, !(size > 0) {
            throw FocaError.message(String(localized: "O size de \(label) precisa ser maior que zero."))
        }
        if let fps = pack.fps, !(1...60).contains(fps) {
            throw FocaError.message(String(localized: "O fps de \(label) precisa ficar entre 1 e 60."))
        }
        if pack.name.isEmpty { pack.name = folder.lastPathComponent }
        return pack
    }
}

extension ClickPack {
    // Tudo é opcional: um click.json escrito à mão pode ter só o `file`, ou até nada.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        file = try c.decodeIfPresent(String.self, forKey: .file) ?? ""
        anchor = try c.decodeIfPresent([Double].self, forKey: .anchor)
        size = try c.decodeIfPresent(Double.self, forKey: .size)
        tint = try c.decodeIfPresent(Bool.self, forKey: .tint)
        fps = try c.decodeIfPresent(Double.self, forKey: .fps)
    }

    /// Os pacotes da pessoa, para todos os projetos: a pasta `clicks` ao lado de `cursors`.
    static func folder(in library: URL = Library.folder) -> URL { library.appending(path: "clicks", directoryHint: .isDirectory) }

    /// As pastas dos pacotes da pessoa, a mais nova primeiro: quem traz um pacote quer usar ele.
    static func installed(in library: URL = Library.folder) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder(in: library), includingPropertiesForKeys: [.creationDateKey, .isDirectoryKey],
                                                                 options: .skipsHiddenFiles)) ?? []
        func date(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast }
        return urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
            .sorted { (date($0), $0.lastPathComponent) < (date($1), $1.lastPathComponent) }.reversed()
    }

    /// Guarda um pacote na biblioteca e devolve a pasta dele. `source` é a pasta do pacote ou o arquivo da animação solto
    /// (o nome do arquivo dá o nome ao pacote). Um de mesmo nome é trocado. `check` roda na cópia antes de trocar: o que
    /// não presta (inclusive a animação que não se mexe) falha sem mexer na biblioteca.
    @discardableResult
    static func install(_ source: URL, in library: URL = Library.folder,
                        check: (ClickPack, URL) throws -> Void = { _, _ in }) throws -> URL {
        let files = FileManager.default
        guard files.fileExists(atPath: source.path) else { throw FocaError.message(String(localized: "Não encontrei \(source.path).")) }
        let isFolder = (try? source.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
        let name = isFolder ? source.lastPathComponent : source.deletingPathExtension().lastPathComponent
        // Monta numa pasta escondida com o nome final (as mensagens de erro dizem o nome certo) e só então troca o que havia.
        let root = folder(in: library), holder = root.appending(component: ".novo-\(UUID().uuidString)", directoryHint: .isDirectory)
        let staging = holder.appending(component: name, directoryHint: .isDirectory)
        try files.createDirectory(at: holder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: holder) }
        if isFolder {
            try files.copyItem(at: source, to: staging)
        } else {
            try files.createDirectory(at: staging, withIntermediateDirectories: true)
            try files.copyItem(at: source, to: staging.appending(component: source.lastPathComponent))
        }
        try check(load(from: staging), staging)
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
