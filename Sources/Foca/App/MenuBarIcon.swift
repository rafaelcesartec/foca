import AppKit

/// O ícone da barra de menus: a silhueta da foca do ícone do app (design/foca.svg) e, gravando, a bola
/// vermelha acesa no focinho.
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
            // Numa camada só: a cor do texto é semitransparente e escureceria onde a nadadeira cruza o corpo.
            // A cor sai opaca dentro da camada e a transparência vai na camada inteira.
            // Na Aurora a foca tem o degradê da aurora: com os dois apps abertos, há duas focas na barra de menus.
            if Main.isDev {
                // Uma forma de cada vez, com o mesmo degradê na tela inteira: juntas num caminho só, onde a nadadeira cruza
                // o corpo ficava um buraco.
                let gradient = NSGradient(colors: Design.auroraColors.map { NSColor(Design.color($0)) })
                for shape in [path(body), path(flipper)] {
                    NSGraphicsContext.saveGraphicsState()
                    shape.addClip()
                    gradient?.draw(in: canvas, angle: 0)
                    NSGraphicsContext.restoreGraphicsState()
                }
            } else {
                let color = (lit ? NSColor.labelColor : .black).usingColorSpace(.sRGB) ?? .black
                context.setAlpha(color.alphaComponent)
                context.beginTransparencyLayer(auxiliaryInfo: nil)
                color.withAlphaComponent(1).setFill()
                path(body).fill()
                path(flipper).fill()
                context.endTransparencyLayer()
                context.setAlpha(1)
            }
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
        image.isTemplate = !lit && !Main.isDev
        image.accessibilityDescription = lit ? String(localized: "Foca gravando") : String(localized: "Foca")
        return image
    }

    /// Lê o subconjunto de SVG que os traços usam: M, L, C e Z com coordenadas absolutas.
    static func path(_ svg: String) -> NSBezierPath {
        let path = NSBezierPath()
        var numbers: [CGFloat] = []
        var command: Character = " "
        func flush() {
            switch command {
            case "M" where numbers.count >= 2: path.move(to: CGPoint(x: numbers[0], y: numbers[1]))
            case "L" where numbers.count >= 2: path.line(to: CGPoint(x: numbers[0], y: numbers[1]))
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
