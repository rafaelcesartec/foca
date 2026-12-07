import CoreGraphics
import Foundation

/// Câmera num instante: ampliação e foco (0...1 na tela gravada, origem em cima).
struct CameraPose: Equatable, Sendable {
    var scale: Double
    var x: Double
    var y: Double
}

/// Geometria de um frame de saída: onde a tela gravada fica sobre o fundo. Em pixels de saída,
/// origem embaixo (Core Image).
struct RenderLayout: Equatable, Sendable {
    let output: CGSize
    /// Onde a tela gravada inteira fica, com ampliação 1.
    let screen: CGRect
    /// A parte do vídeo em que a tela aparece e onde o zoom acontece: o vídeo inteiro, ou a própria tela no
    /// layout dividido.
    let viewport: CGRect
    /// A metade da câmera no layout dividido; nil nos outros.
    let cameraArea: CGRect?
    let cornerRadius: Double
    /// A parte da tela gravada que aparece (0...1, origem em cima): o que sobra depois do recorte (`FrameStyle.crop`).
    let crop: Sides
    /// O tamanho da tela gravada que aparece, em pixels da gravação (depois do recorte).
    let sourceSize: CGSize
    /// Pixels de saída por pixel de referência (lado menor 1080): sombra, cursor e margens
    /// escalam por aqui, para o preview e a exportação baterem em qualquer resolução.
    var unit: Double { min(output.width, output.height) / 1080 }

    /// O vão de cada lado em pixels de saída: 100% é 20% da dimensão daquele lado (`FrameStyle.spacing`). Superior e
    /// inferior acima de 100% não crescem a margem; viram a posição vertical (`verticalShift`).
    static func insets(_ spacing: Sides, in output: CGSize) -> (left: Double, right: Double, top: Double, bottom: Double) {
        func side(_ v: Double) -> Double { min(max(v, 0), 1) * 0.2 }
        return (side(spacing.left) * output.width, side(spacing.right) * output.width,
                side(spacing.top) * output.height, side(spacing.bottom) * output.height)
    }

    /// De quanto da metade do espaço livre na vertical o vídeo desce (positivo) ou sobe (negativo): (superior − inferior) / 2,5.
    static func verticalShift(_ spacing: Sides) -> Double {
        (min(max(spacing.top, 0), 2.5) - min(max(spacing.bottom, 0), 2.5)) / 2.5
    }

    /// Cantos de um vídeo de `size` no quadro `output`: `radius` do lado menor dele, até metade, e nenhum quando ele enche o quadro.
    static func cornerRadius(_ radius: Double, video size: CGSize, output: CGSize) -> Double {
        guard size.width < output.width - 1 || size.height < output.height - 1 else { return 0 }
        let short = min(size.width, size.height)
        return min(max(radius, 0) * short, short / 2)
    }

