import CoreImage
import Foundation

/// Monta um frame do vídeo editado: fundo, sombra, tela com cantos arredondados e cursor, tudo dentro
/// da câmera (zoom), e a câmera do rosto por cima. Função pura do tempo da gravação e do estado.
enum FrameRenderer {
    /// `time` é da gravação. `shot`: o plano (tela, bolha, dividido, câmera), que o compositor tira do tempo editado;
    /// sem ele, o da primeira vez que `time` aparece no vídeo editado.
    /// `sampleKeys`: sem tecla da gravação à vista, a amostra parada de `KeystrokeTrack.sample` (só o preview do editor).
    /// `background`: o quadro do vídeo de fundo neste instante, quando o fundo é um vídeo (`Background.video`).
    /// `edited`: o instante do vídeo editado, que move o orbe (ele não segue os cortes); sem ele, o da primeira vez
    /// que `time` aparece.
    static func image(screen: CIImage?, camera: CIImage?, at time: Double, size: CGSize, state: RenderState, shot: Shot? = nil,
                      sampleKeys: Bool = false, background: CIImage? = nil, edited: Double? = nil, maximumQuality: Bool? = nil) -> CIImage {
        var shot = shot ?? defaultShot(at: time, state: state)
        // Sem quadro da câmera, a tela no lugar dela, sem esticar.
        if shot == .camera, camera == nil { shot = .screen }
        let editedTime = edited ?? state.timeline.editedTime(time) ?? time
        var image = composed(screen: screen, camera: camera, at: time, size: size, state: state, shot: shot, background: background,
                             orbTime: editedTime, maximumQuality: maximumQuality ?? state.maximumQuality)
        if let captions = state.captions, captions.visible {
            let lines = captions.lines(at: editedTime).filter { !$0.text.isEmpty }
            let layout = lines.isEmpty ? nil : state.scene(size, shot).layout
            for line in lines {
                image = caption(line, at: editedTime, over: image, layout: layout!, captions: captions, shot: shot, state: state)
            }
        }
        image = keystrokes(over: image, at: time, edited: editedTime, size: size, state: state, shot: shot, sample: sampleKeys)
        return image.cropped(to: CGRect(origin: .zero, size: size))
    }

    static func blurred(_ image: CIImage, areas: [Sides], size: CGSize) -> CIImage {
        guard !areas.isEmpty else { return image }
        let softened = image.clampedToExtent().applyingGaussianBlur(sigma: max(8, min(size.width, size.height) / 32))
        return areas.reduce(image) { result, area in
            let rect = CGRect(x: area.left * size.width, y: area.bottom * size.height,
                              width: (1 - area.left - area.right) * size.width, height: (1 - area.top - area.bottom) * size.height)
            guard rect.width > 0, rect.height > 0, rect.intersects(image.extent) else { return result }
            return softened.cropped(to: rect.integral.intersection(image.extent)).composited(over: result)
        }
    }

    private static func defaultShot(at time: Double, state: RenderState) -> Shot {
        state.shot(atEdited: state.timeline.editedTime(time) ?? 0)
    }

