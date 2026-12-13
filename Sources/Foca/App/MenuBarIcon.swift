import AppKit

/// O ícone da barra de menus: a silhueta da foca do ícone do app (design/foca.svg) e, gravando, a bola
/// vermelha acesa no focinho. No Foca Dev leva o carimbo DEV do ícone (design/carimbo-dev.svg), para não se confundir
/// com o Foca instalado.
enum MenuBarIcon {
    /// Altura na barra de menus, em pontos (a barra tem 24).
    static let height: CGFloat = 19

    // Recorte da grade de 100 unidades do SVG: a foca inteira mais o lugar da bola, que fica reservado
    // mesmo apagada, para a foca não pular de lugar quando a gravação começa.
    private static let canvas = CGRect(x: 9, y: 1.5, width: 89, height: 81)

    // Mesmos traços do design/foca.svg (corpo e nadadeira), sem olho e sem sombra, que somem nesse tamanho.
    private static let body = "M26 70 C34 77 46 79 57 78 C65 77 71 73 72 66 C73 59 69 54 69 48 C69 44 71 42 74 39 L79.5 32.5 C81.5 29.5 78.5 26.5 75.5 27.5 C72.5 28.5 70.5 28 67.5 27 C61.5 25 55.5 29 54.5 36 C53.5 43 52 49 47 55 C42 61 36 64 30 64 C26 64 23 61 21 57 C19.5 53.2 16.4 50.7 13.4 50.8 C12.4 50.8 12 51.6 12.5 52.5 C13.9 55 15.4 57 16 59 C13.6 60.1 11.4 62.2 10.3 65 C9.9 66 10.4 66.6 11.4 66.9 C16 68 21.5 68.3 26 70 Z"
    private static let flipper = "M58.5 67.5 C62.5 66.5 66.5 68.5 70 71.5 C73 74 76 76.3 78.6 77.6 C81 78.8 81 81.2 78.2 81.4 C71.5 81.9 63.5 81.2 58 77.8 C55.8 76.4 55.5 70 58.5 67.5 Z"

    // A bola do ícone tem raio 7,5; aqui é maior para ser vista em 19 pt, apoiada no mesmo ponto do focinho.
    private static let ball = (center: CGPoint(x: 83.5, y: 14.5), radius: 12.0)
    private static let gap = 2.5  // anel vazio entre a bola e a foca, para a bola não se misturar com o corpo

    // O carimbo do design/carimbo-dev.svg (moldura 614 × 278 e as letras), sem a textura de tinta, que some nesse tamanho.
    private static let isDev = Bundle.main.bundleIdentifier != "app.foca.Foca"
    private static let letters = "M-254 -99 H-183 Q-92 -99 -92 -12 V12 Q-92 99 -183 99 H-254 Z M-197 -54 V54 H-183 Q-150 54 -150 14 V-14 Q-150 -54 -183 -54 Z M-63 -99 H71 V-55 H-7 V-24 H63 V18 H-7 V55 H73 V99 H-63 Z M88 -99 H148 L174 30 L200 -99 H258 L204 99 H142Z"
    private static let stamp: (center: CGPoint, width: CGFloat, angle: CGFloat, border: CGFloat, gap: CGFloat) =
        (CGPoint(x: 58, y: 66), 54, -14, 2.5, 2)

