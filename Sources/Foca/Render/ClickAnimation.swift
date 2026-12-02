import CoreImage
import Foundation
import ImageIO

/// A animação de um pacote de efeito de clique (`ClickPack`), lida uma vez: cada quadro e o instante em que ele entra.
/// O Foca lê o arquivo (ImageIO: JXL, WebP e PNG animados); só grava ao juntar quadros PNG soltos (`validate`).
struct ClickAnimation: @unchecked Sendable {  // struct de valor; CGImage é imutável
    var frames: [CGImage]
    var starts: [Double]  // segundos desde o clique em que cada quadro entra
    var duration: Double
    var anchor: CGPoint   // fração da imagem, origem em cima
    var size: Double      // altura em fração do lado menor do vídeo
    var tinted = false    // pintada com a cor do painel (`ClickPack.tint`)

    /// shortcut: no máximo 120 quadros de 512 px (4 s a 30 por segundo, ~125 MB no pior caso), o que passa disso é
    /// descartado; guardar em disco se alguém precisar de um efeito mais longo.
    static let maxFrames = 120

    /// Abre o arquivo do pacote; um quadro só é recusado: o macOS pode ler só o primeiro de um JXL, e um efeito parado não anima.
    private static func open(_ pack: ClickPack, in folder: URL) throws -> CGImageSource {
        let url = folder.appending(component: pack.file)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0 else {
            throw FocaError.message(String(localized: "Não foi possível abrir “\(pack.file)”: o arquivo está corrompido ou o macOS não lê esse formato."))
        }
        guard CGImageSourceGetCount(source) > 1 else {
            throw FocaError.message(url.pathExtension.lowercased() == "jxl"
                ? String(localized: "Este JXL abriu parado: o macOS não tocou a animação dele. Exporte o efeito em WebP ou PNG animado.")
                : String(localized: "Este arquivo abriu parado: tem um quadro só, sem animação. Exporte o efeito em WebP ou PNG animado, com todos os quadros."))
        }
        return source
    }

    /// Para quem importa, antes de guardar: junta quadros PNG parados num APNG (ver `joinFrames`) e falha com o texto para a
    /// pessoa se a animação do pacote não se mexe.
    static func validate(_ pack: ClickPack, in folder: URL) throws { _ = try open(joinFrames(pack, in: folder), in: folder) }

