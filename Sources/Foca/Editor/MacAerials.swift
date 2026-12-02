import CoreGraphics
import Foundation

/// Os papéis de parede animados do Mac que já foram baixados (Ajustes do Sistema): o fundo em vídeo usa o arquivo do macOS
/// onde ele está, sem copiar (cada um tem ~300 MB). Se a pessoa apagar o animado, o render cai no cinza escuro.
// shortcut: a pasta e o catálogo não são documentados pela Apple; se ela, o JSON ou um campo mudar, a lista fica vazia sem
// aviso. Rever a cada macOS novo.
enum MacAerials {
    struct Video: Equatable {
        var url: URL
        var name: String
        /// O claro (dia) ou o escuro (noite) de um animado com as duas versões no catálogo, com o mesmo nome (o "macOS").
        var appearance: DayTime? = nil
        /// A hora do dia no catálogo ou no nome ("Tahoe Night"); nil num animado que não tem versões do dia.
        var time: DayTime? { appearance ?? DayTime.split(aerialName: name)?.time }
        var scene: String { DayTime.split(aerialName: name)?.scene ?? name }
    }

    /// Um card por cena: as versões do dia de uma mesma cena (Tahoe Morning, Tahoe Night) ficam juntas, na ordem do dia;
    /// as cenas ficam na ordem em que aparecem.
    static func scenes(_ videos: [Video]) -> [[Video]] {
        var order: [String] = [], groups: [String: [Video]] = [:]
        for video in videos {
            let key = video.time == nil ? video.url.path : video.scene  // sem hora no nome, nunca se junta a outro
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(video)
        }
        return order.compactMap { groups[$0]?.sorted { ($0.time?.rawValue ?? 0) < ($1.time?.rawValue ?? 0) } }
    }

    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support/com.apple.wallpaper/aerials")
    }

    /// Os baixados, na ordem do catálogo do macOS.
    static func installed() -> [Video] {
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder.appending(path: "videos"), includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension.lowercased() == "mov" }
        return merge(files: files, catalog: try? Data(contentsOf: folder.appending(path: "manifest/entries.json")))
    }

    /// Junta os `.mov` (nomeados pelo `id` do catálogo) com os nomes e a ordem do `entries.json`. O que o catálogo não
    /// conhece fica no fim, com o nome do arquivo; sem catálogo legível, não há lista.
    static func merge(files: [URL], catalog: Data?) -> [Video] {
        struct Catalog: Decodable {
            struct Asset: Decodable {
                var id: String
                var accessibilityLabel: String?
                var preferredOrder: Int?
                var variant: Variant?

                struct Variant: Decodable {
                    var appearance: String?   // "light" ou "dark"
                    var orientation: String?  // "landscape" ou "portrait"
                }

                init(from decoder: Decoder) throws {
                    let c = try decoder.container(keyedBy: CodingKeys.self)
                    id = try c.decode(String.self, forKey: .id)
                    accessibilityLabel = try? c.decodeIfPresent(String.self, forKey: .accessibilityLabel)
                    preferredOrder = try? c.decodeIfPresent(Int.self, forKey: .preferredOrder)
                    variant = try? c.decodeIfPresent(Variant.self, forKey: .variant)  // um formato novo não apaga a lista
                }

                private enum CodingKeys: String, CodingKey { case id, accessibilityLabel, preferredOrder, variant }
            }
            var assets: [Asset]
        }
        guard let assets = catalog.flatMap({ try? JSONDecoder().decode(Catalog.self, from: $0) })?.assets else { return [] }
        let known = Dictionary(assets.enumerated().map { ($1.id, (asset: $1, position: $0)) }, uniquingKeysWith: { first, _ in first })
        func rank(_ id: String) -> (Int, Int, String) {
            let entry = known[id]
            return (entry?.asset.preferredOrder ?? .max, entry?.position ?? .max, id)
        }
        // shortcut: a versão em pé (para o celular) fica de fora; o fundo do 9:16 também usa a deitada. Usar a em pé no 9:16 se pedirem.
        return files.map { ($0, $0.deletingPathExtension().lastPathComponent) }
            .filter { known[$0.1]?.asset.variant?.orientation != "portrait" }
            .sorted { rank($0.1) < rank($1.1) }
            .map { file, id in
                let variant = known[id]?.asset.variant
                return Video(url: file, name: known[id]?.asset.accessibilityLabel ?? id,
                             appearance: variant?.appearance == "light" ? .day : variant?.appearance == "dark" ? .night : nil)
            }
    }

    /// Para o inspetor e a galeria saberem que o fundo aponta para o arquivo do macOS, e não para uma cópia.
    static func isAerial(_ url: URL) -> Bool { url.standardizedFileURL.path.hasPrefix(folder.path + "/") }

    /// A miniatura pronta do macOS (`thumbnails/<id>.png`); sem ela, o primeiro quadro do vídeo.
    @concurrent
    static func thumbnail(_ video: URL) async -> CGImage? {
        let png = folder.appending(path: "thumbnails/\(video.deletingPathExtension().lastPathComponent).png")
        if let image = await MacWallpapers.thumbnail(png) { return image }
        return await videoThumbnail(video)
    }
}