    /// Parada: só a foca, como imagem "template" (a barra de menus pinta de preto ou branco).
    /// Acesa: a foca na cor do texto da barra e a bola vermelha.
    static func image(lit: Bool) -> NSImage {
        let scale = height / canvas.height
        let size = CGSize(width: (canvas.width * scale).rounded(), height: height)
        let image = NSImage(size: size, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -canvas.minX, y: -canvas.minY)
            // Desenhado na hora, com a aparência da barra de menus: preto na barra clara, branco na escura.
            // Opaco, como a barra pinta a imagem template: a cor do texto é semitransparente e deixaria a foca mais clara.
            let color = (lit || isDev ? NSColor.labelColor : .black).withAlphaComponent(1)
            color.setFill()
            path(body).fill()
            path(flipper).fill()
            if isDev { drawStamp(in: context) }
            if lit {
                let r = ball.radius
                context.setBlendMode(.clear)
                context.fillEllipse(in: CGRect(x: ball.center.x - r - gap, y: ball.center.y - r - gap,
                                               width: 2 * (r + gap), height: 2 * (r + gap)))
                context.setBlendMode(.normal)
                NSColor.systemRed.setFill()
                NSBezierPath(ovalIn: CGRect(x: ball.center.x - r, y: ball.center.y - r, width: 2 * r, height: 2 * r)).fill()
            }
            return true
        }
        image.isTemplate = !lit && !isDev  // o carimbo é vermelho: fora do modo template, a foca vai na cor do texto
        image.accessibilityDescription = lit ? String(localized: "Foca gravando") : String(localized: "Foca")
        return image
    }

    /// O carimbo DEV inclinado sobre a foca, com uma folga vazia em volta para se ler em cima do corpo.
    private static func drawStamp(in context: CGContext) {
        context.saveGState()
        context.translateBy(x: stamp.center.x, y: stamp.center.y)
        context.rotate(by: stamp.angle * .pi / 180)
        let scale = stamp.width / 614
        context.scaleBy(x: scale, y: scale)
        let frame = CGRect(x: -307, y: -139, width: 614, height: 278)
        let border = stamp.border / scale
        context.setBlendMode(.clear)
        context.fill(frame.insetBy(dx: -stamp.gap / scale, dy: -stamp.gap / scale))
        context.setBlendMode(.normal)
        NSColor.systemRed.set()
        let box = NSBezierPath(roundedRect: frame.insetBy(dx: border / 2, dy: border / 2), xRadius: 16, yRadius: 16)
        box.lineWidth = border
        box.stroke()
        let text = path(letters)
        text.windingRule = .evenOdd
        text.fill()
        context.restoreGState()
    }

    /// Lê o subconjunto de SVG que os traços usam: M, L, H, V, C, Q e Z com coordenadas absolutas.
    static func path(_ svg: String) -> NSBezierPath {
        let path = NSBezierPath()
        var numbers: [CGFloat] = []
        var command: Character = " "
        func flush() {
            switch command {
            case "M" where numbers.count >= 2: path.move(to: CGPoint(x: numbers[0], y: numbers[1]))
            case "L" where numbers.count >= 2: path.line(to: CGPoint(x: numbers[0], y: numbers[1]))
            case "H": numbers.forEach { path.line(to: CGPoint(x: $0, y: path.currentPoint.y)) }
            case "V": numbers.forEach { path.line(to: CGPoint(x: path.currentPoint.x, y: $0)) }
            case "Q":
                var i = 0
                while i + 3 < numbers.count {
                    path.curve(to: CGPoint(x: numbers[i + 2], y: numbers[i + 3]),
                               controlPoint: CGPoint(x: numbers[i], y: numbers[i + 1]))
                    i += 4
                }
            case "C":
                var i = 0
                while i + 5 < numbers.count {
                    path.curve(to: CGPoint(x: numbers[i + 4], y: numbers[i + 5]),
                               controlPoint1: CGPoint(x: numbers[i], y: numbers[i + 1]),
                               controlPoint2: CGPoint(x: numbers[i + 2], y: numbers[i + 3]))
                    i += 6
                }
            case "Z": path.close()
            default: break
            }
            numbers = []
        }
        // As letras vêm grudadas no número ("M26"): separa antes de quebrar nos espaços.
        let spaced = svg.map { $0.isLetter ? " \($0) " : String($0) }.joined()
        for token in spaced.split(separator: " ") {
            if let letter = token.first, letter.isLetter {
                flush()
                command = letter
            } else if let value = Double(token) {
                numbers.append(value)
            }
        }
        flush()
        return path
    }
}