    /// Uma pasta com 2 ou mais PNGs parados e nenhum JXL/WebP vira `<pasta>.png`, um APNG com os quadros na ordem natural do
    /// nome e `1/fps` por quadro; os quadros somem e o click.json passa a apontar para ele. Qualquer outra pasta volta igual.
    private static func joinFrames(_ pack: ClickPack, in folder: URL) throws -> ClickPack {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { !$0.hasPrefix(".") }
        func ext(_ name: String) -> String { (name as NSString).pathExtension.lowercased() }
        let frames = names.filter { ext($0) == "png" }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let stills = frames.compactMap { CGImageSourceCreateWithURL(folder.appending(component: $0) as CFURL, nil) }
        guard frames.count > 1, !names.contains(where: { ["jxl", "webp"].contains(ext($0)) }),
              stills.count == frames.count, stills.allSatisfy({ CGImageSourceGetCount($0) == 1 }) else { return pack }
        guard frames.count <= maxFrames else {
            throw FocaError.message(String(localized: "São \(frames.count) quadros em “\(folder.lastPathComponent)”; o máximo é \(maxFrames)."))
        }
        let images = try zip(frames, stills).map { name, source in
            guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw FocaError.message(String(localized: "Não foi possível abrir o quadro “\(name)”: o arquivo está corrompido."))
            }
            return image
        }
        if let i = images.firstIndex(where: { ($0.width, $0.height) != (images[0].width, images[0].height) }) {
            throw FocaError.message(String(localized: "O quadro “\(frames[i])” tem \(images[i].width)×\(images[i].height) px, mas “\(frames[0])” tem \(images[0].width)×\(images[0].height): todos os quadros precisam ter o mesmo tamanho."))
        }
        // Escreve num arquivo escondido: o APNG pode ter o nome de um dos quadros.
        let temporary = folder.appending(component: ".juntando.png"), delay = 1 / (pack.fps ?? 30)
        guard let destination = CGImageDestinationCreateWithURL(temporary as CFURL, "public.png" as CFString, images.count, nil) else {
            throw FocaError.message(String(localized: "Não foi possível criar o PNG animado de “\(folder.lastPathComponent)”."))
        }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGLoopCount: 0]] as CFDictionary)
        // O ImageIO prende o tempo mínimo em 0,05 s; o "unclamped" guarda o valor de verdade.
        let timing = [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: delay, kCGImagePropertyAPNGUnclampedDelayTime: delay]]
        for image in images { CGImageDestinationAddImage(destination, image, timing as CFDictionary) }
        guard CGImageDestinationFinalize(destination) else {
            throw FocaError.message(String(localized: "Não foi possível juntar os quadros de “\(folder.lastPathComponent)” num PNG animado."))
        }
        let output = folder.lastPathComponent + ".png", files = FileManager.default
        for name in frames { try files.removeItem(at: folder.appending(component: name)) }
        try files.moveItem(at: temporary, to: folder.appending(component: output))
        var joined = pack
        joined.file = output
        if joined.name == folder.lastPathComponent { joined.name = "" }  // o nome da pasta é o padrão: não fica preso no JSON
        try JSONEncoder.foca.encode(joined).write(to: folder.appending(component: ClickPack.fileName))
        return joined
    }

    /// `pixels`: o lado maior de cada quadro, no máximo.
    static func load(_ pack: ClickPack, in folder: URL, pixels: Int = 512) throws -> ClickAnimation {
        let source = try open(pack, in: folder)
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: pixels] as CFDictionary
        var frames: [CGImage] = [], starts: [Double] = [], time = 0.0
        for i in 0..<min(CGImageSourceGetCount(source), maxFrames) {
            // Quadro que não abre deixa o anterior na tela pelo tempo dele.
            if let image = CGImageSourceCreateThumbnailAtIndex(source, i, options) { frames.append(image); starts.append(time) }
            time += delay(source, i)
        }
        guard !frames.isEmpty else { throw FocaError.message(String(localized: "Não foi possível abrir nenhum quadro de “\(pack.file)”.")) }
        let anchor = pack.anchorPoint
        return ClickAnimation(frames: frames, starts: starts, duration: time, anchor: CGPoint(x: anchor[0], y: anchor[1]), size: pack.height,
                              tinted: pack.tinted)
    }

    /// O pacote chamado `name` na primeira de `folders` que o tem, lido; nil sem nome, sem pasta ou com pacote que não abre.
    static func load(named name: String?, in folders: [URL]) -> ClickAnimation? {
        guard let name,
              let folder = folders.map({ $0.appending(component: name, directoryHint: .isDirectory) })
                  .first(where: { FileManager.default.fileExists(atPath: $0.path) }),
              let pack = try? ClickPack.load(from: folder) else { return nil }
        return try? load(pack, in: folder)
    }

    /// O tempo do quadro: o "unclamped" primeiro, depois o do formato, sem tempo 1/30 s. Cada formato (GIF, PNG, WebP e o que o
    /// macOS puser no JXL) guarda no próprio dicionário, com as mesmas chaves, então se procura em todos.
    private static func delay(_ source: CGImageSource, _ index: Int) -> Double {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any] ?? [:]
        for key in ["UnclampedDelayTime", "DelayTime"] {
            for case let dictionary as [String: Any] in properties.values {
                if let seconds = dictionary[key] as? Double, seconds > 0 { return seconds }
            }
        }
        return 1.0 / 30
    }

    /// O quadro `seconds` depois do clique; nil antes e depois da animação.
    func frame(at seconds: Double) -> CGImage? {
        guard seconds >= 0, seconds < duration, let i = starts.lastIndex(where: { $0 <= seconds }) else { return nil }
        return frames[i]
    }

    /// `frame` por cima de `image`, com o `anchor` em `center`. `unit`: pixels de saída por pixel de referência (lado menor
    /// do vídeo = 1080), já com o zoom, como no efeito desenhado. `color`: a do painel, que pinta uma animação `tinted`.
    func draw(_ frame: CGImage, over image: CIImage, at center: CGPoint, unit: Double, color: CIColor? = nil) -> CIImage {
        let width = Double(frame.width), height = Double(frame.height), scale = size * 1080 * unit / height
        var picture = CIImage(cgImage: frame)
        if tinted, let color {  // cada canal vezes a cor: branco vira a cor, cinza um tom mais escuro, a transparência fica
            picture = picture.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: color.red, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: color.green, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: color.blue, w: 0),
            ])
        }
        return picture
            .transformed(by: CGAffineTransform(translationX: -anchor.x * width, y: -(1 - anchor.y) * height)  // o anchor tem a origem em cima
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: center.x, y: center.y)))
            .composited(over: image)
    }
}
