import AppKit
import CoreImage
import CoreText
import Synchronization

/// A legenda desenhada no padrão de legenda: letra branca com uma borda preta grossa, sem faixa (cobre menos o vídeo),
/// centrada; ou, com `hasBox`, a frase numa caixa de `boxColor`, sem borda. Cada frase vira
/// imagem uma vez e é reaproveitada enquanto está no ar (e entre preview e exportação do mesmo tamanho). No karaokê,
/// `highlight` é a palavra falada, na cor do destaque, ou numa caixa dessa cor (`highlightBox`); o tamanho da imagem não
/// depende da palavra, então a faixa não pula de uma palavra para outra.
final class CaptionImages: Sendable {
    private let cache = Mutex<[String: CIImage]>([:])

    /// A frase com o visual de `style` (letra, caixa, fonte e cor do destaque; as frases dele não importam).
    func image(_ text: String, fontSize: Double, maxWidth: Double, highlight: NSRange? = nil, style: Captions,
               italic: Bool = false) -> CIImage {
        let look = style.look, color = style.highlight, box = look.hasBox ? look.boxColor : nil
        let mark = highlight.map { "\($0.location),\($0.length),\(color)" } ?? ""
        // O `look` inteiro na chave: campo novo dele já separa as imagens. O idioma só muda as maiúsculas (o "i" turco).
        let key = "\(Int(fontSize * 10))|\(Int(maxWidth))|\(mark)|\(italic)|\(look)|\(look.uppercase ? style.language : "")|\(text)"
        if let cached = cache.withLock({ $0[key] }) { return cached }
        let (shown, highlight) = look.uppercase ? Self.uppercased(text, highlight: highlight, locale: Locale(identifier: style.language))
            : (text, highlight)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let ink = Self.color(look.textColor) ?? .white
        let mixed = Self.color(color) ?? Self.color(Captions.defaultHighlight)!
        let attributed = NSMutableAttributedString(string: shown, attributes: [
            .font: Self.font(look, size: fontSize, italic: italic),
            .foregroundColor: ink,
            .paragraphStyle: paragraph,
        ])
        let marked = highlight.flatMap { NSMaxRange($0) <= attributed.length ? $0 : nil }
        if let marked, !look.highlightBox { attributed.addAttribute(.foregroundColor, value: mixed, range: marked) }
        let setter = CTFramesetterCreateWithAttributedString(attributed)
        // Folga para a borda; na caixa, o respiro da letra até a beira.
        let padX = fontSize * (box == nil ? 0.2 : 0.45), padY = fontSize * 0.2
        // Linhas equilibradas: com a largura toda, a quebra deixaria uma palavra sozinha na segunda linha.
        let room = maxWidth - 2 * padX
        let single = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil,
                                                                  CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude), nil).width
        let lineCount = (single / room).rounded(.up)
        let width = lineCount > 1 ? min(room, single / lineCount * 1.08) : room
        let text = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil,
                                                                CGSize(width: width, height: .greatestFiniteMagnitude), nil)
        let size = CGSize(width: (text.width + 2 * padX).rounded(.up), height: (text.height + 2 * padY).rounded(.up))
        let image = RenderContext.draw(size: size) { context in
            context.textMatrix = .identity
            let area = CGPath(rect: CGRect(x: padX, y: padY, width: text.width.rounded(.up), height: text.height.rounded(.up)), transform: nil)
            let frame = CTFramesetterCreateFrame(setter, CFRange(), area, nil)
            // A caixa da palavra falada vai antes da borda: a palavra mantém o contorno sobre a caixa.
            func wordBox() {
                guard look.highlightBox, let marked else { return }
                for rect in Self.rects(of: marked, in: frame, at: CGPoint(x: padX, y: padY)) {
                    let rect = rect.insetBy(dx: -fontSize * 0.12, dy: 0)
                    let radius = min(rect.width / 2, rect.height / 2, fontSize * 0.2)  // passar da metade derruba o CGPath
                    context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
                }
                context.setFillColor(mixed.cgColor)
                context.fillPath()
            }
            if let fill = box.flatMap(Self.color) {
                let card = CGPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5),
                                  cornerWidth: fontSize * 0.3, cornerHeight: fontSize * 0.3, transform: nil)
                context.addPath(card)
                context.setFillColor(fill.cgColor)
                context.fillPath()
                // Um fio da cor da letra: a caixa clara não some sobre um vídeo claro.
                context.addPath(card)
                context.setStrokeColor(ink.withAlphaComponent(0.18).cgColor)
                context.setLineWidth(max(1, fontSize * 0.03))
                context.strokePath()
                wordBox()
            } else {
                wordBox()
                // Duas passadas, para a borda não comer as letras: primeiro só o contorno (a metade de dentro some sob
                // as letras), depois as letras por cima. A `strokeColor`, ou preto (branco numa letra escura). Grossa (8% da letra para
                // fora) e com uma sombra da mesma cor: fina, sobre um vídeo da cor da letra sobrava só um fio de contorno.
                let edge = look.strokeColor.flatMap(Self.color) ?? (Self.isDark(ink) ? NSColor.white : NSColor.black)
                let outline = NSMutableAttributedString(attributedString: attributed)
                outline.addAttributes([.strokeColor: edge, .strokeWidth: 16], range: NSRange(location: 0, length: outline.length))
                context.saveGState()
                context.setLineJoin(.round)  // canto vivo vira espinho numa borda grossa
                context.setShadow(offset: .zero, blur: fontSize * 0.1, color: edge.withAlphaComponent(0.6).cgColor)
                CTFrameDraw(CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(outline), CFRange(), area, nil), context)
                context.restoreGState()
            }
            CTFrameDraw(frame, context)
        }
        cache.withLock { cache in
            // O vídeo usa até duas frases por vez, uma por fonte (no karaokê, uma imagem por palavra): poucas bastam, e cada uma tem até 3 MB em 4K.
            if cache.count > 32 { cache.removeAll() }
            cache[key] = image
        }
        return image
    }

    /// A miniatura de um estilo no painel Legenda: `text` no estilo de `style`, no meio de `size`, sem fundo, com o
    /// mesmo desenho da legenda no vídeo. No karaokê, a última palavra em destaque.
    static func sample(_ text: String, style: Captions, size: CGSize) -> CIImage {
        let words = text.split(separator: " ")
        let last = words.last.map { NSRange($0.startIndex..<$0.endIndex, in: text) }
        // Numa linha só, grande, e depois encolhida até encher o quadro: a frase ocupa o mesmo espaço em qualquer idioma.
        let label = CaptionImages().image(text, fontSize: size.height * 0.4, maxWidth: size.width * 10,
                                          highlight: style.karaoke ? last : nil, style: style)
        let k = min(size.width * 0.9 / label.extent.width, size.height * 0.6 / label.extent.height)
        let fitted = label.transformed(by: CGAffineTransform(scaleX: k, y: k))
        return fitted.transformed(by: CGAffineTransform(translationX: size.width / 2 - fitted.extent.midX, y: size.height / 2 - fitted.extent.midY))
    }

    /// `text` em maiúsculas, com o trecho da palavra falada refeito: "ß" vira "SS" e muda o comprimento.
    static func uppercased(_ text: String, highlight: NSRange?, locale: Locale) -> (String, NSRange?) {
        guard let highlight, let word = Range(highlight, in: text) else { return (text.uppercased(with: locale), nil) }
        let head = text[..<word.lowerBound].uppercased(with: locale), middle = text[word].uppercased(with: locale)
        return (head + middle + text[word.upperBound...].uppercased(with: locale),
                NSRange(location: head.utf16.count, length: middle.utf16.count))
    }

    /// A fonte do visual: a família instalada no peso mais perto do pedido (reta ou itálica), ou a do sistema quando a
    /// família falta no Mac. Por descritor, sem `NSFontManager`: o desenho roda fora do ator principal.
    private static func font(_ look: Captions.Look, size: Double, italic: Bool) -> NSFont {
        let weight: NSFont.Weight = switch look.weight {
        case .regular: .regular
        case .semibold: .semibold
        case .heavy: .heavy
        }
        if let family = look.font,
           let members = CTFontDescriptorCreateMatchingFontDescriptors(
               CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as CFDictionary),
               NSSet(object: kCTFontFamilyNameAttribute)) as? [CTFontDescriptor] {
            func distance(_ member: CTFontDescriptor) -> Double {
                let traits = CTFontDescriptorCopyAttribute(member, kCTFontTraitsAttribute) as? [CFString: Any] ?? [:]
                let slanted = (traits[kCTFontSymbolicTrait] as? UInt32 ?? 0) & CTFontSymbolicTraits.traitItalic.rawValue != 0
                // Itálico errado pesa mais que qualquer diferença de peso; largura fora da normal (condensada) também conta.
                return abs((traits[kCTFontWeightTrait] as? Double ?? 0) - weight.rawValue) + (slanted == italic ? 0 : 2)
                    + abs(traits[kCTFontWidthTrait] as? Double ?? 0)
            }
            if let best = members.min(by: { distance($0) < distance($1) }) { return CTFontCreateWithFontDescriptor(best, size, nil) }
        }
        let system = NSFont.systemFont(ofSize: size, weight: weight)
        let font = look.serif ? system.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? system : system
        guard italic else { return font }
        // shortcut: o semibold itálico sai sem o peso desde sempre (legenda do som da tela); trocar só quando puder mudar os vídeos de antes.
        guard look.weight != .semibold else { return NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(.italic), size: size) ?? font }
        return CTFontCreateCopyWithSymbolicTraits(font, size, nil, .traitItalic, .traitItalic) ?? font
    }

    /// Onde o trecho `range` está desenhado em `frame` (posto em `origin`): um retângulo por linha, da base das letras
    /// que descem ao topo das que sobem.
    private static func rects(of range: NSRange, in frame: CTFrame, at origin: CGPoint) -> [CGRect] {
        let lines = CTFrameGetLines(frame) as? [CTLine] ?? []
        var origins = [CGPoint](repeating: .zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRange(), &origins)
        return zip(lines, origins).compactMap { line, at in
            let span = CTLineGetStringRange(line)
            let lo = max(range.location, span.location), hi = min(NSMaxRange(range), span.location + span.length)
            guard lo < hi else { return nil }
            var ascent: CGFloat = 0, descent: CGFloat = 0
            CTLineGetTypographicBounds(line, &ascent, &descent, nil)
            let start = CTLineGetOffsetForStringIndex(line, lo, nil), end = CTLineGetOffsetForStringIndex(line, hi, nil)
            return CGRect(x: origin.x + at.x + start, y: origin.y + at.y - descent, width: end - start, height: ascent + descent)
        }
    }

    private static func color(_ hex: String) -> NSColor? {
        CIColor(hex: hex).map { NSColor(srgbRed: $0.red, green: $0.green, blue: $0.blue, alpha: $0.alpha) }
    }

    private static func isDark(_ color: NSColor) -> Bool {
        let c = color.usingColorSpace(.sRGB) ?? .white
        return 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent < 0.5
    }
}
