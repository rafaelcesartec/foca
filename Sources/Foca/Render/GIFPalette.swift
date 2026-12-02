import CoreGraphics
import Foundation

/// A paleta única de um GIF: uma paleta por quadro (o que o ImageIO faz sozinho) dá tons diferentes para a mesma cor, e
/// numa tela escura e lisa essa diferença desenhava a cena anterior por cima da nova. Com uma paleta só, a mesma cor é
/// sempre o mesmo tom, e comparar quadros vira comparar índices.
struct GIFPalette: Sendable {
    /// Cores RGB, três bytes cada; no máximo `capacity`, para sobrar o índice transparente do GIF.
    let colors: [UInt8]
    /// O índice da cor mais próxima de cada cor de 6 bits por canal (64³), calculado na primeira vez que ela aparece:
    /// uma tela usa poucas delas, e calcular as 262 mil de saída custava segundos. `unknown` = ainda não calculado.
    private var nearest = [UInt8](repeating: unknown, count: 64 * 64 * 64)
    private static let unknown: UInt8 = 255  // nunca é índice: a paleta tem no máximo 255 cores (0 a 254)

    static let capacity = 255

    /// Divide as cores dos quadros pelo corte na mediana (o do ffmpeg e do gifsicle): a caixa de cores mais espalhada se
    /// parte ao meio até haver `capacity` caixas, e cada uma vira a média das suas cores.
    init(_ images: [CGImage]) {
        var samples: [SIMD3<UInt8>] = []
        for image in images { samples += Self.samples(image) }
        if samples.isEmpty { samples = [SIMD3(0, 0, 0)] }
        // Cada caixa guarda o canal mais espalhado e quanto: medir de novo todas a cada divisão era lento demais.
        var boxes = [Self.box(samples[...])]
        while boxes.count < Self.capacity, let i = boxes.indices.max(by: { boxes[$0].spread < boxes[$1].spread }), boxes[i].spread > 0 {
            let channel = boxes[i].channel
            let sorted = boxes[i].colors.sorted { $0[channel] < $1[channel] }
            boxes[i] = Self.box(sorted[..<(sorted.count / 2)])
            boxes.append(Self.box(sorted[(sorted.count / 2)...]))
        }
        self.init(colors: boxes.map(\.colors).flatMap { box -> [UInt8] in
            let sum = box.reduce(SIMD3<Int>.zero) { $0 &+ SIMD3(Int($1.x), Int($1.y), Int($1.z)) }
            return [UInt8(sum.x / box.count), UInt8(sum.y / box.count), UInt8(sum.z / box.count)]
        })
    }

    /// Sem quadros para olhar: 6 tons de vermelho, 7 de verde e 6 de azul, de 0 a 255 (252 cores).
    static let uniform = GIFPalette(colors: (0..<252).flatMap { (i: Int) -> [UInt8] in
        let r: Int = i / 42 * 51, g: Int = i / 6 % 7 * 255 / 6, b: Int = i % 6 * 51
        return [UInt8(r), UInt8(g), UInt8(b)]
    })

    init(colors: [UInt8]) {
        self.colors = Array(colors.prefix(Self.capacity * 3))
    }