    /// `split`: layout dividido; `cameraOnly`: só a câmera, que ocupa o vídeo todo menos o espaçamento. Os dois só
    /// quando há câmera gravada.
    init(output: CGSize, source recorded: CGSize, style: FrameStyle, split: Bool = false, cameraOnly: Bool = false) {
        self.output = output
        let inset = Self.insets(style.spacing, in: output)
        let recorded = recorded.width > 0 && recorded.height > 0 ? recorded : CGSize(width: 16, height: 9)
        // O recorte só vale para a tela gravada, nunca para a câmera; os dois lados juntos deixam pelo menos 10% dela.
        func cut(_ a: Double, _ b: Double) -> (Double, Double) {
            let (a, b) = cameraOnly ? (0, 0) : (min(max(a, 0), 0.5), min(max(b, 0), 0.5))
            let k = min(1, 0.9 / max(a + b, 1e-9))
            return (a * k, b * k)
        }
        let (left, right) = cut(style.crop.left, style.crop.right), (top, bottom) = cut(style.crop.top, style.crop.bottom)
        let crop = Sides(top: top, bottom: bottom, left: left, right: right)
        self.crop = crop
        let source = CGSize(width: recorded.width * (1 - crop.left - crop.right), height: recorded.height * (1 - crop.top - crop.bottom))
        sourceSize = source
        let area = CGRect(x: inset.left, y: inset.bottom, width: output.width - inset.left - inset.right,
                          height: output.height - inset.top - inset.bottom)
        if cameraOnly {
            // A proporção é a do vídeo, não a da tela gravada: num vídeo vertical, você ocupa a altura toda.
            screen = area.integral
            viewport = CGRect(origin: .zero, size: output)
            cameraArea = nil
            cornerRadius = Self.cornerRadius(style.radius, video: screen.size, output: output)
            return
        }
        // A tela em cover dentro de `part`: o que sobra dos lados fica de fora, e o mouse mostra o resto.
        func covering(_ part: CGRect) -> CGRect {
            let cover = max(part.width / source.width, part.height / source.height)
            let size = CGSize(width: (source.width * cover).rounded(.up), height: (source.height * cover).rounded(.up))
            return CGRect(x: (part.midX - size.width / 2).rounded(), y: (part.midY - size.height / 2).rounded(), width: size.width, height: size.height)
        }
        // A tela inteira, sem corte, dentro de `part`; até 1 px de folga é arredondamento: ela encosta na borda, senão sobra
        // uma linha do fundo.
        func fitting(_ part: CGRect) -> CGRect {
            let scale = min(part.width / source.width, part.height / source.height)
            func snap(_ v: Double, _ limit: Double) -> Double { limit - v <= 1 ? limit : v.rounded() }
            let size = CGSize(width: snap(source.width * scale, part.width), height: snap(source.height * scale, part.height))
            return CGRect(x: (part.midX - size.width / 2).rounded(), y: (part.midY - size.height / 2).rounded(),
                          width: size.width, height: size.height)
        }
        // Vão entre as duas partes do dividido: a média dos quatro lados.
        let gap = (inset.left + inset.right + inset.top + inset.bottom) / 4
        if split {
            // Vertical: a câmera em cima ou embaixo, com `cameraShare` da altura útil, e a tela no resto: em cover
            // (`fillsScreen`) ou inteira e centrada. Horizontal: a tela inteira na altura toda à esquerda, até 65% da
            // largura, e a câmera fica com o resto. Com espaçamento, um vão igual entre as duas.
            if output.height > output.width {
                let camera = ((area.height - gap) * style.cameraShare).rounded()
                let rest = area.height - gap - camera
                cameraArea = CGRect(x: area.minX, y: style.cameraOnTop ? area.maxY - camera : area.minY, width: area.width, height: camera)
                viewport = CGRect(x: area.minX, y: style.cameraOnTop ? area.minY : area.minY + camera + gap, width: area.width, height: rest)
                let shown = style.fillsScreen ? covering(viewport) : fitting(viewport)
                screen = shown
                // Sem espaçamento as duas partes encostam entre si e nas bordas: o canto arredondado só mostraria o fundo.
                cornerRadius = gap > 0 ? Self.cornerRadius(style.radius, video: style.fillsScreen ? viewport.size : shown.size, output: output) : 0
                return
            }
            let length = min(area.height * source.width / source.height, (area.width - gap) * 0.65).rounded()
            let part = CGRect(x: area.minX, y: area.minY, width: length, height: area.height)
            cameraArea = CGRect(x: area.minX + length + gap, y: area.minY, width: area.width - gap - length, height: area.height)
            screen = fitting(part)
            viewport = screen  // o zoom acontece dentro da tela, sem invadir a câmera
            cornerRadius = gap > 0 ? Self.cornerRadius(style.radius, video: screen.size, output: output) : 0
            return
        }
        cameraArea = nil
        if style.aspect == .vertical && style.fillsScreen {
            // Preencher (também o Dividido sem a câmera): a tela cobre a área que a margem deixa; sem margem, o quadro todo.
            viewport = area.integral
            screen = covering(viewport)
            cornerRadius = Self.cornerRadius(style.radius, video: viewport.size, output: output)
            return
        }
        viewport = CGRect(origin: .zero, size: output)
        let fit = min(area.width / source.width, area.height / source.height)
        // Mesma paridade da saída: a tela fica centrada em pixel inteiro e a câmera em 1x é a identidade
        // (meio pixel de deslocamento reamostraria e borraria o frame inteiro).
        func sameParity(_ v: Double, _ total: Double) -> Double {
            let r = v.rounded(.down)
            return Int(r) % 2 == Int(total) % 2 ? r : r - 1
        }
        // Até 2 px de folga é só arredondamento (sem espaçamento): a tela preenche, senão o fundo vira uma linha na borda.
        func filling(_ v: Double, _ total: Double) -> Double { total - v <= 2 ? total : v }
        let width = filling(sameParity(source.width * fit, output.width), output.width)
        let height = filling(sameParity(source.height * fit, output.height), output.height)
        // Centrada na área que sobrou; a posição vertical (superior > inferior) desloca dentro do espaço livre.
        let free = max(area.height - height, 0)
        let y = area.midY - height / 2 - Self.verticalShift(style.spacing) * free / 2
        screen = CGRect(x: (area.midX - width / 2).rounded(), y: y.rounded(), width: width, height: height)
        cornerRadius = Self.cornerRadius(style.radius, video: CGSize(width: width, height: height), output: output)
    }

