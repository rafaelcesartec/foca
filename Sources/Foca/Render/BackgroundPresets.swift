import CoreImage
import Synchronization

// CONTRATO usado pelo editor (amostras de fundo). Os fundos são gerados por código, sem arquivos de
// imagem no app.

struct BackgroundPreset: Identifiable, Sendable {
    var id: String             // estável, em português: o nome mostrado muda com o idioma
    var name: LocalizedStringResource  // nome mostrado no editor
    var background: Background
}

enum BackgroundPresets {
    // Os do Screen Studio, 135°; alguns com mais de duas cores.
    private static let gradients: [(id: String, name: LocalizedStringResource, stops: [String])] = [
        ("default", "Padrão", ["#4776e6", "#8e54e9"]),
        ("nuvem", "Nuvem", ["#f5f7fa", "#c3cfe2"]),
        ("ceu", "Céu", ["#a1c4fd", "#c2e9fb"]),
        ("pessego", "Pêssego", ["#ffecd2", "#fcb69f"]),
        ("lavanda", "Lavanda", ["#e0c3fc", "#8ec5fc"]),
        ("algodao", "Algodão-doce", ["#a8edea", "#fed6e3"]),
        ("lima", "Lima", ["#d4fc79", "#96e6a1"]),
        ("verao", "Verão", ["#fa709a", "#fee140"]),
        ("mel", "Mel", ["#f6d365", "#fda085"]),
        ("fogo", "Fogo", ["#ee0979", "#ff6a00"]),
        ("laranja", "Laranja", ["#f83600", "#f9d423"]),
        ("por-do-sol", "Pôr do sol", ["#3a1c71", "#d76d77", "#ffaf7b"]),
        ("piscina", "Piscina", ["#4facfe", "#00f2fe"]),
        ("lagoa", "Lagoa", ["#1fa2ff", "#12d8fa", "#a6ffcb"]),
        ("recife", "Recife", ["#43cea2", "#185a9d"]),
        ("menta", "Menta", ["#11998e", "#38ef7d"]),
        ("musgo", "Musgo", ["#134e5e", "#71b280"]),
        ("oceano", "Oceano", ["#1a2980", "#26d0ce"]),
        ("vinho", "Vinho", ["#c33764", "#1d2671"]),
        ("abismo", "Abismo", ["#30cfd0", "#330867"]),
        ("neon", "Neon", ["#fc466b", "#3f5efb"]),
        ("holografico", "Holográfico", ["#12c2e9", "#c471ed", "#f64f59"]),
        ("eletrico", "Elétrico", ["#00dbde", "#fc00ff"]),
        ("noite", "Noite", ["#0f2027", "#203a43", "#2c5364"]),
        ("meia-noite", "Meia-noite", ["#000428", "#004e92"]),
        ("rubi", "Rubi", ["#c31432", "#240b36"]),
        ("galaxia", "Galáxia", ["#03001e", "#7303c0", "#ec38bc", "#fdeff9"]),
        ("ardosia", "Ardósia", ["#bdc3c7", "#2c3e50"]),
        ("carvao", "Carvão", ["#434343", "#000000"]),
    ]

    private static let colors: [(name: LocalizedStringResource, hex: String)] = [
        ("Branco", "#FFFFFF"), ("Gelo", "#E2E8F0"), ("Cinza", "#94A3B8"), ("Grafite", "#334155"),
        ("Preto", "#000000"), ("Azul-claro", "#BFDBFE"), ("Lilás", "#C4B5FD"), ("Rosa", "#FBCFE8"),
        ("Damasco", "#FED7AA"), ("Verde-água", "#A7F3D0"),
    ]