    /// O quadro montado da gravação: fundo, tela, cursor e câmera, sem a legenda.
    private static func composed(screen: CIImage?, camera: CIImage?, at time: Double, size: CGSize, state: RenderState,
                                 shot: Shot, background: CIImage?, orbTime: Double, maximumQuality: Bool) -> CIImage {
        // O recorte da câmera vale em tudo: daqui em diante, ela é só a parte escolhida, e o rosto é procurado dentro dela.
        let crop = state.cameraStyle.crop
        let camera = camera.map { cropped($0, crop) }
        // O rosto para uma área que a câmera preenche: a folga dele depende do pedaço da câmera que ela mostra.
        func face(in area: CGSize) -> CGPoint? {
            guard state.cameraStyle.followFace, !state.presenterSpans.contains(where: { $0.contains(orbTime) }), let path = state.face, let camera else { return nil }
            return inCrop(path.center(at: time, window: FacePath.window(showing: area, of: camera.extent.size, crop: crop),
                                     locked: state.cameraStyle.centersFace), crop)
        }
        let scene = state.scene(size, shot)
        let layout = scene.layout
        // Só a câmera (gravação de rosto): ela ocupa o lugar da tela; zoom e cursor seguem a tela e saem junto.
        let cameraFills = shot == .camera && camera != nil
        // Dividido: fundo e molduras parados; o zoom acontece dentro da metade da tela.
        let split = scene.cameraMask != nil
        // Recortada numa área (dividido, ou 9:16 que preenche): a moldura fica parada e a tela desliza dentro dela.
        let cropped = layout.isCropped
        let pose = cameraFills ? CameraPose(scale: 1, x: 0.5, y: 0.5) : state.camera.pose(at: time)
        let view = layout.camera(pose)
        // A cena no começo e no fim do obturador, para o desfoque de movimento do zoom e do cursor.
        let half = MotionBlur.shutter / 2
        let shutter = (layout.camera(state.camera.pose(at: time - half)), layout.camera(state.camera.pose(at: time + half)))
        let frameView = cropped ? .identity : view

        // Paralaxe: o fundo amplia só 1/8 do zoom, como se estivesse longe atrás da tela.
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let focus = center.applying(frameView.inverted())
        let depth = 0.125, far = 1 + (max(split ? 1 : pose.scale, 1) - 1) * depth
        let parallax = CGAffineTransform(translationX: -(center.x + (focus.x - center.x) * depth),
                                         y: -(center.y + (focus.y - center.y) * depth))
            .concatenating(CGAffineTransform(scaleX: far, y: far))
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y))
        // Onde a tela não cobre (o espaçamento, as faixas de outra proporção, o lugar do papel de parede) aparece o fundo
        // escolhido, com o desfoque dele: a pessoa controla tudo no painel Cena.
        // Coberto pela tela, o quadro do vídeo de fundo não é desfocado à toa.
        let shown = state.showsBackground(layout, cameraFills: cameraFills)
        let back = (shown ? background : nil).map { BackgroundPresets.videoFrame($0, blur: state.frame.renderedBlur, size: size) }
            ?? scene.background
        var image = scene.shadow.transformed(by: frameView).composited(over: back.transformed(by: parallax))
        if cameraFills, let camera {
            // Só eu no vertical: a câmera larga num quadro estreito sobra dos lados, e o corte vai atrás do rosto.
            let vertical = layout.output.height > layout.output.width
            let size = vertical ? state.cameraStyle.soloSize : 1
            if size < 1, camera.extent.width > 0, camera.extent.height > 0 {
                // O plano é trocado por dissolver de quadro inteiro (`Compositor`): o preto entra com o progresso dele.
                let area = soloRect(size: size, camera: camera.extent.size, in: layout.screen).size
                return smaller(camera, size: size, in: layout, mirror: state.cameraStyle.mirror, focus: face(in: area))
            }
            image = place(camera, filling: layout.screen, over: image, mask: scene.mask.transformed(by: view), view: view,
                          mirror: state.cameraStyle.mirror, focus: vertical ? face(in: layout.screen.size) : nil)
            return image
        }
        if let screen, screen.extent.width > 0 {
            // O recorte tira os lados da tela gravada antes de ela entrar no quadro (a origem é embaixo).
            let crop = layout.crop, whole = screen.extent
            let shown = CGRect(x: whole.minX + crop.left * whole.width, y: whole.minY + crop.bottom * whole.height,
                               width: whole.width * (1 - crop.left - crop.right), height: whole.height * (1 - crop.top - crop.bottom))
            let fit = CGAffineTransform(translationX: -shown.minX, y: -shown.minY)
                .concatenating(CGAffineTransform(scaleX: layout.screen.width / shown.width, y: layout.screen.height / shown.height))
                .concatenating(CGAffineTransform(translationX: layout.screen.minX, y: layout.screen.minY))
            // Encaixada na área: a moldura é a tela, que cresce com o zoom e é cortada pela área (sem invadir a câmera).
            let mask = scene.fitMask.map {
                $0.transformed(by: view).applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: scene.mask])
            } ?? scene.mask.transformed(by: frameView)
            // Borda estendida antes de escalar: senão o último pixel se mistura com o transparente de fora e o fundo vaza.
            var content = MotionBlur.camera(Self.solid(screen).cropped(to: shown).clampedToExtent(), fit: fit, view: view,
                                            from: shutter.0, to: shutter.1, size: size, unit: layout.unit,
                                            maximumQuality: maximumQuality && state.info.kind != .camera)
            // Recortada: o cursor vai junto com a tela, para o recorte da área também cortá-lo.
            if cropped {
                content = cursor(over: content, at: time, layout: layout, view: view, shutter: shutter, scale: pose.scale, state: state)
            }
            // Por cima do que já há, e não no lugar: numa gravação sem o papel de parede, onde ele estaria aparece o
            // fundo do Foca. Com a tela opaca dá o mesmo resultado de antes.
            let masked = content.applyingFilter("CIBlendWithAlphaMask", parameters: [
                kCIInputBackgroundImageKey: CIImage.empty(),
                kCIInputMaskImageKey: mask,
            ])
            if scene.windowShadow > 0 { image = windowShadow(of: masked, width: layout.output.width, strength: scene.windowShadow).composited(over: image) }
            image = masked.composited(over: image)
        }
        if !cropped { image = cursor(over: image, at: time, layout: layout, view: view, shutter: shutter, scale: pose.scale, state: state) }
        if shot == .orb, split, let area = layout.cameraArea {
            image = place(orbIn: area, fraction: 0.75, over: image, time: orbTime, state: state)
        } else if split, let camera, let mask = scene.cameraMask, let area = layout.cameraArea {
            image = place(camera, filling: area, over: image, mask: mask, view: .identity, mirror: state.cameraStyle.mirror)
        } else if shot == .orb || shot == .bubble && camera != nil {
            image = bubble(shot == .orb ? nil : camera, over: image, scene: scene, zoom: pose.scale, dodge: state.bubble.dodge(at: time),
                           style: state.cameraStyle, time: orbTime, voice: state.orbVoice, face: face(in: scene.bubbleImage.size))
        }
        return image
    }

    /// O orbe no meio de `area`, com `fraction` do lado menor dela.
    private static func place(orbIn area: CGRect, fraction: Double, over image: CIImage, time: Double, state: RenderState) -> CIImage {
        let d = min(area.width, area.height) * fraction
        return orb(d, colors: state.cameraStyle.auraColors, time: time, voice: state.orbVoice)
            .transformed(by: CGAffineTransform(translationX: area.midX - d / 2, y: area.midY - d / 2)).composited(over: image)
    }

    /// O orbe com a voz de `time`, no tempo do vídeo editado (`RenderState.orbVoice`): a fala acumulada acelera o líquido; a voz de agora acende o brilho.
    private static func orb(_ d: Double, colors: [String], time: Double, voice: VoicePulse?) -> CIImage {
        // A fala acumulada sai do quanto o líquido andou além do ritmo calado (`VoicePulse.travel`).
        let spoken = (VoicePulse.travel(voice, at: time) - VoicePulse.calm * time) / VoicePulse.stir
        return AudioOrb.image(size: d, colors: colors, time: time, voice: voice?.level(at: time) ?? 0, spoken: spoken)
    }

    /// Onde fica o meio da câmera ampliada (`half`: metade do tamanho dela) para `focus` cair no meio de `area`, sem
    /// deixar a área descoberta. Espelhada, a esquerda da câmera vai para a direita.
    static func cameraCenter(focus: CGPoint, in area: CGRect, half: CGSize, mirror: Bool) -> CGPoint {
        let x = mirror ? 1 - focus.x : focus.x, y = 1 - focus.y  // a imagem tem a origem embaixo
        let cx = area.midX - (x - 0.5) * 2 * half.width, cy = area.midY - (y - 0.5) * 2 * half.height
        return CGPoint(x: min(max(cx, area.maxX - half.width), area.minX + half.width),
                       y: min(max(cy, area.maxY - half.height), area.minY + half.height))
    }

    /// A sombra de uma janela gravada, tirada do alfa do quadro: segue os cantos arredondados dela. Feita em 1/4 do
    /// tamanho: é toda desfocada, e assim custa pouco a cada quadro.
    static func windowShadow(of content: CIImage, width: Double, strength: Double) -> CIImage {
        let quarter = 0.25
        return SceneAssets.screenShadow(of: content.transformed(by: CGAffineTransform(scaleX: quarter, y: quarter)),
                                        width: width * quarter, strength: strength)
            .transformed(by: CGAffineTransform(scaleX: 1 / quarter, y: 1 / quarter))
    }

    /// A legenda por cima de tudo, fora do zoom: a do microfone embaixo; no dividido vertical, na emenda entre tela e
    /// câmera (em cima ou embaixo); só com a câmera, no terço de baixo. A do som da tela, em itálico, no lado oposto (ver `placedCaption`). `time` é da gravação, como os tempos das palavras do karaokê.
    private static func caption(_ line: Caption, at time: Double, over image: CIImage, layout: RenderLayout, captions: Captions,
                                shot: Shot, state: RenderState) -> CIImage {
        let (label, frame) = placedCaption(line, at: time, layout: layout, captions: captions, shot: shot, state: state)
        return label.transformed(by: CGAffineTransform(translationX: frame.minX, y: frame.minY)).composited(over: image)
    }

    /// A pilha de pílulas das teclas por cima de tudo: a mais nova no canto da grade 3x3 escolhido e as outras se afastando da
    /// borda (para cima, e para baixo nas posições de cima). Se a pilha cai sobre uma legenda, sai da frente dela inteira.
    // shortcut: a pilha pode ficar sobre a bolha da câmera quando os dois estão no mesmo canto; desviar dela se incomodar.
    // shortcut: a pilha que cresce até uma legenda pula para o outro lado dela de uma vez; animar se incomodar.
    private static func keystrokes(over image: CIImage, at time: Double, edited: Double, size: CGSize, state: RenderState, shot: Shot,
                                   sample: Bool) -> CIImage {
        let style = state.keystrokeStyle
        guard style.visible else { return image }
        let pills = state.keystrokes.preview(at: time, sample: sample, style: style)
        guard !pills.isEmpty else { return image }
        let vertical = size.height > size.width
        let unit = min(size.width, size.height) / 1080
        let fontSize = 32 * unit * (vertical ? 1.3 : 1)
            * min(max(style.size, KeystrokeStyle.sizes.lowerBound), KeystrokeStyle.sizes.upperBound)
        let labels = pills.map { state.keystrokeImages.image($0.text, bezelColor: style.bezelColor, textColor: style.textColor, fontSize: fontSize) }
        let pad = KeystrokePill.padding(fontSize: fontSize)
        let widths = labels.map { $0.pill.extent.width - 2 * pad }
        let h = labels[0].pill.extent.height - 2 * pad
        // No vertical, a margem de baixo e a de cima deixam livre a interface do TikTok e do Reels.
        let top = [.topLeft, .topCenter, .topRight].contains(style.position)
        let bottom = [.bottomLeft, .bottomCenter, .bottomRight].contains(style.position)
        let edge = min(max(style.edgeDistance, KeystrokeStyle.edgeDistances.lowerBound), KeystrokeStyle.edgeDistances.upperBound)
        let marginX = size.width * (vertical ? 0.06 : 0.04) * edge
        let marginY = size.height * (vertical ? (bottom ? 0.18 : 0.12) : 0.06) * edge
        let xs: [Double] = widths.map { w in
            switch style.position {
            case .topLeft, .middleLeft, .bottomLeft: marginX
            case .topRight, .middleRight, .bottomRight: size.width - marginX - w
            default: (size.width - w) / 2
            }
        }
        let step = h + 8 * unit  // de uma pílula à seguinte da pilha
        // A mais velha sempre em cima: embaixo e no meio as antigas sobem; no topo, sem espaço para subir, as novas descem.
        let offsets = top ? KeystrokeTrack.slotsBelowTop(pills).map { -$0 * step } : pills.map { $0.position * step }
        let spread = offsets.map(abs).max() ?? 0
        func rects(_ y: Double) -> [CGRect] {
            pills.indices.map { CGRect(x: xs[$0], y: y + offsets[$0], width: widths[$0], height: h) }
        }
        var y: Double = top ? size.height - marginY - h : bottom ? marginY : (size.height - h) / 2
        if top || bottom {
            let gap = 12 * unit
            for (_, caption) in captionFrames(at: edited, size: size, state: state, shot: shot) {
                let stack = rects(y).reduce(CGRect.null) { $0.union($1) }
                guard stack.intersects(caption) else { continue }
                y += top ? caption.minY - gap - stack.maxY : caption.maxY + gap - stack.minY
            }
        }
        y = min(max(y, top ? spread : 0), size.height - h - (top ? 0 : spread))
        var result = image
        for (index, rect) in rects(y).enumerated().reversed() {  // a mais nova por cima
            let move = CGAffineTransform(translationX: rect.minX.rounded() - pad, y: rect.minY.rounded() - pad)
            var pill = labels[index].pill.transformed(by: move)
            // Vidro fosco: o quadro embaixo desfocado, só no pedaço da pílula (clampedToExtent: a borda do vídeo não escurece o desfoque).
            let mask = labels[index].mask.transformed(by: move)
            var glass = result.clampedToExtent().applyingGaussianBlur(sigma: 14 * unit).cropped(to: mask.extent)
                .applyingFilter("CISourceInCompositing", parameters: ["inputBackgroundImage": mask])
            let opacity = pills[index].opacity
            if opacity < 1 {
                let fade = ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: opacity)]
                pill = pill.applyingFilter("CIColorMatrix", parameters: fade)
                glass = glass.applyingFilter("CIColorMatrix", parameters: fade)
            }
            result = pill.composited(over: glass.composited(over: result))
        }
        return result
    }

    /// A imagem da frase e onde ela fica (pixels de saída, origem embaixo): onde a pessoa arrastou, ou o lugar
    /// padrão do formato. Sempre inteira dentro do vídeo.
    private static func placedCaption(_ line: Caption, at time: Double, layout: RenderLayout, captions: Captions,
                                      shot: Shot, state: RenderState, highlighted: Bool = true) -> (CIImage, CGRect) {
        let output = layout.output
        let vertical = output.height > output.width
        // No vertical o vídeo é visto no celular: letra 30% maior e linha mais estreita (os botões do TikTok e do Reels
        // ficam na direita).
        let fontSize = 44 * layout.unit * captions.size * (vertical ? 1.3 : 1)
        let system = line.source == .system
        let label = state.captionImages.image(line.text, fontSize: fontSize, maxWidth: output.width * (vertical ? 0.76 : 0.84),
                                              highlight: captions.karaoke && highlighted ? line.spokenRange(at: time) : nil,
                                              style: captions, italic: system)
        let size = label.extent.size
        let center: CGPoint = if let position = system ? captions.systemPosition : captions.position {
            CGPoint(x: position.x * output.width, y: (1 - position.y) * output.height)
        } else if system, vertical, layout.cameraArea != nil, state.frame.cameraOnTop {
            CGPoint(x: output.width / 2, y: output.height * 0.26 + size.height / 2)  // embaixo, onde o vertical sem câmera põe a do microfone
        } else if system {
            // Com a câmera embaixo no dividido, também em cima: longe dela e da legenda do microfone na emenda.
            // Em cima: no vertical, abaixo da faixa de cima da interface do TikTok.
            CGPoint(x: output.width / 2, y: output.height * (1 - (vertical ? 0.12 : 0.07)) - size.height / 2)
        } else if let area = layout.cameraArea, vertical {
            CGPoint(x: output.width / 2, y: state.frame.cameraOnTop ? area.minY : area.maxY)  // na emenda com a tela
        } else if vertical {
            CGPoint(x: output.width / 2, y: output.height * 0.26 + size.height / 2)  // o pé logo acima do texto e da música
        } else {
            CGPoint(x: output.width / 2, y: output.height * (shot == .camera ? 0.16 : 0.07) + size.height / 2)
        }
        let x = min(max(center.x - size.width / 2, 0), output.width - size.width)
        let y = min(max(center.y - size.height / 2, 0), output.height - size.height)
        return (label, CGRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height))
    }

    /// Onde cada frase no ar em `time` (tempo editado) aparece num vídeo de `size`, para o editor poder arrastá-la.
    /// Vazio sem legenda no ar. `shot`: o plano no tempo editado (ver `image`).
    static func captionFrames(at time: Double, size: CGSize, state: RenderState,
                              shot: Shot? = nil) -> [(source: Edits.Source, frame: CGRect)] {
        guard let captions = state.captions, captions.visible else { return [] }
        let shot = shot ?? state.shot(atEdited: time)
        let layout = state.layout(size, shot)
        // Sem o destaque da palavra: o tamanho é o mesmo, e a legenda inteira sai do cache em vez de ser desenhada na
        // thread principal a cada palavra.
        return captions.lines(at: time).map { line in
            (line.source == .system ? .system : .microphone,
             placedCaption(line, at: time, layout: layout, captions: captions, shot: shot, state: state, highlighted: false).1)
        }
    }

    /// Onde a câmera (`camera`: o tamanho do quadro dela) fica em `area` no vertical só com ela: sempre na largura da
    /// área e no meio da altura. `size` (0...1) vai da câmera inteira (16:9 na largura) até a altura toda da área; a
    /// altura é a escala da câmera, então os dois jeitos de interpolar são o mesmo.
    static func soloRect(size: Double, camera: CGSize, in area: CGRect) -> CGRect {
        let small = area.width * camera.height / camera.width
        let height = (small + (max(area.height, small) - small) * min(max(size, 0), 1)).rounded()
        return CGRect(x: area.minX, y: (area.midY - height / 2).rounded(), width: area.width, height: height)
    }

    /// A câmera menor que o quadro (`size` < 1): na largura da área, com cantos levemente arredondados, sobre preto liso.
    /// O arredondamento nasce com o preto: sem ele a 1, a câmera cobre o quadro e as quinas seriam buracos.
    private static func smaller(_ camera: CIImage, size: Double, in layout: RenderLayout, mirror: Bool, focus: CGPoint?) -> CIImage {
        let rect = soloRect(size: size, camera: camera.extent.size, in: layout.screen)
        let corners = CIFilter(name: "CIRoundedRectangleGenerator", parameters: [
            "inputExtent": CIVector(cgRect: rect), "inputRadius": rect.height * 0.05 * (1 - size), "inputColor": CIColor.white,
        ])!.outputImage!
        return filled(camera, in: rect, mirror: mirror, focus: focus).applyingFilter("CIBlendWithAlphaMask", parameters: [
            kCIInputBackgroundImageKey: CIImage(color: .black), kCIInputMaskImageKey: corners,
        ]).cropped(to: CGRect(origin: .zero, size: layout.output))
    }

    /// A câmera sem fim (borda estendida) ampliada para preencher `area` pelo meio do quadro, espelhada como na bolha;
    /// quem chama corta ou mascara o excesso.
    /// `focus`: o ponto da câmera (0...1, origem em cima) que vai para o meio da área, até onde a câmera ainda cobre
    /// a área inteira; sem ele, o meio da câmera.
    private static func filled(_ camera: CIImage, in area: CGRect, mirror: Bool, focus: CGPoint? = nil) -> CIImage {
        let fill = max(area.width / camera.extent.width, area.height / camera.extent.height)
        let half = CGSize(width: camera.extent.width * fill / 2, height: camera.extent.height * fill / 2)
        let center = cameraCenter(focus: focus ?? CGPoint(x: 0.5, y: 0.5), in: area, half: half, mirror: mirror)
        return camera.clampedToExtent().transformed(by: CGAffineTransform(translationX: -camera.extent.midX, y: -camera.extent.midY)
            .concatenating(CGAffineTransform(scaleX: mirror ? -fill : fill, y: fill))
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y)))
    }

    /// A câmera preenchendo `area` (ver `filled`), com `mask` recortando o excesso.
    private static func place(_ camera: CIImage, filling area: CGRect, over image: CIImage, mask: CIImage,
                              view: CGAffineTransform, mirror: Bool, focus: CGPoint? = nil) -> CIImage {
        guard camera.extent.width > 0, camera.extent.height > 0 else { return image }
        return filled(camera, in: area, mirror: mirror, focus: focus).transformed(by: view)
            .applyingFilter("CIBlendWithAlphaMask", parameters: [kCIInputBackgroundImageKey: image, kCIInputMaskImageKey: mask])
    }

    /// A tela gravada com o alfa do que é quase opaco levado a opaco. O HEVC com transparência guarda a janela como 254/255
    /// (alfa com perda), e somado em luz linear esse 0,4% de um fundo claro clareava o cinza escuro de uma janela a ponto
    /// de o fundo aparecer através dela. Acima de `solidFrom` vira 1; abaixo (bordas e cantos da janela) quase não muda.
    static let solidFrom = 0.97

    static func solid(_ screen: CIImage) -> CIImage {
        screen.unpremultiplyingAlpha()
            .applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1 / solidFrom)])
            .applyingFilter("CIColorClamp")
            .premultiplyingAlpha()
    }

    /// `shutter`: a transformação da cena no começo e no fim do obturador (`MotionBlur`).
    private static func cursor(over image: CIImage, at time: Double, layout: RenderLayout, view: CGAffineTransform,
                               shutter: (CGAffineTransform, CGAffineTransform), scale: Double, state: RenderState) -> CIImage {
        let style = state.cursorStyle
        guard !state.cursor.isEmpty else { return image }
        var image = image
        let track = state.cursor
        let duration = state.click?.duration ?? ClickEffect.duration(style.clickStyle)
        for (click, progress) in style.clickEffect ? track.ripples(at: time, duration: duration) : [] {
            // Começa no instante do clique, onde a ponta do cursor desenhado estava nele, e fica ali: suavizado, o cursor
            // chega ao clique real depois, e o efeito lá aparecia antes dele. Sem cursor à vista, no lugar exato do clique.
            let drawn = track.state(at: click.down)
            let at = style.visible && drawn.opacity > 0.01 ? (x: drawn.x, y: drawn.y) : (x: click.x, y: click.y)
            let center = layout.scenePoint(x: at.x, y: at.y).applying(view), unit = layout.unit * max(scale, 1) * style.clickSize
            if let animation = state.click {  // o pacote vale no lugar do desenhado
                if let frame = animation.frame(at: progress * duration) {
                    image = animation.draw(frame, over: image, at: center, unit: unit, color: CIColor(hex: style.clickColor))
                }
            } else {
                image = clickEffect(over: image, at: center, progress: progress, style: style, unit: unit)
            }
        }
        guard style.visible else { return image }
        // Pixels de saída por ponto da tela gravada, com o zoom atual.
        let pointScale = state.info.pixelsPerPoint * layout.screen.width / max(layout.sourceSize.width, 1) * max(scale, 1)
        let sprite = CursorSprite.choose(track.shape(at: time), recorded: state.sprites, style: style.shape, pack: state.pack)
        let height = sprite.height * pointScale * style.size

        let now = track.state(at: time)
        guard now.opacity > 0.01 else { return image }
        let point = layout.scenePoint(x: now.x, y: now.y).applying(view)
        // A imagem tem a ponta na origem: girar antes de mover inclina em volta dela.
        var arrow = sprite.image(height: height * track.pressScale(at: time))
            .transformed(by: CGAffineTransform(rotationAngle: style.tilts ? track.tilt(at: time) : 0)
                .concatenating(CGAffineTransform(translationX: point.x, y: point.y)))
        // O rastro é o caminho da ponta na saída: o do mouse somado ao da câmera.
        let half = MotionBlur.shutter / 2
        let (a, b) = (track.state(at: time - half), track.state(at: time + half))
        let from = layout.scenePoint(x: a.x, y: a.y).applying(shutter.0), to = layout.scenePoint(x: b.x, y: b.y).applying(shutter.1)
        arrow = MotionBlur.streak(arrow, by: CGVector(dx: to.x - from.x, dy: to.y - from.y), unit: layout.unit)
        if now.opacity < 0.99 {
            arrow = arrow.applyingFilter("CIColorMatrix", parameters: [
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: now.opacity),
            ])
        }
        return arrow.composited(over: image)
    }

    /// O efeito de clique (`ClickEffect`) no lugar exato do clique, não no cursor suavizado, que pode estar atrasado; por isso
    /// aparece também com o cursor escondido. `unit` já vem multiplicado pelo zoom, para o efeito crescer junto com a tela.
    private static func clickEffect(over image: CIImage, at center: CGPoint, progress: Double, style: CursorStyle,
                                    unit: Double) -> CIImage {
        let color = CIColor(hex: style.clickColor) ?? CIColor(hex: CursorStyle.gray)!
        func disk(_ r: Double, _ gray: Double = 1) -> CIImage {  // `gray`: escurece a cor, para a borda do disco
            CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: center.x, y: center.y),
                "inputRadius0": max(r - 1, 0), "inputRadius1": r,
                "inputColor0": CIColor(red: color.red * gray, green: color.green * gray, blue: color.blue * gray),
                "inputColor1": CIColor(red: color.red * gray, green: color.green * gray, blue: color.blue * gray, alpha: 0),
            ])!.outputImage!.cropped(to: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))
        }
        var image = image
        for (mark, alpha) in ClickEffect.marks(style.clickStyle, progress: progress) where alpha > 0.005 {
            let drawn: CIImage
            switch mark {
            case .ring(let radius, let width):
                guard radius * unit > width * unit else { continue }
                drawn = disk(radius * unit).applyingFilter("CISourceOutCompositing",
                                                          parameters: [kCIInputBackgroundImageKey: disk((radius - width) * unit)])
            case .disk(let radius):
                guard radius * unit > 1 else { continue }
                // Borda fina escura (a cor a 50%) e miolo na cor.
                drawn = disk(radius * unit - 1.5 * unit).composited(over: disk(radius * unit, 0.5))
            case .spoke(let angle, let from, let to, let width):
                let rect = CGRect(x: center.x + from * unit, y: center.y - width * unit / 2, width: (to - from) * unit, height: width * unit)
                drawn = CIFilter(name: "CIRoundedRectangleGenerator", parameters: [
                    "inputExtent": CIVector(cgRect: rect), "inputRadius": width * unit / 2, "inputColor": CIColor(red: color.red, green: color.green, blue: color.blue),
                ])!.outputImage!.transformed(by: CGAffineTransform(translationX: -center.x, y: -center.y)
                    .concatenating(CGAffineTransform(rotationAngle: angle))
                    .concatenating(CGAffineTransform(translationX: center.x, y: center.y)))
            }
            image = drawn.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: alpha)])
                .composited(over: image)
        }
        return image
    }

    /// A parte da câmera que o recorte deixa (`CameraStyle.crop`, frações de cada lado com a origem em cima); sem recorte, ela toda.
    static func cropped(_ camera: CIImage, _ crop: Sides) -> CIImage {
        guard !crop.isZero else { return camera }
        let e = camera.extent
        return camera.cropped(to: CGRect(x: e.minX + crop.left * e.width, y: e.minY + crop.bottom * e.height,
                                         width: e.width * (1 - crop.left - crop.right), height: e.height * (1 - crop.top - crop.bottom)))
    }

    /// Um ponto da câmera inteira (0...1, origem em cima) na parte recortada; passa de 0...1 fora dela, e `cameraCenter`
    /// prende o corte dentro do recorte.
    static func inCrop(_ point: CGPoint, _ crop: Sides) -> CGPoint {
        CGPoint(x: (point.x - crop.left) / (1 - crop.left - crop.right), y: (point.y - crop.top) / (1 - crop.top - crop.bottom))
    }

    /// `camera` nil: o orbe no lugar da bolha, com `time` e `voice` do vídeo editado. `face`: o rosto na câmera recortada, quando a bolha vai atrás dele.
    private static func bubble(_ camera: CIImage?, over image: CIImage, scene: SceneAssets, zoom: Double,
                               dodge: Double, style: CameraStyle, time: Double, voice: VoicePulse?, face: CGPoint?) -> CIImage {
        let box = scene.bubbleSize
        let rect = scene.layout.bubbleRect(style: style, zoom: zoom, dodge: dodge)
        let shrink = rect.width / max(box.width, 1)
        let place = CGAffineTransform(scaleX: shrink, y: shrink).concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY))
        guard box.width > 1, box.height > 1 else { return image }
        guard let camera else {
            let ball = orb(min(box.width, box.height), colors: style.auraColors, time: time, voice: voice)
            return ball.composited(over: scene.bubbleShadow).transformed(by: place).composited(over: image)
        }
        guard camera.extent.width > 0, camera.extent.height > 0 else { return image }
        // Preenche a bolha com o quadro da câmera, espelhado como num espelho de verdade: pelo meio, ou atrás do rosto. Na
        // aparência Esfumada, a beira esticada (`filled`) cobre o que sobra até a borda.
        let shown = filled(camera, in: scene.bubbleImage, mirror: style.mirror, focus: face)
            .cropped(to: CGRect(origin: .zero, size: box))
            .applyingFilter("CIBlendWithAlphaMask", parameters: [
                kCIInputBackgroundImageKey: CIImage.empty(),
                kCIInputMaskImageKey: scene.bubbleMask,
            ])
        // Encolhe para 0,8 no zoom 2x, como no Screen Studio, para não tampar o que foi ampliado.
        return shown.composited(over: scene.bubbleShadow).transformed(by: place).composited(over: image)
    }
}
