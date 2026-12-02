import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Um momento do dia de um papel de parede do Mac que muda com a hora: as fotos de um dinâmico (Big Sur), o claro e o
/// escuro (Sonoma) ou os animados de uma mesma cena (Tahoe Morning, Tahoe Night).
enum DayTime: Int, CaseIterable, Comparable, Sendable {
    case dawn, morning, day, afternoon, sunset, night

    var title: LocalizedStringResource {
        switch self {
        case .dawn: "Amanhecer"
        case .morning: "Manhã"
        case .day: "Dia"
        case .afternoon: "Tarde"
        case .sunset: "Pôr do sol"
        case .night: "Noite"
        }
    }

    /// O momento no nome do arquivo de uma versão ("Big Sur (Noite)"): fixo em português, para a cópia no projeto não
    /// perder o nome (nem a versão marcada na galeria) quando o idioma do app muda.
    private var fileName: String {
        switch self {
        case .dawn: "Amanhecer"
        case .morning: "Manhã"
        case .day: "Dia"
        case .afternoon: "Tarde"
        case .sunset: "Pôr do sol"
        case .night: "Noite"
        }
    }

    /// O ícone do momento, para a linha "Hora do dia" da Cena.
    var symbol: String {
        switch self {
        case .dawn: "sunrise"
        case .morning: "sun.min"
        case .day: "sun.max"
        case .afternoon: "sun.haze"
        case .sunset: "sunset"
        case .night: "moon.stars"
        }
    }

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// Uma versão de um HEIC: o momento e a foto dele no arquivo.
    struct Frame: Equatable, Sendable {
        var time: DayTime
        var index: Int
    }