    /// Papéis de parede: uma cor de base e manchas de luz bem difusas (x, y em 0...1 com origem em
    /// cima; raio em fração do lado maior).
    private struct Blob { var x, y, radius: Double; var hex: String }
    private static let wallpapers: [(id: String, name: LocalizedStringResource, base: String, blobs: [Blob])] = [
        ("aurora", "Aurora", "#0b1026", [
            Blob(x: 0.15, y: 0.25, radius: 0.45, hex: "#22d3ee"), Blob(x: 0.55, y: 0.1, radius: 0.4, hex: "#6366f1"),
            Blob(x: 0.9, y: 0.35, radius: 0.45, hex: "#a855f7"), Blob(x: 0.35, y: 0.9, radius: 0.45, hex: "#10b981"),
        ]),
        ("entardecer", "Entardecer", "#3b0a45", [
            Blob(x: 0.1, y: 0.1, radius: 0.5, hex: "#f97316"), Blob(x: 0.85, y: 0.2, radius: 0.45, hex: "#ec4899"),
            Blob(x: 0.5, y: 0.95, radius: 0.5, hex: "#8b5cf6"), Blob(x: 0.95, y: 0.95, radius: 0.35, hex: "#facc15"),
        ]),
        ("mar", "Mar", "#06243f", [
            Blob(x: 0.2, y: 0.8, radius: 0.5, hex: "#0ea5e9"), Blob(x: 0.8, y: 0.15, radius: 0.45, hex: "#2dd4bf"),
            Blob(x: 0.55, y: 0.5, radius: 0.35, hex: "#3b82f6"), Blob(x: 0.0, y: 0.0, radius: 0.35, hex: "#1e3a8a"),
        ]),
        ("pastel", "Pastel", "#f5f3ff", [
            Blob(x: 0.1, y: 0.2, radius: 0.45, hex: "#fbcfe8"), Blob(x: 0.9, y: 0.15, radius: 0.45, hex: "#bfdbfe"),
            Blob(x: 0.75, y: 0.9, radius: 0.5, hex: "#ddd6fe"), Blob(x: 0.2, y: 0.95, radius: 0.4, hex: "#fde68a"),
        ]),
        ("floresta", "Floresta", "#052e16", [
            Blob(x: 0.2, y: 0.3, radius: 0.5, hex: "#16a34a"), Blob(x: 0.85, y: 0.75, radius: 0.5, hex: "#0d9488"),
            Blob(x: 0.75, y: 0.1, radius: 0.35, hex: "#a3e635"), Blob(x: 0.1, y: 0.95, radius: 0.35, hex: "#065f46"),
        ]),
        ("fumaca", "Fumaça", "#0a0a0f", [
            Blob(x: 0.25, y: 0.2, radius: 0.55, hex: "#334155"), Blob(x: 0.85, y: 0.85, radius: 0.5, hex: "#1e293b"),
            Blob(x: 0.8, y: 0.2, radius: 0.3, hex: "#475569"),
        ]),
    ]

    static let all: [BackgroundPreset] =
        gradients.prefix(1).map { BackgroundPreset(id: $0.id, name: $0.name, background: .gradient($0.id)) }
        + wallpapers.map { BackgroundPreset(id: $0.id, name: $0.name, background: .wallpaper($0.id)) }
        + gradients.dropFirst().map { BackgroundPreset(id: $0.id, name: $0.name, background: .gradient($0.id)) }
        + colors.map { BackgroundPreset(id: $0.hex, name: $0.name, background: .color($0.hex)) }