    /// O índice da paleta para cada pixel RGBA de uma imagem com `width` pixels por linha. Onde a cor fica longe da paleta (um
    /// degradê: fundo desfocado, aura, pele), o pontilhado ordenado mistura as duas cores vizinhas em vez de virar faixas;
    /// o padrão é fixo para cada posição, então o que está parado continua igual de um quadro para o outro, e a cor que a
    /// paleta já tem (a interface lisa) fica lisa.
    mutating func indices(_ rgba: [UInt8], width: Int) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: rgba.count / 4)
        rgba.withUnsafeBufferPointer { p in
            for i in out.indices {
                let r = Int(p[i * 4]), g = Int(p[i * 4 + 1]), b = Int(p[i * 4 + 2])
                let plain = index(r, g, b), c = Int(plain) * 3
                let error = max(abs(r - Int(colors[c])), abs(g - Int(colors[c + 1])), abs(b - Int(colors[c + 2])))
                guard error > Self.solid else { out[i] = plain; continue }
                // A força acompanha o quanto a cor foge: o bastante para alcançar a cor vizinha, sem chuviscar à toa.
                let x = i % width, y = i / width
                let shift = (Int(Self.bayer[(y & 7) << 3 | x & 7]) * 2 - 63) * min(error * 2, 48) / 128
                out[i] = index(min(max(r + shift, 0), 255), min(max(g + shift, 0), 255), min(max(b + shift, 0), 255))
            }
        }
        return out
    }

    /// Até essa diferença por canal a cor da paleta serve como está: é o tom da interface, não um degradê.
    static let solid = 4

    /// A matriz de Bayer 8×8 (0 a 63): o limiar de cada posição do pontilhado.
    private static let bayer: [UInt8] = [
        0, 32, 8, 40, 2, 34, 10, 42, 48, 16, 56, 24, 50, 18, 58, 26, 12, 44, 4, 36, 14, 46, 6, 38, 60, 28, 52, 20, 62, 30, 54, 22,
        3, 35, 11, 43, 1, 33, 9, 41, 51, 19, 59, 27, 49, 17, 57, 25, 15, 47, 7, 39, 13, 45, 5, 37, 63, 31, 55, 23, 61, 29, 53, 21,
    ]

    private mutating func index(_ r: Int, _ g: Int, _ b: Int) -> UInt8 {
        let key = (r >> 2) << 12 | (g >> 2) << 6 | b >> 2
        if nearest[key] == Self.unknown { nearest[key] = closest(to: key) }
        return nearest[key]
    }

    /// A cor da paleta mais perto do centro da célula `key` (6 bits por canal).
    private func closest(to key: Int) -> UInt8 {
        let r = (key >> 12) << 2 | 2, g = (key >> 6 & 63) << 2 | 2, b = (key & 63) << 2 | 2
        var best = 0, distance = Int.max
        for i in 0..<colors.count / 3 {
            let dr = Int(colors[i * 3]) - r, dg = Int(colors[i * 3 + 1]) - g, db = Int(colors[i * 3 + 2]) - b
            let d = 2 * dr * dr + 4 * dg * dg + 3 * db * db  // o olho vê mais o verde: pesos do "redmean" simplificado
            if d < distance { (best, distance) = (i, d) }
        }
        return UInt8(best)
    }

    /// Até ~16 mil pixels por imagem, espalhados por ela: o bastante para a paleta, sem varrer milhões.
    private static func samples(_ image: CGImage) -> [SIMD3<UInt8>] {
        let width = min(image.width, 160), height = max(1, image.height * width / max(image.width, 1))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.interpolationQuality = .none  // cores que existem na imagem, não misturas da redução
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return [] }
        return stride(from: 0, to: pixels.count, by: 4).map { SIMD3(pixels[$0], pixels[$0 + 1], pixels[$0 + 2]) }
    }

    /// As cores de uma caixa, o canal em que elas mais variam e quanto.
    private static func box(_ colors: ArraySlice<SIMD3<UInt8>>) -> (colors: ArraySlice<SIMD3<UInt8>>, channel: Int, spread: Int) {
        var low = SIMD3<UInt8>(repeating: 255), high = SIMD3<UInt8>(repeating: 0)
        for color in colors { low = pointwiseMin(low, color); high = pointwiseMax(high, color) }
        let range = SIMD3<Int>(Int(high.x) - Int(low.x), Int(high.y) - Int(low.y), Int(high.z) - Int(low.z))
        let channel = range.x >= range.y && range.x >= range.z ? 0 : range.y >= range.z ? 1 : 2
        return (colors, channel, colors.count > 1 ? range[channel] : 0)
    }
}
