import AppKit
import CoreImage
import ImageIO

/// Um formato de cursor pronto para desenhar, em alguns tamanhos (cada um metade do anterior), para
/// reduzir no máximo 2x por frame sem serrilhar.
struct CursorSprite: @unchecked Sendable {  // struct de valor; CIImage é imutável
    var levels: [CIImage]  // do maior para o menor
    var hotspot: CGPoint   // fração da largura e da altura, origem em cima
    var height: Double     // em pontos
    /// O papel do cursor gravado (`CursorRole`), para um pacote de cursor o trocar; nil se não é um dos conhecidos.
    var role: CursorRole? = nil

    /// A imagem para desenhar com `pixels` de altura, já na escala certa e com o hotspot na origem.
    func image(height pixels: Double) -> CIImage {
        var level = levels[0]
        for candidate in levels.dropFirst() where candidate.extent.height >= pixels { level = candidate }
        let s = pixels / level.extent.height
        let hot = CGPoint(x: hotspot.x * level.extent.width, y: (1 - hotspot.y) * level.extent.height)
        return level.transformed(by: CGAffineTransform(translationX: -hot.x, y: -hot.y).concatenating(CGAffineTransform(scaleX: s, y: s)))
    }

    static func load(_ cursor: CursorImage, from folder: URL) -> CursorSprite? {
        let url = folder.appending(path: "\(cursor.id).png")
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let loaded = CGImageSourceCreateImageAtIndex(source, 0, nil), cursor.height > 0, cursor.width > 0
        else { return nil }
        let points = CGSize(width: cursor.width, height: cursor.height)
        var image = repairingSmallDrawing(loaded, points: points)
        // Em 1x (gravações antigas) o cursor borra ao ampliar: se for um cursor padrão do macOS, redesenha em 8x.
        if image.width <= Int(points.width.rounded()), let sharp = sharpSystemCursor(matching: image, points: points) {
            image = sharp
        }
        var levels = [RenderContext.bake(CIImage(cgImage: image), size: CGSize(width: image.width, height: image.height))]
        while let last = levels.last, last.extent.height > 12 {
            let half = last.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: 0.5])
            levels.append(RenderContext.bake(half, size: half.extent.size))
        }
        var sprite = CursorSprite(levels: levels, hotspot: CGPoint(x: cursor.hotspotX / cursor.width, y: cursor.hotspotY / cursor.height),
                                  height: cursor.height)
        sprite.role = systemRole(matching: image, points: points) ?? (sprite.isArrowLike ? .default : nil)
        return sprite
    }

    /// Gravações de antes da correção do `CursorStore` salvaram o cursor em 1x no canto de baixo de um PNG
    /// maior, todo transparente em volta. Se nada aparece fora desse canto, recorta só ele.
    static func repairingSmallDrawing(_ image: CGImage, points: CGSize) -> CGImage {
        let w = Int(points.width.rounded()), h = Int(points.height.rounded())
        guard image.width > w, image.height > h, w > 0, h > 0,
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self)
        else { return image }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        // Na memória do contexto a linha 0 é o topo da imagem; o canto de baixo são as últimas `h` linhas.
        for y in 0..<image.height {
            for x in 0..<image.width where (x >= w || y < image.height - h) && pixels[(y * image.width + x) * 4 + 3] > 0 {
                return image
            }
        }
        return image.cropping(to: CGRect(x: 0, y: image.height - h, width: w, height: h)) ?? image
    }

    /// Cursores padrão do macOS que dá para redesenhar, cada um com o seu papel.
    private static var systemCursors: [(cursor: NSCursor, role: CursorRole)] {
        [(.arrow, .default), (.pointingHand, .pointer), (.iBeam, .text), (.openHand, .grab), (.closedHand, .grabbing),
         (.crosshair, .crosshair), (.contextualMenu, .contextMenu), (.operationNotAllowed, .notAllowed), (.dragCopy, .copy),
         (.dragLink, .alias), (.resizeLeftRight, .colResize), (.resizeUpDown, .rowResize), (.resizeLeft, .wResize),
         (.resizeRight, .eResize), (.resizeUp, .nResize), (.resizeDown, .sResize), (.iBeamCursorForVerticalLayout, .verticalText)]
    }

    /// O cursor do sistema que `image` (em qualquer resolução, `points` de tamanho) é; senão nil. Devolve a posição em
    /// `systemCursors` e o papel.
    private static func systemCursor(matching image: CGImage, points: CGSize) -> (index: Int, role: CursorRole)? {
        // Compara na resolução da imagem gravada: o sistema desenhado no mesmo tamanho dá os mesmos pixels, sem reduzir nada.
        let w = image.width, h = image.height
        guard w > 0, h > 0, let recorded = bitmap(w, h, { $0.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h)) }),
              let a = recorded.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let cursors = systemCursors
        // Por índice: o `for in` direto nessa lista de NSCursor não roda o corpo (visto no Swift 6.4).
        for i in cursors.indices where cursors[i].cursor.image.size == points {
            guard let candidate = drawing(cursors[i].cursor.image, w, h), let b = candidate.data?.assumingMemoryBound(to: UInt8.self)
            else { continue }
            // Mesmo desenho, com folga para diferenças de cor do bitmap em que cada um foi desenhado.
            let difference = (0..<(w * h * 4)).reduce(0) { $0 + abs(Int(a[$1]) - Int(b[$1])) }
            if difference <= w * h * 4 * 3 { return (i, cursors[i].role) }
        }
        return nil
    }

    /// O papel do cursor do sistema que `image` é (ver `systemCursor`).
    static func systemRole(matching image: CGImage, points: CGSize) -> CursorRole? {
        systemCursor(matching: image, points: points)?.role
    }

    /// O mesmo cursor do sistema em 8x, se `image` (em 1x, `points` de tamanho) for um deles; senão nil.
    static func sharpSystemCursor(matching image: CGImage, points: CGSize) -> CGImage? {
        guard let match = systemCursor(matching: image, points: points) else { return nil }
        return drawing(systemCursors[match.index].cursor.image, Int(points.width.rounded()), Int(points.height.rounded()), scale: 8)?.makeImage()
    }

    private static func bitmap(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> CGContext? {
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        draw(context)
        return context
    }

    private static func drawing(_ cursor: NSImage, _ w: Int, _ h: Int, scale: Int = 1) -> CGContext? {
        bitmap(w * scale, h * scale) { context in
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            cursor.draw(in: CGRect(x: 0, y: 0, width: w * scale, height: h * scale))
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    /// As imagens de um pacote de cursor, uma por papel, desenhadas nos mesmos tamanhos dos outros cursores; a que não
    /// abre fica de fora, e o papel dela segue o cursor gravado. `folder` é a pasta do pacote.
    static func loadPack(_ pack: CursorPack, in folder: URL) -> [CursorRole: CursorSprite] {
        Dictionary(uniqueKeysWithValues: pack.entries.compactMap { role, entry in sprite(role, entry, in: folder).map { (role, $0) } })
    }

    /// A pasta do pacote chamado `name` na primeira de `folders` que o tem, carregada; vazio sem nome, sem pasta ou com pacote inválido.
    static func loadPack(named name: String?, in folders: [URL]) -> [CursorRole: CursorSprite] {
        guard let name,
              let folder = folders.map({ $0.appending(component: name, directoryHint: .isDirectory) })
                  .first(where: { FileManager.default.fileExists(atPath: $0.path) }),
              let pack = try? CursorPack.load(from: folder) else { return [:] }
        return loadPack(pack, in: folder)
    }

    private static func sprite(_ role: CursorRole, _ entry: CursorPack.Entry, in folder: URL) -> CursorSprite? {
        // O NSImage lê PNG e SVG; o SVG fica nítido em qualquer tamanho.
        guard let image = NSImage(contentsOf: folder.appending(component: entry.file)), image.size.width > 0, image.size.height > 0 else { return nil }
        // Sem altura, a do cursor do macOS daquele papel (ou do sinônimo), para o pacote ter o tamanho dos gravados.
        let system = systemCursors
        let matched = system.indices.first { system[$0].role == role } ?? system.indices.first { system[$0].role == role.synonym }
        // Sem janela aberta o macOS dá alguns cursores sem tamanho: aí vale a altura da seta desenhada.
        let systemHeight = system[matched ?? 0].cursor.image.size.height
        let height = entry.height ?? (systemHeight > 0 ? systemHeight : Self.arrow.height)
        let size = CGSize(width: height * image.size.width / image.size.height, height: height)
        let hotspot = entry.hotspot ?? role.defaultHotspot
        var sprite = drawn(size: size, hotspot: CGPoint(x: hotspot[0] * size.width, y: hotspot[1] * size.height)) { context in
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)  // o desenho de `drawn` tem a origem em cima
            image.draw(in: CGRect(origin: .zero, size: size), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
        }
        sprite.role = role
        return sprite
    }

    /// A imagem de um estilo, para mostrar a escolha no editor (o "do sistema" é a seta padrão).
    static func preview(_ style: CursorStyle.Shape) -> CGImage? {
        let sprite = switch style {
        case .system: CursorSprite.arrow
        case .modern: CursorSprite.modern
        case .dot: CursorSprite.dot
        }
        return preview(sprite)
    }

    /// A imagem `default` de um pacote (ou a primeira), para mostrar a escolha.
    static func preview(pack: CursorPack, in folder: URL) -> CGImage? {
        let entries = pack.entries
        guard let role = entries[.default] != nil ? .default : entries.keys.min(by: { $0.rawValue < $1.rawValue }),
              let sprite = entries[role].flatMap({ sprite(role, $0, in: folder) }) else { return nil }
        return preview(sprite)
    }

    private static func preview(_ sprite: CursorSprite) -> CGImage? {
        let image = sprite.levels[min(1, sprite.levels.count - 1)]  // 128 px: nítido em Retina num botão pequeno
        return RenderContext.shared.createCGImage(image, from: image.extent)
    }

    /// O cursor de cada quadro: o do pacote de cursor com o papel do gravado; senão o gravado, ou o desenhado do estilo
    /// escolhido no editor. Com pacote, o papel que ele não traz fica como o estilo do sistema deixaria (o gravado).
    static func choose(_ id: String?, recorded sprites: [String: CursorSprite], style: CursorStyle.Shape,
                       pack: [CursorRole: CursorSprite] = [:]) -> CursorSprite {
        let recorded = id.flatMap { sprites[$0] }
        if !pack.isEmpty {
            // Sem cursor gravado, quem aparece é a seta desenhada: o papel `default`.
            let role = recorded == nil ? CursorRole.default : recorded?.role
            if let found = role.flatMap({ pack[$0] ?? $0.synonym.flatMap { pack[$0] } }) { return found }
        }
        switch pack.isEmpty ? style : .system {
        // Seta gravada em 1x que não deu para refazer nítida: a desenhada, mesmo formato e nítida em qualquer tamanho.
        case .system: return recorded.map { $0.isArrowLike && $0.isLowResolution ? .arrow : $0 } ?? .arrow
        case .dot: return .dot
        case .modern: return recorded.map { $0.isArrowLike ? .modern : $0 } ?? .modern
        }
    }

    /// Setas têm a ponta (hotspot) no canto de cima à esquerda; mão, texto e redimensionar, perto do meio.
    var isArrowLike: Bool { hotspot.x < 0.25 && hotspot.y < 0.25 }

    /// Só 1 pixel por ponto: borra quando o cursor aparece maior que o real.
    var isLowResolution: Bool { (levels.first?.extent.height ?? 0) <= height + 0.5 }

    /// Desenho vetorial em `size` pontos (origem em cima), nos tamanhos de 128 a 16 px.
    private static func drawn(size: CGSize, hotspot: CGPoint, _ draw: @escaping (CGContext) -> Void) -> CursorSprite {
        let levels = [256.0, 128, 64, 32, 16].map { height in
            let k = height / size.height
            return RenderContext.draw(size: CGSize(width: size.width * k, height: height)) { context in
                context.translateBy(x: 0, y: height)
                context.scaleBy(x: k, y: -k)
                draw(context)
            }
        }
        return CursorSprite(levels: levels, hotspot: CGPoint(x: hotspot.x / size.width, y: hotspot.y / size.height),
                            height: size.height)
    }

    /// Seta arredondada, preta com contorno branco e sombra, apontando para cima à esquerda.
    static let modern: CursorSprite = drawn(size: CGSize(width: 22, height: 22), hotspot: CGPoint(x: 3.5, y: 3.5)) { context in
        // Ponta, canto direito, encaixe e canto de baixo, cada um com o seu raio: a ponta mais fina, o resto bem suave.
        let path = roundedPolygon([(CGPoint(x: 3.5, y: 3.5), 1.1), (CGPoint(x: 20, y: 10.2), 1.5),
                                   (CGPoint(x: 12.4, y: 12.4), 1), (CGPoint(x: 10.2, y: 20), 1.5)])
        context.setShadow(offset: CGSize(width: 0, height: -0.8), blur: 1.8, color: CGColor(gray: 0, alpha: 0.4))
        context.addPath(path)
        context.setStrokeColor(gray: 1, alpha: 1)
        context.setLineWidth(3.4)
        context.setLineJoin(.round)
        context.strokePath()
        context.setShadow(offset: .zero, blur: 0)
        context.addPath(path)
        context.setFillColor(gray: 0, alpha: 1)
        context.fillPath()
    }

    /// Polígono fechado com cada canto arredondado no raio dado.
    private static func roundedPolygon(_ corners: [(CGPoint, CGFloat)]) -> CGPath {
        let path = CGMutablePath()
        let last = corners[corners.count - 1].0, first = corners[0].0
        path.move(to: CGPoint(x: (last.x + first.x) / 2, y: (last.y + first.y) / 2))
        for (i, (corner, radius)) in corners.enumerated() {
            path.addArc(tangent1End: corner, tangent2End: corners[(i + 1) % corners.count].0, radius: radius)
        }
        path.closeSubpath()
        return path
    }

    /// Ponto cinza translúcido, como o do Recordly (os valores, não o código): disco #B3B3B3 com um fio branco quase
    /// apagado na borda e sombra leve, tudo numa camada a 62%, centrado onde o mouse está.
    static let dot: CursorSprite = drawn(size: CGSize(width: 24, height: 24), hotspot: CGPoint(x: 12, y: 12)) { context in
        let diameter = 19.0, unit = diameter / 48  // o Recordly desenha num quadro de 64 com o disco de 48
        let circle = CGRect(x: (24 - diameter) / 2, y: (24 - diameter) / 2, width: diameter, height: diameter)
        let scale = context.ctm.a  // a sombra é em pixels do bitmap, fora da escala: cresce junto com o nível
        context.setAlpha(0.62)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setShadow(offset: CGSize(width: 0, height: -unit * scale), blur: 3 * unit * scale,
                          color: CGColor(gray: 0, alpha: 0.18))
        context.setFillColor(gray: 179 / 255, alpha: 1)
        context.fillEllipse(in: circle)
        context.setShadow(offset: .zero, blur: 0)
        let ring = 0.7 * unit
        context.setStrokeColor(gray: 1, alpha: 0.4)
        context.setLineWidth(ring)
        context.strokeEllipse(in: circle.insetBy(dx: ring / 2, dy: ring / 2))
        context.endTransparencyLayer()
    }

    /// Seta desenhada por código, para gravações sem o formato do cursor salvo.
    static let arrow: CursorSprite = {
        // Contorno em pontos (17x24, origem em cima), parecido com a seta do macOS.
        let outline: [CGPoint] = [(1.5, 1.5), (1.5, 18.5), (5.6, 14.7), (8.6, 21.6), (11.6, 20.3),
                                  (8.7, 13.5), (14.3, 13.5)].map { CGPoint(x: $0.0, y: $0.1) }
        let size = CGSize(width: 17, height: 24)
        let levels = [256.0, 128, 64, 32, 16].map { height in
            let k = height / size.height
            return RenderContext.draw(size: CGSize(width: size.width * k, height: height)) { context in
                context.translateBy(x: 0, y: height)
                context.scaleBy(x: k, y: -k)
                let path = CGMutablePath()
                path.addLines(between: outline)
                path.closeSubpath()
                context.setLineJoin(.round)
                context.setShadow(offset: CGSize(width: 0, height: -0.6), blur: 1.2,
                                  color: CGColor(gray: 0, alpha: 0.35))
                context.addPath(path)
                context.setFillColor(gray: 1, alpha: 1)
                context.setStrokeColor(gray: 1, alpha: 1)
                context.setLineWidth(2.6)
                context.drawPath(using: .fillStroke)
                context.setShadow(offset: .zero, blur: 0)
                context.addPath(path)
                context.setFillColor(gray: 0, alpha: 1)
                context.fillPath()
            }
        }
        return CursorSprite(levels: levels, hotspot: CGPoint(x: 1.5 / size.width, y: 1.5 / size.height), height: size.height)
    }()
}