    /// As versões de um HEIC do Mac, na ordem do dia; vazio se ele tem uma foto só ou não diz a hora de cada uma.
    static func frames(of url: URL) -> [Frame] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 1,
              let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) else { return [] }
        for kind in ["solar", "h24", "apr"] {
            guard let tag = CGImageMetadataCopyTagWithPath(metadata, nil, "apple_desktop:\(kind)" as CFString),
                  let text = CGImageMetadataTagCopyValue(tag) as? String, let data = Data(base64Encoded: text),
                  let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
            else { continue }
            return frames(kind: kind, plist: plist)
        }
        return []
    }

    /// `solar`: a altura (`a`, em graus) e o lado (`z`, azimute: leste abaixo de 180) do sol em cada foto (`i`); `h24`: a
    /// fração do dia (`t`); `apr`: a foto clara (`l`) e a escura (`d`). Cada momento fica com a foto que melhor o representa.
    static func frames(kind: String, plist: [String: Any]) -> [Frame] {
        var best: [DayTime: (index: Int, score: Double)] = [:]
        func offer(_ time: DayTime, _ index: Int, score: Double = 0) {
            if let current = best[time], current.score <= score { return }
            best[time] = (index, score)
        }
        func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap(Double.init) }
        switch kind {
        case "solar":
            for entry in plist["si"] as? [[String: Any]] ?? [] {
                guard let i = number(entry["i"]).map(Int.init), let a = number(entry["a"]), let z = number(entry["z"]) else { continue }
                let east = z < 180
                switch a {
                case ..<(-15): offer(.night, i, score: a)                      // a mais escura
                case ..<5: offer(east ? .dawn : .sunset, i, score: abs(a))     // o sol no horizonte
                case ..<20: offer(east ? .morning : .afternoon, i)
                default: offer(.day, i, score: -a)                             // o sol mais alto
                }
            }
        case "h24":
            for entry in plist["ti"] as? [[String: Any]] ?? [] {
                guard let i = number(entry["i"]).map(Int.init), let t = number(entry["t"]) else { continue }
                let hour = t * 24
                offer(hour < 5 || hour >= 20 ? .night : hour < 7 ? .dawn : hour < 11 ? .morning : hour < 15 ? .day
                      : hour < 18 ? .afternoon : .sunset, i)
            }
        case "apr":
            if let i = number(plist["l"]).map(Int.init) { offer(.day, i) }
            if let i = number(plist["d"]).map(Int.init) { offer(.night, i) }
        default:
            break
        }
        // A mesma foto em dois momentos fica só no primeiro.
        var seen = Set<Int>()
        return best.sorted { $0.key < $1.key }.compactMap { seen.insert($0.value.index).inserted ? Frame(time: $0.key, index: $0.value.index) : nil }
    }

    @concurrent
    static func loadFrames(of url: URL) async -> [Frame] { frames(of: url) }

    /// As faixas da miniatura de um papel de parede com versões, como nos Ajustes do Mac: duas metades lado a lado com
    /// duas versões, faixas inclinadas (a de cima mais à direita) com mais. Cada faixa é um quadrilátero, origem embaixo.
    static func bands(count: Int, size: CGSize) -> [[CGPoint]] {
        guard count > 0 else { return [] }
        let slant = count > 2 ? size.width * 0.35 : 0, step = (size.width + slant) / CGFloat(count)
        return (0..<count).map { i in
            let left = CGFloat(i) * step - slant, right = left + step
            return [CGPoint(x: left, y: 0), CGPoint(x: right, y: 0),
                    CGPoint(x: right + slant, y: size.height), CGPoint(x: left + slant, y: size.height)]
        }
    }

    /// A miniatura com uma faixa por versão, na ordem do dia.
    @concurrent
    static func thumbnail(_ images: [CGImage]) async -> CGImage? {
        guard let first = images.first else { return nil }
        let size = CGSize(width: first.width, height: first.height)
        guard let context = CGContext(data: nil, width: first.width, height: first.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        for (image, band) in zip(images, bands(count: images.count, size: size)) {
            context.saveGState()
            context.addLines(between: band)
            context.closePath()
            context.clip()
            // Cada versão preenche o quadro inteiro (as fotos podem ter outra proporção) e a faixa mostra o pedaço dela.
            let scale = max(size.width / CGFloat(image.width), size.height / CGFloat(image.height))
            let drawn = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
            context.draw(image, in: CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2,
                                           width: drawn.width, height: drawn.height))
            context.restoreGState()
        }
        return context.makeImage()
    }

    /// O momento no nome de um animado do Mac ("Tahoe Night") e o nome da cena sem ele ("Tahoe").
    static func split(aerialName name: String) -> (scene: String, time: DayTime)? {
        let words = name.split(separator: " ")
        guard words.count > 1, let last = words.last, let time = aerialWords[last.lowercased()] else { return nil }
        return (words.dropLast().joined(separator: " "), time)
    }

    private static let aerialWords: [String: DayTime] = [
        "dawn": .dawn, "sunrise": .dawn, "morning": .morning, "day": .day, "afternoon": .afternoon, "evening": .afternoon,
        "sunset": .sunset, "dusk": .sunset, "night": .night,
    ]

    /// O nome do arquivo de uma versão tirada de um HEIC: "Big Sur (Noite)".
    static func variantName(_ base: String, _ time: DayTime) -> String { "\(base) (\(time.fileName))" }

    /// O papel de parede e o momento de um arquivo nomeado por `variantName`; nil para qualquer outro nome.
    static func split(variantName name: String) -> (base: String, time: DayTime)? {
        allCases.lazy.compactMap { time in
            let suffix = " (\(time.fileName))"
            return name.hasSuffix(suffix) && name.count > suffix.count ? (String(name.dropLast(suffix.count)), time) : nil
        }.first
    }

    /// Uma foto só do HEIC, para o fundo: o render lê a primeira foto do arquivo, e a cópia no projeto fica pequena.
    @concurrent
    static func extract(_ frame: Frame, from url: URL) async -> URL? {
        let folder = FileManager.default.temporaryDirectory.appending(path: "foca-wallpapers", directoryHint: .isDirectory)
        let file = folder.appending(path: variantName(url.deletingPathExtension().lastPathComponent, frame.time) + ".heic")
        if FileManager.default.fileExists(atPath: file.path) { return file }
        guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.heic.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImageFromSource(destination, source, frame.index, nil)
        return CGImageDestinationFinalize(destination) ? file : nil
    }
}