    /// O fundo desenhado no tamanho pedido. Usado pela renderização e pelas amostras do editor.
    /// A imagem é preguiçosa: o custo fica para quem a desenha, proporcional ao tamanho.
    static func image(_ background: Background, size: CGSize) -> CIImage {
        let rect = CGRect(origin: .zero, size: size)
        let fallback = gradients[0]
        switch background {
        case .color(let hex):
            return CIImage(color: CIColor(hex: hex) ?? .black).cropped(to: rect)
        case .gradient(let id):
            return gradient((gradients.first { $0.id == id } ?? fallback).stops, size: size)
        case .custom(let hexes, let angle):
            return gradient(hexes.count >= 2 ? hexes : fallback.stops, size: size, angle: angle)
        case .video:
            return placeholder(size)
        case .wallpaper(let id):
            guard let paper = wallpapers.first(where: { $0.id == id }) else {
                return gradient(fallback.stops, size: size)
            }
            let side = max(size.width, size.height)
            return paper.blobs.reduce(CIImage(color: CIColor(hex: paper.base) ?? .black)) { image, blob in
                let color = CIColor(hex: blob.hex) ?? .white
                return CIFilter(name: "CIGaussianGradient", parameters: [
                    "inputCenter": CIVector(x: blob.x * size.width, y: (1 - blob.y) * size.height),
                    "inputRadius": blob.radius * side,
                    "inputColor0": color,
                    "inputColor1": CIColor(red: color.red, green: color.green, blue: color.blue, alpha: 0),
                ])!.outputImage!.composited(over: image)
            }
            .cropped(to: rect)
        case .image(let url):
            guard let picture = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]),
                  picture.extent.width > 0, picture.extent.height > 0
            else { return gradient(fallback.stops, size: size) }
            return cover(picture, size: size)
        }
    }

    /// Preenche: a imagem cobre o quadro inteiro e o excesso é cortado pelo meio.
    private static func cover(_ picture: CIImage, size: CGSize) -> CIImage {
        let scale = max(size.width / picture.extent.width, size.height / picture.extent.height)
        let scaled = picture.transformed(by: CGAffineTransform(translationX: -picture.extent.minX, y: -picture.extent.minY)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale)))
        return scaled.transformed(by: CGAffineTransform(translationX: (size.width - scaled.extent.width) / 2,
                                                        y: (size.height - scaled.extent.height) / 2))
            .cropped(to: CGRect(origin: .zero, size: size))
    }

    /// O que aparece no lugar do vídeo de fundo enquanto o quadro não chega ou se o arquivo não abre; o quadro de cada
    /// instante é `videoFrame`.
    static func placeholder(_ size: CGSize) -> CIImage {
        CIImage(color: CIColor(red: 0.1, green: 0.1, blue: 0.12)).cropped(to: CGRect(origin: .zero, size: size))
    }

    /// Um quadro do vídeo de fundo preenchendo `size`, desfocado como os outros fundos.
    static func videoFrame(_ frame: CIImage, blur: Double, size: CGSize) -> CIImage {
        guard frame.extent.width > 0, frame.extent.height > 0 else { return placeholder(size) }
        return blurred(cover(frame, size: size), blur: blur, size: size)
    }

    /// Gradiente como no CSS (`angle` em graus, 0 para cima, 90 para a direita; 135 do canto superior esquerdo ao inferior
    /// direito), com a linha longa o bastante para os cantos receberem as cores puras e as cores igualmente espaçadas.
    /// Interpolado em OKLCH, que não passa pelo cinza no meio de duas cores saturadas.
    private static func gradient(_ hexes: [String], size: CGSize, angle: Double = 135) -> CIImage {
        let colors = hexes.map { CIColor(hex: $0) ?? .black }
        var stops: [CGColor] = [], locations: [CGFloat] = []
        let steps = 24
        for i in 0..<max(colors.count - 1, 1) {
            let a = OKLCH(colors[i]), b = OKLCH(colors[min(i + 1, colors.count - 1)])
            for j in 0...steps where i == 0 || j > 0 {
                let f = Double(j) / Double(steps)
                stops.append(a.mixed(with: b, f).cgColor)
                locations.append((Double(i) + f) / Double(max(colors.count - 1, 1)))
            }
        }
        let width = max(1, Int(size.width)), height = max(1, Int(size.height))
        // 16 bits por canal: o dither do fundo precisa de mais precisão que 8 bits para tirar as faixas.
        guard let gradient = CGGradient(colorsSpace: RenderContext.colorSpace, colors: stops as CFArray, locations: locations),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 16, bytesPerRow: 0,
                                      space: RenderContext.colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)
        else { return CIImage(color: colors[0]).cropped(to: CGRect(origin: .zero, size: size)) }
        let radians = angle * .pi / 180
        let direction = CGPoint(x: sin(radians), y: cos(radians))  // origem embaixo: 0° aponta para cima
        let half = (abs(size.width * direction.x) + abs(size.height * direction.y)) / 2  // metade da linha do CSS
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        context.drawLinearGradient(gradient, start: CGPoint(x: center.x - direction.x * half, y: center.y - direction.y * half),
                                   end: CGPoint(x: center.x + direction.x * half, y: center.y + direction.y * half),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        guard let image = context.makeImage() else { return CIImage(color: colors[0]) }
        return CIImage(cgImage: image, options: [.colorSpace: RenderContext.colorSpace])
    }

    /// O raio do desfoque em pixels: `blur` (0...8) é o raio num quadro de 640 de largura, escalado para a largura real,
    /// o mesmo visual em qualquer resolução.
    static func blurRadius(_ blur: Double, width: Double) -> Double { max(blur, 0) * width / 640 }

    /// `image` desfocado por `blur` (`FrameStyle.blur`). As bordas são esticadas antes, para o desfoque não escurecer os cantos.
    static func blurred(_ image: CIImage, blur: Double, size: CGSize) -> CIImage {
        let radius = blurRadius(blur, width: size.width)
        guard radius >= 0.5 else { return image }
        return image.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: CGRect(origin: .zero, size: size))
    }

    private static let cache = Mutex<[CacheKey: CIImage]>([:])
    private struct CacheKey: Hashable { var background: Background; var blur: Double; var width: Int; var height: Int }

    /// Esquece os fundos prontos (o Foca voltou para a barra de menus, sem janelas).
    static func dropCache() { cache.withLock { $0.removeAll() } }

    /// `image` já desenhado na GPU, guardado por fundo, desfoque e tamanho: os papéis de parede custam caro
    /// para refazer a cada mudança de estilo.
    static func cachedImage(_ background: Background, blur: Double, size: CGSize) -> CIImage {
        let key = CacheKey(background: background, blur: blur, width: Int(size.width), height: Int(size.height))
        if let image = cache.withLock({ $0[key] }) { return image }
        let image = RenderContext.bake(blurred(Self.image(background, size: size), blur: blur, size: size), size: size, dither: true)
        cache.withLock { cache in
            // shortcut: esquece tudo ao passar de 8 fundos; um LRU se o editor trocar muito de tamanho.
            if cache.count >= 8 { cache.removeAll() }
            cache[key] = image
        }
        return image
    }
}

