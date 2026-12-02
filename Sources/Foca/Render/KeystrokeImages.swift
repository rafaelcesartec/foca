import AppKit
import CoreGraphics
import CoreImage
import CoreText
import Synchronization

/// A pílula de uma tecla ou atalho ("⌘K", "↩", "olá mundo"), desenhada para o vídeo.
enum KeystrokePill {
    /// Espaço em volta da pílula para a sombra: a imagem é maior que a pílula por isso, dos quatro lados.
    static func padding(fontSize: Double) -> Double { (fontSize * 0.9).rounded(.up) }

    /// O tamanho da pílula, sem a margem da sombra: uma tecla só fica quadrada, e o texto comprido alarga.
    static func size(textWidth: Double, textHeight: Double, fontSize: Double) -> CGSize {
        let height = (textHeight + fontSize * 0.84).rounded(.up)
        return CGSize(width: max((textWidth + fontSize * 1.4).rounded(.up), height), height: height)
    }

    /// A forma da pílula: o desenho e a máscara do vidro saem daqui, para o desfoque não passar da borda.
    // shortcut: canto arredondado comum, não o contínuo da Apple; trocar por uma curva própria se o canto destoar.
    static func shape(_ rect: CGRect) -> CGPath {
        let radius = rect.height * 0.28
        return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    /// A pílula e a máscara dela (mesmo tamanho, branca onde há pílula), para recortar o vidro desfocado.
    /// `fontSize` em pixels da imagem. As cores são `#RRGGBBAA` (`KeystrokeStyle`); texto que não é cor volta ao padrão.
    static func images(_ text: String, bezelColor: String, textColor: String, fontSize: Double) -> (pill: CGImage, mask: CGImage)? {
        let bezel = color(bezelColor, standard: KeystrokeStyle().bezelColor), ink = color(textColor, standard: KeystrokeStyle().textColor)
        var font = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
        if let rounded = font.fontDescriptor.withDesign(.rounded) { font = NSFont(descriptor: rounded, size: fontSize) ?? font }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: ink,
        ]))
        var ascent: CGFloat = 0, descent: CGFloat = 0
        let textWidth = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
        let pad = padding(fontSize: fontSize)
        let box = size(textWidth: textWidth, textHeight: ascent + descent, fontSize: fontSize)
        let (width, height) = (box.width, box.height)
        func canvas() -> CGContext? {
            CGContext(data: nil, width: Int(width + 2 * pad), height: Int(height + 2 * pad), bitsPerComponent: 8,
                      bytesPerRow: 0, space: RenderContext.colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        guard let context = canvas(), let maskContext = canvas(),
              let gloss = CGGradient(colorsSpace: RenderContext.colorSpace,
                                     colors: [CGColor(gray: 1, alpha: 0.10), CGColor(gray: 1, alpha: 0)] as CFArray, locations: [0, 1])
        else { return nil }
        let pill = shape(CGRect(x: pad, y: pad, width: width, height: height))
        maskContext.addPath(pill)
        maskContext.setFillColor(gray: 1, alpha: 1)
        maskContext.fillPath()
        context.setShadow(offset: CGSize(width: 0, height: -fontSize * 0.2), blur: fontSize * 0.6,
                          color: CGColor(gray: 0, alpha: 0.35))
        context.addPath(pill)
        context.setFillColor(bezel.cgColor)
        context.fillPath()
        context.setShadow(offset: .zero, blur: 0, color: nil)
        context.saveGState()  // o brilho do vidro: claro no alto, some no meio da altura
        context.addPath(pill)
        context.clip()
        context.drawLinearGradient(gloss, start: CGPoint(x: 0, y: pad + height), end: CGPoint(x: 0, y: pad + height / 2), options: [])
        context.restoreGState()
        context.addPath(pill)
        context.setStrokeColor(ink.withAlphaComponent(0.14).cgColor)  // fio de borda, para não sumir sobre um fundo da mesma cor
        context.setLineWidth(max(1, fontSize / 28))
        context.strokePath()
        context.textPosition = CGPoint(x: pad + (width - textWidth) / 2, y: pad + (height - ascent - descent) / 2 + descent)
        CTLineDraw(line, context)
        guard let image = context.makeImage(), let mask = maskContext.makeImage() else { return nil }
        return (image, mask)
    }

    private static func color(_ hex: String, standard: String) -> NSColor {
        let c = CIColor(hex: hex) ?? CIColor(hex: standard)!
        return NSColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: c.alpha)
    }
}

/// As pílulas já desenhadas, para o quadro não redesenhar a mesma a cada frame.
final class KeystrokeImages: Sendable {
    private let cache = Mutex<[String: (pill: CIImage, mask: CIImage)]>([:])

    func image(_ text: String, bezelColor: String, textColor: String, fontSize: Double) -> (pill: CIImage, mask: CIImage) {
        let key = "\(Int(fontSize * 10))|\(bezelColor)|\(textColor)|\(text)"
        if let cached = cache.withLock({ $0[key] }) { return cached }
        guard let (pill, mask) = KeystrokePill.images(text, bezelColor: bezelColor, textColor: textColor, fontSize: fontSize)
        else { return (CIImage.empty(), CIImage.empty()) }
        let size = CGSize(width: pill.width, height: pill.height)
        let image = (pill: RenderContext.bake(CIImage(cgImage: pill), size: size), mask: RenderContext.bake(CIImage(cgImage: mask), size: size))
        cache.withLock { cache in
            if cache.count > 32 { cache.removeAll() }  // o vídeo mostra poucas pílulas por vez; 32 bastam
            cache[key] = image
        }
        return image
    }
}