    /// Tamanho do vídeo de saída, dimensões pares. O Automático tem o lado menor = `resolution`. O 9:16 também. Nas outras
    /// proporções a tela entra inteira no quadro, então o quadro cresce no lado em que ela encosta, para ela manter os
    /// mesmos pixels do Automático. O lado menor nunca passa do maior `Resolution` da exportação.
    /// `original`: o tamanho do Original (`RecordingInfo.originalSize`), que numa janela é o do monitor.
    /// `resolution` 0 = o lado menor da gravação.
    static func outputSize(resolution: Int, aspect: FrameStyle.Aspect, original: CGSize) -> CGSize {
        let auto = FrameStyle.Aspect.auto.ratio(original: original)
        let ratio = aspect.ratio(original: original)
        let short = resolution == 0 ? min(original.width, original.height) : Double(resolution)
        var (width, height) = auto >= 1 ? (short * auto, short) : (short, short / auto)
        if aspect == .vertical { (width, height) = (short, short / ratio) }
        else if ratio < auto { height = width / ratio }
        else if ratio > auto { width = height * ratio }
        let top = Double(ExportSettings.Resolution.allCases.map(\.rawValue).max() ?? resolution)
        let limit = resolution == 0 ? max(top, short) : top  // o Original não encolhe numa tela acima de 2160
        let fit = min(1, limit / max(min(width, height), 1))
        let even = { (v: Double) in max(2, (v * fit / 2).rounded() * 2) }
        return CGSize(width: even(width), height: even(height))
    }

    /// O tamanho do vídeo exportado com `settings` (o do GIF vem do `GIFFit`).
    static func outputSize(_ settings: ExportSettings, aspect: FrameStyle.Aspect, original: CGSize) -> CGSize {
        outputSize(resolution: settings.resolution.rawValue, aspect: aspect, original: original)
    }

    /// A tela aparece só dentro de uma área do vídeo (`viewport`), recortada: no dividido e no 9:16 que preenche. O zoom e o
    /// deslizar acontecem dentro dela, com a moldura parada.
    var isCropped: Bool { cameraArea != nil || viewport.size != output || !viewport.contains(screen) }

    /// A tela inteira cabe na área recortada sem cobri-la (o Dividido sem Preencher): a moldura é a tela, e o zoom a faz
    /// crescer até a área.
    var fitsInViewport: Bool { isCropped && (screen.width < viewport.width - 1 || screen.height < viewport.height - 1) }

    /// A parte à mostra da tela cobre o quadro todo: sem fundo, sem sombra, sem cantos.
    var coversOutput: Bool { viewport == CGRect(origin: .zero, size: output) && screen.contains(viewport) }

    /// Largura e altura da saída em frações da tela gravada (a área visível com ampliação 1).
    /// O caminho da câmera usa isso para limitar o foco sem conhecer a resolução.
    /// Com recorte, a saída mostra menos da tela gravada inteira: a razão é sobre ela, sem o recorte.
    var viewRatio: SIMD2<Double> {
        SIMD2(viewport.width / screen.width * (1 - crop.left - crop.right), viewport.height / screen.height * (1 - crop.top - crop.bottom))
    }

    /// Um ponto da tela gravada inteira (0...1, origem em cima) na tela recortada; passa de 0...1 fora do recorte.
    private func visible(x: Double, y: Double) -> (x: Double, y: Double) {
        ((x - crop.left) / (1 - crop.left - crop.right), (y - crop.top) / (1 - crop.top - crop.bottom))
    }