extension CIColor {
    /// "#RRGGBB" ou "#RRGGBBAA" para cor (sem o alfa, opaca); nil se o texto não for nesse formato.
    convenience init?(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6 || digits.count == 8, let value = UInt32(digits, radix: 16) else { return nil }
        let alpha = digits.count == 8 ? Double(value & 0xFF) / 255 : 1
        let rgb = digits.count == 8 ? value >> 8 : value
        self.init(red: Double((rgb >> 16) & 0xFF) / 255,
                  green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255,
                  alpha: alpha)
    }
}

/// Cor em OKLCH (Björn Ottosson), só para interpolar gradientes.
private struct OKLCH {
    var l, c, h: Double

    init(_ color: CIColor) {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let r = linear(color.red), g = linear(color.green), b = linear(color.blue)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let lab = (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                   1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                   0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
        self.l = lab.0
        c = (lab.1 * lab.1 + lab.2 * lab.2).squareRoot()
        h = atan2(lab.2, lab.1)
    }

    private init(l: Double, c: Double, h: Double) { self.l = l; self.c = c; self.h = h }

    func mixed(with other: OKLCH, _ f: Double) -> OKLCH {
        // Matiz pelo caminho mais curto; sem croma (cinzas) o matiz da outra cor manda.
        var a = h, b = other.h
        if c < 0.02 { a = b } else if other.c < 0.02 { b = a }
        var d = b - a
        if d > .pi { d -= 2 * .pi } else if d < -.pi { d += 2 * .pi }
        return OKLCH(l: l + (other.l - l) * f, c: c + (other.c - c) * f, h: a + d * f)
    }

    var cgColor: CGColor {
        let a = c * cos(h), b = c * sin(h)
        let l = pow(self.l + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(self.l - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(self.l - 0.0894841775 * a - 1.2914855480 * b, 3)
        func encode(_ v: Double) -> Double {
            let v = min(max(v, 0), 1)
            return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
        }
        return CGColor(colorSpace: RenderContext.colorSpace, components: [
            encode(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
            encode(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
            encode(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s), 1,
        ])!
    }
}