    /// Transformação da cena (fundo, tela e cursor em pixels de saída) para a saída ampliada.
    /// O centro é limitado para a área visível não sair da tela gravada quando ela cabe ali;
    /// enquanto não cabe (ampliação pequena), fica no meio da tela, o que mantém 1x = identidade.
    func camera(_ pose: CameraPose) -> CGAffineTransform {
        let s = max(1, pose.scale)
        let seen = visible(x: pose.x, y: pose.y)
        let focus = CGPoint(x: screen.minX + seen.x * screen.width, y: screen.maxY - seen.y * screen.height)
        func clamp(_ v: Double, _ lo: Double, _ hi: Double, _ mid: Double) -> Double {
            lo <= hi ? min(max(v, lo), hi) : mid
        }
        let halfW = viewport.width / (2 * s), halfH = viewport.height / (2 * s)
        // Tela menor que o quadro: o meio é o do quadro, não o da tela, que o espaçamento pode ter deslocado (1x = identidade).
        let cx = clamp(focus.x, screen.minX + halfW, screen.maxX - halfW, viewport.midX)
        let cy = clamp(focus.y, screen.minY + halfH, screen.maxY - halfH, viewport.midY)
        return CGAffineTransform(translationX: -cx, y: -cy)
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: viewport.midX, y: viewport.midY))
    }

    /// Ponto da tela gravada (0...1, origem em cima) em pixels de saída, antes da câmera.
    func scenePoint(x: Double, y: Double) -> CGPoint {
        let seen = visible(x: x, y: y)
        return CGPoint(x: screen.minX + seen.x * screen.width, y: screen.maxY - seen.y * screen.height)
    }

    /// O tamanho da bolha da câmera sem encolher, em pixels de saída: `size` do lado menor do vídeo é o lado do círculo e do
    /// quadrado; os retângulos têm a mesma área, o largo em 16:9 (o quadro da câmera inteiro) e o alto em 9:16.
    func bubbleSize(_ style: CameraStyle) -> CGSize {
        let d = (min(max(style.size, 0.05), 0.6) * min(output.width, output.height)).rounded()
        let long = (d * 4 / 3).rounded(), short = (d * 3 / 4).rounded()
        switch style.shape {
        case .circle, .square: return CGSize(width: d, height: d)
        case .wide: return CGSize(width: long, height: short)
        case .tall: return CGSize(width: short, height: long)
        }
    }

    /// Onde a bolha da câmera fica em pixels de saída (origem embaixo), na posição da grade 3×3, a 24 pt da borda vezes
    /// `CameraStyle.edgeDistance`. `dodge` (0...1) desliza até a borda oposta (`dodgeCell`).
    func bubbleRect(style: CameraStyle, zoom: Double, dodge: Double = 0) -> CGRect {
        let shrink = style.shrinkWhenZoomed ? 1 - (1 - 1 / max(zoom, 1)) * 0.4 : 1
        let box = bubbleSize(style)
        let margin = 24 * unit * min(max(style.edgeDistance, CameraStyle.edgeDistances.lowerBound), CameraStyle.edgeDistances.upperBound)
        let size = CGSize(width: box.width * shrink, height: box.height * shrink)
        let (column, row) = style.position.cell
        let away = dodgeCell(style.position)
        let xs = [margin, (output.width - size.width) / 2, output.width - margin - size.width]
        let ys = [output.height - margin - size.height, (output.height - size.height) / 2, margin]  // de cima para baixo
        return CGRect(x: xs[column] + (xs[away.column] - xs[column]) * dodge, y: ys[row] + (ys[away.row] - ys[row]) * dodge,
                      width: size.width, height: size.height)
    }

    /// Para onde a bolha sai da frente do cursor: sempre para a borda oposta. No meio de um lado, o outro lado; no topo e
    /// embaixo, a outra borda; no canto, pelo lado mais curto do vídeo (cima ↔ baixo no deitado, esquerda ↔ direita no em pé);
    /// no centro, sem borda, para cima.
    func dodgeCell(_ position: GridPosition) -> (column: Int, row: Int) {
        let (column, row) = position.cell
        switch (column, row) {
        case (1, 1): return (1, 0)
        case (_, 1): return (2 - column, 1)
        case (1, _): return (1, 2 - row)
        default: return output.height > output.width ? (2 - column, row) : (column, 2 - row)
        }
    }
}

/// Retângulo com cantos de superelipse (expoente 4): a curvatura cresce aos poucos, sem a quina
/// que o arco circular deixa onde encontra a reta.
func squirclePath(_ rect: CGRect, radius: Double) -> CGPath {
    let r = min(radius, min(rect.width, rect.height) / 2)
    guard r > 0.5 else { return CGPath(rect: rect, transform: nil) }
    let path = CGMutablePath()
    let corners = [(rect.maxX - r, rect.maxY - r), (rect.minX + r, rect.maxY - r),
                   (rect.minX + r, rect.minY + r), (rect.maxX - r, rect.minY + r)]
    let steps = 24
    for (k, corner) in corners.enumerated() {
        for i in 0...steps {
            let a = (Double(k) + Double(i) / Double(steps)) * .pi / 2
            let c = cos(a), s = sin(a)
            let p = CGPoint(x: corner.0 + r * copysign(pow(abs(c), 0.5), c),
                            y: corner.1 + r * copysign(pow(abs(s), 0.5), s))
            if k == 0 && i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
    }
    path.closeSubpath()
    return path
}
