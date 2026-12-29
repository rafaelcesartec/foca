import AppKit
import AVFoundation
import CoreImage
import Foundation
import ImageIO
import Testing
import jxl
@testable import Foca

// MARK: - Layout

@Test func tamanhoDeSaidaSegueProporcaoEResolucao() {
    let source = CGSize(width: 2560, height: 1600)
    #expect(RenderLayout.outputSize(resolution: 1080, aspect: .auto, original: source) == CGSize(width: 1728, height: 1080))
    #expect(RenderLayout.outputSize(resolution: 1080, aspect: .vertical, original: source) == CGSize(width: 1080, height: 1920))
    let odd = RenderLayout.outputSize(resolution: 720, aspect: .auto, original: CGSize(width: 1001, height: 700))
    #expect(Int(odd.width) % 2 == 0 && Int(odd.height) % 2 == 0)
}

@Test func tamanhoDeSaidaMantemOsPixelsDaTelaNoLadoQueEncosta() {
    let mac = CGSize(width: 2940, height: 1912)  // 1,538: mais alta que 16:9
    func size(_ aspect: FrameStyle.Aspect, _ resolution: Int = 1080, _ original: CGSize = mac) -> CGSize {
        RenderLayout.outputSize(resolution: resolution, aspect: aspect, original: original)
    }
    #expect(size(.auto) == CGSize(width: 1660, height: 1080))
    #expect(size(.wide) == CGSize(width: 1920, height: 1080))      // a tela encosta na altura: 1080 como no Automático
    #expect(size(.square) == CGSize(width: 1660, height: 1660))    // encosta na largura: 1660 como no Automático
    #expect(size(.portrait) == CGSize(width: 1660, height: 2076))
    #expect(size(.vertical) == CGSize(width: 1080, height: 1920))  // o 9:16 não muda: o lado menor é a resolução
    #expect(size(.wide, 1080, CGSize(width: 1920, height: 1080)) == size(.auto, 1080, CGSize(width: 1920, height: 1080)))
    // O lado menor nunca passa de 2160 (a maior resolução da exportação), e as dimensões seguem pares.
    for aspect in FrameStyle.Aspect.allCases {
        for resolution in [720, 1440, 2160] {
            let output = size(aspect, resolution, CGSize(width: 3440, height: 1440))
            #expect(min(output.width, output.height) <= 2160 && Int(output.width) % 2 == 0 && Int(output.height) % 2 == 0)
        }
    }
    #expect(size(.square, 2160) == CGSize(width: 2160, height: 2160))
}

@Test func quadradoERetratoEncaixamATelaInteiraEDeixamOFundoNasFaixas() {
    let source = CGSize(width: 2940, height: 1912)
    for aspect in [FrameStyle.Aspect.auto, .wide, .square, .portrait] {
        let output = RenderLayout.outputSize(resolution: 1080, aspect: aspect, original: source)
        var style = FrameStyle()
        style.aspect = aspect
        style.spacing = Sides()
        let layout = RenderLayout(output: output, source: source, style: style)
        let all = CGRect(origin: .zero, size: output)
        #expect(all.contains(layout.screen) && layout.viewport == all && layout.cameraArea == nil)  // inteira, sem cortar
        #expect(abs(layout.screen.midX - all.midX) <= 1 && abs(layout.screen.midY - all.midY) <= 1)
        // Sem deformar: a tela guarda a proporção da gravação (até 2 px de arredondamento).
        #expect(abs(layout.screen.width / layout.screen.height - source.width / source.height) < 0.01)
        // Só o Automático não tem faixas.
        #expect((layout.screen.size == output) == (aspect == .auto))
    }
}

@Test func originalDaJanelaEOTamanhoDoMonitorEGravacaoAntigaSegueNaJanela() throws {
    var info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [], kind: .window)
    #expect(info.originalSize == CGSize(width: 1000, height: 1000))  // sem o monitor guardado: o tamanho da janela
    let old = try JSONDecoder().decode(RecordingInfo.self, from: JSONEncoder().encode(info))
    #expect(old.displayPixelWidth == nil && old.originalSize == info.originalSize)
    info.displayPixelWidth = 3840
    info.displayPixelHeight = 2160
    #expect(info.originalSize == CGSize(width: 3840, height: 2160))
    let output = RenderLayout.outputSize(resolution: 1080, aspect: .auto, original: info.originalSize)
    #expect(output == CGSize(width: 1920, height: 1080))
    // A janela quadrada entra encaixada no meio, com a margem, e o resto do quadro é o fundo.
    var style = FrameStyle()
    style.spacing = FrameStyle.spacing(fromLegacy: 0.1, aspect: .auto)  // a margem de antes: 108 px em cada lado
    let layout = RenderLayout(output: output, source: CGSize(width: 1000, height: 1000), style: style)
    #expect(abs(layout.screen.width - 864) <= 2 && abs(layout.screen.height - 864) <= 2)
    #expect(abs(layout.screen.midX - 960) <= 1 && layout.screen.minX > 0 && layout.screen.minY > 0)
}

@Test func telaEncaixaNaMargemSemDistorcer() {
    var style = FrameStyle()
    style.spacing = FrameStyle.spacing(fromLegacy: 0.1, aspect: .auto)
    let layout = RenderLayout(output: CGSize(width: 1920, height: 1080), source: CGSize(width: 2560, height: 1600), style: style)
    let pad = 108.0
    #expect(abs(layout.screen.height - (1080 - 2 * pad)) <= 1)        // a altura é o lado que limita
    #expect(abs(layout.screen.width / layout.screen.height - 1.6) < 0.01)
    #expect(abs(layout.screen.midX - 960) <= 1 && abs(layout.screen.midY - 540) <= 1)
    #expect(layout.cornerRadius > 0)

    style.spacing = Sides()
    let full = RenderLayout(output: CGSize(width: 1728, height: 1080), source: CGSize(width: 2560, height: 1600), style: style)
    #expect(full.screen == CGRect(x: 0, y: 0, width: 1728, height: 1080))
    #expect(full.cornerRadius == 0)
}

@Test func cameraSemZoomEhIdentidade() {
    let layout = RenderLayout(output: CGSize(width: 1920, height: 1080), source: CGSize(width: 2560, height: 1600), style: FrameStyle())
    #expect(layout.camera(CameraPose(scale: 1, x: 0.1, y: 0.9)) == .identity)
}

// MARK: - Câmera

private let sampleLayout = RenderLayout(output: CGSize(width: 1728, height: 1080), source: CGSize(width: 2560, height: 1600),
                                        style: FrameStyle())

private func path(_ zoom: [ZoomSegment], cursor: CursorTrack? = nil, duration: Double = 12) -> CameraPath {
    CameraPath(zoom: zoom, cursor: cursor, duration: duration, viewRatio: sampleLayout.viewRatio)
}

@Test func desfoqueDeMovimentoSoComRastroAcimaDoLimiarEAteOTeto() {
    let unit = sampleLayout.unit
    #expect(MotionBlur.length(0, unit: unit) == 0)
    #expect(MotionBlur.length(MotionBlur.threshold * unit, unit: unit) == 0)  // quase parado: nítido
    #expect(abs(MotionBlur.length(MotionBlur.threshold * unit + 4, unit: unit) - 4) < 1e-9)  // cresce sem salto a partir do limiar
    #expect(MotionBlur.length(10_000, unit: unit) == MotionBlur.cap * unit)
    #expect(MotionBlur.length(20, unit: 2) < MotionBlur.length(20, unit: 1))  // na saída maior, o mesmo rastro em pixels é menor
}

@Test func desfoqueDeMovimentoAconteceNoZoomENaoComACameraParada() {
    let camera = path([ZoomSegment(start: 1, end: 6, x: 0.3, y: 0.4, scale: 2)])
    let layout = sampleLayout, half = MotionBlur.shutter / 2
    let image = CIImage(color: .white).cropped(to: CGRect(origin: .zero, size: layout.output))
    func blurred(at t: Double) -> Bool {
        let from = layout.camera(camera.pose(at: t - half)), to = layout.camera(camera.pose(at: t + half))
        let view = layout.camera(camera.pose(at: t))
        let still = image.transformed(by: view).extent
        return MotionBlur.camera(image, fit: .identity, view: view, from: from, to: to, size: layout.output,
                                 unit: layout.unit).extent != still
    }
    #expect(!blurred(at: 0.5))  // antes do zoom: a mesma imagem, sem filtro nenhum
    #expect(!blurred(at: 3.5))  // ampliado e parado
    #expect(blurred(at: 1.15))  // entrando
    // As cópias somam a mesma cor, opaca: nem escurece nem deixa ver o fundo.
    let gray = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6)).cropped(to: CGRect(x: -500, y: -500, width: 3000, height: 2500))
    let t = 1.15, view = layout.camera(camera.pose(at: t))
    let mixed = MotionBlur.camera(gray, fit: .identity, view: view, from: layout.camera(camera.pose(at: t - half)),
                                  to: layout.camera(camera.pose(at: t + half)), size: layout.output, unit: layout.unit)
    func pixel(_ image: CIImage) -> [Float] {
        var rgba = [Float](repeating: 0, count: 4)
        CIContext().render(image, toBitmap: &rgba, rowBytes: 16, bounds: CGRect(x: 1600, y: 100, width: 1, height: 1),
                           format: .RGBAf, colorSpace: nil)
        return rgba
    }
    #expect(zip(pixel(mixed), pixel(gray.transformed(by: view))).allSatisfy { abs($0 - $1) < 0.002 })
    #expect(pixel(mixed)[3] == 1)
    // O cursor parado não ganha rastro; andando rápido, ganha.
    #expect(MotionBlur.streak(image, by: CGVector(dx: 0, dy: 0), unit: layout.unit) === image)
    #expect(MotionBlur.streak(image, by: CGVector(dx: 18, dy: 0), unit: layout.unit) !== image)
}

@Test func lanczosEntraComAAmpliacaoESaiQuandoComecaORastro() {
    let unit = sampleLayout.unit, top = ZoomTuning.scales.lowerBound
    #expect(MotionBlur.lanczosWeight(scale: 1, moved: 0, unit: unit) == 0)
    #expect(MotionBlur.lanczosWeight(scale: 0.6, moved: 0, unit: unit) == 0)  // captura reduzida
    #expect(abs(MotionBlur.lanczosWeight(scale: (1 + top) / 2, moved: 0, unit: unit) - 0.5) < 1e-9)
    #expect(MotionBlur.lanczosWeight(scale: top, moved: 0, unit: unit) == 1)
    #expect(MotionBlur.lanczosWeight(scale: 3, moved: 0, unit: unit) == 1)
    #expect(abs(MotionBlur.lanczosWeight(scale: 3, moved: MotionBlur.threshold * unit / 2, unit: unit) - 0.5) < 1e-9)
    #expect(MotionBlur.lanczosWeight(scale: 3, moved: MotionBlur.threshold * unit, unit: unit) == 0)
}

@Test func lanczosSoMudaABordaAmpliadaNaQualidadeMaxima() {
    let white = CIImage(color: .white).cropped(to: CGRect(x: 100, y: 0, width: 100, height: 100))
    let edge = white.composited(over: CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 200, height: 100))).clampedToExtent()
    let zoom = CGAffineTransform(a: 2, b: 0, c: 0, d: 2, tx: 30, ty: 20)
    func row(_ image: CIImage) -> [Float] {
        var rgba = [Float](repeating: 0, count: 4 * 40)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 16 * 40,
                                    bounds: CGRect(x: 210, y: 120, width: 40, height: 1), format: .RGBAf, colorSpace: nil)
        return rgba
    }
    func sample(_ image: CIImage, fit: CGAffineTransform = .identity, movement: Double = 0, maximum: Bool = true) -> [Float] {
        let to = zoom.concatenating(CGAffineTransform(translationX: movement, y: 0))
        return row(MotionBlur.camera(image, fit: fit, view: zoom, from: zoom, to: to, size: sampleLayout.output,
                                     unit: sampleLayout.unit, maximumQuality: maximum))
    }
    let normal = row(edge.transformed(by: zoom))
    let sharp = sample(edge)
    #expect(sample(edge, maximum: false) == normal)
    #expect(sample(edge, movement: MotionBlur.threshold) == normal)
    #expect(sharp[19 * 4] < 0.5 && sharp[20 * 4] > 0.5)  // a borda continua em x = 230
    #expect(zip(sharp, normal).contains { abs($0 - $1) > 0.01 })
    let middle = sample(edge, movement: MotionBlur.threshold / 2)
    #expect(middle.indices.allSatisfy { abs(middle[$0] - (sharp[$0] + normal[$0]) / 2) < 0.003 })
    for scale in [0.4, 0.5] {  // mesmo a 2×, a tela ainda está reduzida ou em tamanho original
        let fit = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: 100 * (1 - scale), ty: 0)
        #expect(sample(edge, fit: fit) == row(edge.transformed(by: fit.concatenating(zoom))))
    }
    let window = sample(white.composited(over: CIImage(color: .clear)))
    #expect(window[3] == 0 && window.last == 1)
    #expect(stride(from: 0, to: window.count, by: 4).allSatisfy { window[$0] >= 0 && window[$0] <= window[$0 + 3] + 0.001 })
}

@Test func cameraChegaAoAlvoDoZoom() {
    let camera = path([ZoomSegment(start: 1, end: 6, x: 0.5, y: 0.45, scale: 2)])
    let pose = camera.pose(at: 3)
    #expect(abs(pose.scale - 2) < 0.02)
    #expect(abs(pose.x - 0.5) < 0.01 && abs(pose.y - 0.45) < 0.01)
    #expect(camera.pose(at: 0.9).scale == 1)
    #expect(camera.pose(at: 8).scale < 1.02)  // saiu do zoom depois do fim
    #expect(camera.pose(at: 6).scale < 1.2)   // a saída termina perto do `end`
}

@Test func cameraNuncaMostraForaDaTela() {
    let camera = path([ZoomSegment(start: 1, end: 4, x: 0.02, y: 0.98), ZoomSegment(start: 5, end: 9, x: 1, y: 0)])
    let output = CGRect(origin: .zero, size: sampleLayout.output)
    for i in 0...1200 {
        let pose = camera.pose(at: Double(i) / 100)
        let visible = output.applying(sampleLayout.camera(pose).inverted())
        #expect(output.insetBy(dx: -0.5, dy: -0.5).contains(visible))
        // Quando a área visível cabe na tela gravada, fica dentro dela (nunca mostra fundo no zoom).
        if visible.width <= sampleLayout.screen.width, visible.height <= sampleLayout.screen.height {
            #expect(sampleLayout.screen.insetBy(dx: -0.5, dy: -0.5).contains(visible))
        }
    }
}

@Test func cameraEhContinua() {
    let camera = path([ZoomSegment(start: 1, end: 3, x: 0.2, y: 0.2), ZoomSegment(start: 3, end: 6, x: 0.8, y: 0.8)])
    var previous = camera.pose(at: 0)
    for i in 1...(12 * 240) {
        let pose = camera.pose(at: Double(i) / 240)
        #expect(abs(pose.scale - previous.scale) < 0.03)
        #expect(abs(pose.x - previous.x) < 0.01 && abs(pose.y - previous.y) < 0.01)
        previous = pose
    }
}

@Test func cameraDeslizaEntreZoomsEncostados() {
    // Focos longe das bordas: perto delas o limite de "não mostrar fundo no zoom" depende da margem.
    let camera = path([ZoomSegment(start: 1, end: 3, x: 0.35, y: 0.35, scale: 2), ZoomSegment(start: 3, end: 6, x: 0.65, y: 0.65, scale: 2)])
    for i in 0...200 {
        #expect(camera.pose(at: 2 + Double(i) / 100).scale > 1.95)  // não sai do zoom na troca
    }
    let after = camera.pose(at: 4.5)
    #expect(abs(after.x - 0.65) < 0.01 && abs(after.y - 0.65) < 0.01)
}

@Test func zoomVaiEmLinhaRetaAteOFoco() {
    // O segundo zoom saía do foco do anterior (curva), e o de 2x no canto começava preso à borda e depois soltava (zigue-zague).
    let zooms = [ZoomSegment(start: 1, end: 3, x: 0.2, y: 0.8, scale: 1.5), ZoomSegment(start: 5, end: 7, x: 0.95, y: 0.05, scale: 2),
                 ZoomSegment(start: 9, end: 11, x: 0.2, y: 0.8, scale: 1.5)]
    let camera = path(zooms, duration: 13)
    let middle = SIMD2(0.5, 0.5)
    for zoom in zooms {
        let goal = CameraPath.limit(SIMD2(zoom.x, zoom.y), scale: zoom.scale, viewRatio: sampleLayout.viewRatio) - middle
        for t in stride(from: zoom.start, through: zoom.end + 1, by: 0.01) {
            let pose = camera.pose(at: t)
            let center = SIMD2(pose.x, pose.y)
            let off = center - middle
            // Na reta entre o meio e o foco; a folga é o arredondamento do layout em pixels (o desvio antigo era ~0,1).
            #expect(abs(off.x * goal.y - off.y * goal.x) / (goal * goal).sum().squareRoot() < 0.002)
            #expect((off * goal).sum() >= -1e-6)                  // sem passar do meio para o outro lado
            let limited = CameraPath.limit(center, scale: pose.scale, viewRatio: sampleLayout.viewRatio)
            #expect(abs(limited.x - center.x) < 1e-6 && abs(limited.y - center.y) < 1e-6)  // nunca preso à borda
        }
        let held = camera.pose(at: zoom.start + 1.2)
        #expect(abs(held.x - middle.x - goal.x) < 0.01 && abs(held.y - middle.y - goal.y) < 0.01)
    }
}

@Test func zoomPertoSemEncostarVoltaATelaCheiaEEntraEmReta() {
    // Só encostados ficam ligados: 0,3 s de folga já sai do zoom e entra no seguinte em reta, na hora marcada.
    let next = ZoomSegment(start: 3.3, end: 5, x: 0.7, y: 0.3, scale: 2)
    let camera = path([ZoomSegment(start: 1, end: 3, x: 0.3, y: 0.7, scale: 2), next], duration: 7)
    #expect(camera.pose(at: next.start).scale < 1.01)
    let goal = CameraPath.limit(SIMD2(next.x, next.y), scale: 2, viewRatio: sampleLayout.viewRatio) - SIMD2(0.5, 0.5)
    for t in stride(from: next.start, through: next.start + 1, by: 0.01) {
        let pose = camera.pose(at: t)
        let off = SIMD2(pose.x, pose.y) - SIMD2(0.5, 0.5)
        #expect(abs(off.x * goal.y - off.y * goal.x) / (goal * goal).sum().squareRoot() < 0.002)
    }
    #expect(camera.pose(at: next.start + 0.6).scale > 1.8)  // entrou na hora, sem esperar
}

@Test func zoomEmSaidaDeOutraProporcaoChegaAoFoco() {
    // Tela 16:10 numa saída 1:1: a área vista só tem sobra na vertical; o zoom de 1,5x ainda vai para o lado do foco.
    let camera = CameraPath(zoom: [ZoomSegment(start: 1, end: 5, x: 0.2, y: 0.5, scale: 1.5)], cursor: nil, duration: 6,
                            viewRatio: SIMD2(1, 1.6))
    #expect(abs(camera.pose(at: 3).x - 1.0 / 3) < 0.01)
}

@Test func zoomColadoMaiorAndaEAmpliaJunto() {
    // 2x num canto colado a 3x no outro: a câmera não volta à tela cheia e chega ampliando mais.
    let camera = path([ZoomSegment(start: 1, end: 3, x: 0.3, y: 0.3, scale: 2), ZoomSegment(start: 3, end: 6, x: 0.7, y: 0.7, scale: 3)])
    for t in stride(from: 2.5, through: 5, by: 0.01) { #expect(camera.pose(at: t).scale > 1.95) }
    let after = camera.pose(at: 5)
    #expect(abs(after.scale - 3) < 0.02 && abs(after.x - 0.7) < 0.01 && abs(after.y - 0.7) < 0.01)
}

@Test func cameraAcompanhaOTextoDigitado() {
    var segment = ZoomSegment(start: 1, end: 8, x: 0.4, y: 0.5, scale: 2)
    segment.pans = [.init(t: 3, x: 0.6, y: 0.5)]
    let camera = path([segment])
    #expect(abs(camera.pose(at: 2.9).x - 0.4) < 0.01)
    #expect(abs(camera.pose(at: 4.5).x - 0.6) < 0.01)
}

@Test func zoomCurtoAindaAmplia() {
    #expect(path([ZoomSegment(start: 1, end: 1.5, x: 0.5, y: 0.5)]).pose(at: 1.3).scale > 1.3)
}

@Test func cameraSegueOCursorQueSaiDaAreaSegura() {
    let events = [InputEvent(t: 0, x: 0.5, y: 0.5, kind: .move), InputEvent(t: 3, x: 0.75, y: 0.5, kind: .move)]
    var style = CursorStyle()
    style.hideWhenIdle = false
    let cursor = CursorTrack(events: events, duration: 8, style: style)
    let camera = path([ZoomSegment(start: 1, end: 8, x: 0.5, y: 0.5, scale: 2)], cursor: cursor)
    #expect(abs(camera.pose(at: 2.9).x - 0.5) < 0.01)
    let followed = camera.pose(at: 5).x
    #expect(followed > 0.55)                      // andou na direção do cursor
    let half = sampleLayout.viewRatio.x / 4       // meia área visível no zoom 2x
    #expect(0.75 <= followed + half * CameraPath.safeArea + 0.01)  // o cursor voltou à área segura
}

@Test func focoEscolhidoAMaoNaoVaiAtrasDoCursor() {
    // O cursor parado longe (embaixo) puxava para ele o zoom que a pessoa ou o agente apontou para outro lugar.
    let events = [InputEvent(t: 0, x: 0.5, y: 0.95, kind: .move)]
    var style = CursorStyle()
    style.hideWhenIdle = false
    let cursor = CursorTrack(events: events, duration: 8, style: style)
    var zoom = ZoomSegment(start: 1, end: 8, x: 0.5, y: 0.5, scale: 2)
    #expect(path([zoom], cursor: cursor).pose(at: 6).y > 0.55)          // sem foco escolhido: vai atrás do cursor
    zoom.pin(x: 0.3, y: 0.3)
    let pinned = path([zoom], cursor: cursor).pose(at: 6)
    #expect(abs(pinned.x - 0.3) < 0.02 && abs(pinned.y - 0.3) < 0.02)  // fica no ponto escolhido
    #expect(zoom.pans.isEmpty)
    let old = try? JSONDecoder().decode(ZoomSegment.self, from: Data(#"{"start":1,"end":2,"x":0.5,"y":0.5}"#.utf8))
    #expect(old?.pinned == false)  // edits.json de antes: como era
}

// MARK: - Cursor

@Test func ponteiroIndependenteChegaNoCliqueMesmoComArrastoNoMesmoQuadro() {
    let events = [InputEvent(t: 0, x: 0.1, y: -1, kind: .move),
                  InputEvent(t: 1, x: 0.25, y: 0.4, kind: .down, independentPointer: true),
                  InputEvent(t: 1.0002, x: 0.7, y: 0.4, kind: .up),
                  InputEvent(t: 1.4, x: 0.8, y: 0.5, kind: .down, independentPointer: true)]
    let track = CursorTrack(events: events, duration: 2, style: CursorStyle())
    let at = track.state(at: 1)
    #expect(abs(at.x - 0.25) < 0.001 && abs(at.y - 0.4) < 0.001 && at.opacity == 1)
    #expect(abs(track.state(at: 1.4).x - 0.8) < 0.001)
    #expect(track.state(at: 0.7).opacity == 0)
}

@Test func cursorSuavizadoChegaSemPassarDoPonto() {
    let events = [InputEvent(t: 0, x: 0.2, y: 0.5, kind: .move), InputEvent(t: 1, x: 0.8, y: 0.5, kind: .move)]
    var style = CursorStyle()
    style.hideWhenIdle = false
    let track = CursorTrack(events: events, duration: 4, style: style)
    #expect(abs(track.state(at: 0.99).x - 0.2) < 1e-6)
    #expect(track.state(at: 1.05).x < 0.5)        // não pula
    #expect(abs(track.state(at: 2).x - 0.8) < 0.01)
    var previous = 0.0
    for i in 0...400 {
        let x = track.state(at: Double(i) / 100).x
        #expect(x >= previous - 1e-6 && x <= 0.8 + 1e-6)
        previous = x
    }
    style.smoothing = 0
    let raw = CursorTrack(events: events, duration: 4, style: style)
    #expect(abs(raw.state(at: 1.01).x - 0.8) < 1e-6)
}

@Test func cursorParadoSomeEVoltaAoMexer() {
    let events = [InputEvent(t: 0.5, x: 0.5, y: 0.5, kind: .move), InputEvent(t: 5, x: 0.6, y: 0.5, kind: .move)]
    var hiding = CursorStyle()
    hiding.hideWhenIdle = true
    let track = CursorTrack(events: events, duration: 8, style: hiding)
    #expect(track.state(at: 1.5).opacity > 0.99)
    #expect(track.state(at: 4).opacity < 0.01)    // 2 s parado + 0,3 s sumindo
    #expect(track.state(at: 5.2).opacity > 0.99)  // volta em 150 ms
    var always = CursorStyle()
    always.hideWhenIdle = false
    #expect(CursorTrack(events: events, duration: 8, style: always).state(at: 4).opacity > 0.99)
}

@Test func cursorSomeDepoisDeDuasTeclasSeguidasEVoltaComMouseOuClique() {
    func key(_ t: Double, _ modifiers: String? = nil) -> InputEvent { InputEvent(t: t, x: 0.5, y: 0.5, kind: .key, keyLabel: "a", modifiers: modifiers) }
    var awake = CursorStyle()
    awake.hideWhenIdle = false  // só o digitar esconde: parado não conta aqui
    func opacity(_ events: [InputEvent], at t: Double, style: CursorStyle? = nil) -> Double {
        CursorTrack(events: [InputEvent(t: 0, x: 0.5, y: 0.5, kind: .move)] + events, duration: 8, style: style ?? awake).state(at: t).opacity
    }
    let typed = [key(2), key(2.5)]
    #expect(opacity(typed, at: 2.4) > 0.99)                          // com uma tecla só, ainda aparece
    #expect(opacity(typed, at: 2.65) < 0.9 && opacity(typed, at: 2.65) > 0.01)  // some suave, não de uma vez
    #expect(opacity(typed, at: 4) < 0.01)
    #expect(opacity([key(2)], at: 4) > 0.99)
    #expect(opacity([key(2), key(3.5)], at: 4) > 0.99)               // teclas a mais de 1 s uma da outra não são digitação seguida
    #expect(opacity([key(2, "⌘"), key(2.3, "⌘")], at: 4) > 0.99)     // atalho não conta
    #expect(opacity([key(2), key(2.5), key(5)], at: 6) < 0.01)       // parar de digitar não traz de volta
    var off = awake
    off.hideWhileTyping = false
    #expect(opacity(typed, at: 4, style: off) > 0.99)
    #expect(opacity(typed + [InputEvent(t: 5, x: 0.6, y: 0.5, kind: .move)], at: 5.5) > 0.99)  // o mouse andou
    #expect(opacity(typed + [InputEvent(t: 5, x: 0.5, y: 0.5, kind: .down)], at: 5.5) > 0.99)  // clicou
    #expect(opacity(typed + [InputEvent(t: 5, x: 0.502, y: 0.5, kind: .move)], at: 6) < 0.01)  // tremida
    #expect(opacity(typed + [InputEvent(t: 5, x: 0.6, y: 0.5, kind: .move), key(5.3)], at: 6.5) > 0.99)  // depois de voltar, uma tecla só não esconde
}

@Test func cursorQueParaBalancaUmPoucoParaOOutroLado() {
    let events = [InputEvent(t: 0, x: 0.2, y: 0.5, kind: .move), InputEvent(t: 1, x: 0.2, y: 0.5, kind: .move),
                  InputEvent(t: 1.3, x: 0.6, y: 0.5, kind: .move)]
    let track = CursorTrack(events: events, duration: 4, style: CursorStyle())
    let after = (0..<120).map { track.tilt(at: 1.3 + Double($0) / 60) }
    #expect(after.contains { $0 > 0.005 })                               // passa do reto para o outro lado
    #expect(after.allSatisfy { $0 < CursorTrack.tiltMax / 3 })           // mas pouco
    #expect(abs(track.tilt(at: 3.9)) < 0.005)                            // e assenta
}

@Test func cursorInclinaParaTrasDeQuemAndaEVoltaRetoParado() {
    let events = [InputEvent(t: 0, x: 0.2, y: 0.5, kind: .move), InputEvent(t: 1, x: 0.2, y: 0.5, kind: .move),
                  InputEvent(t: 1.5, x: 0.8, y: 0.5, kind: .move), InputEvent(t: 3, x: 0.2, y: 0.5, kind: .move)]
    let track = CursorTrack(events: events, duration: 5, style: CursorStyle())
    #expect(abs(track.tilt(at: 0.9)) < 1e-6)                           // parado: reto
    #expect(track.tilt(at: 1.6) < -0.01)                               // para a direita: o corpo fica para trás (horário)
    #expect(track.tilt(at: 3.1) > 0.01)                                // para a esquerda: o contrário
    #expect(abs(track.tilt(at: 4.9)) < 0.005)                          // parou de novo: volta
    #expect((0..<300).allSatisfy { abs(track.tilt(at: Double($0) / 60)) <= CursorTrack.tiltMax + 1e-6 })  // nunca passa do máximo (guardada em Float)
}

@Test func cliqueAfundaOCursorEnquantoSegura() {
    let events = [InputEvent(t: 1, x: 0.5, y: 0.5, kind: .down), InputEvent(t: 2, x: 0.5, y: 0.5, kind: .up)]
    let track = CursorTrack(events: events, duration: 4, style: CursorStyle())
    #expect(track.pressScale(at: 0.9) == 1)
    #expect(track.pressScale(at: 1.5) < 0.85)     // segurando: afundado
    #expect(abs(track.pressScale(at: 1.5) - track.pressScale(at: 1.9)) < 1e-9)
    #expect(track.pressScale(at: 2.3) == 1)       // soltou: voltou
    #expect(track.ripples(at: 1.2).count == 1 && track.ripples(at: 1.6).isEmpty)
    // Cada clique tem a própria animação: no triplo, as três tocam juntas, cada uma no seu tempo.
    let triple = CursorTrack(events: [1.0, 1.15, 1.3].flatMap { [InputEvent(t: $0, x: 0.5, y: 0.5, kind: .down),
                                                                InputEvent(t: $0 + 0.05, x: 0.5, y: 0.5, kind: .up)] },
                             duration: 4, style: CursorStyle())
    let playing = triple.ripples(at: 1.35, duration: 0.5)
    #expect(playing.map(\.click.down) == [1.0, 1.15, 1.3] && playing[0].progress > playing[2].progress)
    #expect(triple.ripples(at: 1.6, duration: 0.5).map(\.click.down) == [1.15, 1.3])  // a primeira já acabou
}

@Test func cadaCliquePareiaComOProximoSoltarEOSemSoltarDuraUmDecimo() {
    func clicks(_ events: [(Double, InputEvent.Kind)]) -> [CursorTrack.Click] {
        CursorTrack(events: events.map { InputEvent(t: $0.0, x: 0.5, y: 0.5, kind: $0.1) }, duration: 4, style: CursorStyle()).clicks
    }
    let track = clicks([(1, .down), (1.2, .up), (2, .down), (2.5, .up), (3, .down)])
    #expect(track.map { [$0.down, $0.up] }.prefix(2) == [[1, 1.2], [2, 2.5]])
    #expect(abs(track[2].up - 3.1) < 1e-9)
    #expect(clicks([(1, .down), (1.5, .down), (2, .up)]).map(\.up) == [2, 2])
}

@Test func cursorDesenhadoComAPontaNoLugarDoMouse() {
    let info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
    edits.frame.spacing = Sides()
    let state = RenderState(info: info, events: [InputEvent(t: 0, x: 0.5, y: 0.5, kind: .move)], edits: edits, sprites: [:])
    let screen = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    let image = FrameRenderer.image(screen: screen, camera: nil, at: 1, size: CGSize(width: 500, height: 500), state: state)
    func pixel(_ x: Double, _ y: Double) -> [UInt8] {  // y com origem em cima
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: 500 - y - 1, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }
    #expect(pixel(240, 240) == [0, 255, 0, 255])   // acima e à esquerda da ponta: só a tela
    let body = pixel(255, 262)                      // abaixo e à direita: o corpo preto da seta
    #expect(body[1] < 60)
}

@Test func semFundoDesfoqueSombraERaioSaemDoRenderMasFicamGuardados() {
    var info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1920, pixelHeight: 1080, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    info.hasDesktop = false  // o fundo ainda aparece no lugar do papel de parede: o desfoque é o que precisa sair
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
    edits.frame.blur = 4
    edits.frame.shadowStrength = 1
    edits.frame.radius = 0.3
    edits.showBackground(false)
    #expect(edits.frame.blur == 4 && edits.frame.shadowStrength == 1 && edits.frame.radius == 0.3)
    let size = CGSize(width: 1920, height: 1080)
    let off = RenderState(info: info, events: [], edits: edits, sprites: [:]).scene(size, .screen)
    #expect(edits.frame.renderedBlur == 0 && off.layout.cornerRadius == 0 && off.shadow.extent.isEmpty)
    edits.frame.spacing = Sides(all: 0.01)  // o espaçamento volta: os três voltam a valer, com o valor de antes
    let on = RenderState(info: info, events: [], edits: edits, sprites: [:]).scene(size, .screen)
    #expect(edits.frame.renderedBlur == 4 && on.layout.cornerRadius > 0)
}

@Test func fundoSoSomeQuandoATelaOpacaCobreTudo() {
    var info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1920, pixelHeight: 1080, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
    edits.frame.spacing = Sides()
    edits.frame.blur = 4  // o desfoque fica guardado: só não é feito enquanto o fundo não aparece
    let size = CGSize(width: 1920, height: 1080)
    func shown(_ info: RecordingInfo, _ edits: Edits, cameraFills: Bool = false) -> Bool {
        let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
        return state.showsBackground(state.layout(size, .screen), cameraFills: cameraFills)
    }
    #expect(!shown(info, edits))
    info.hasDesktop = false  // o fundo aparece no lugar do papel de parede
    #expect(shown(info, edits))
    #expect(!shown(info, edits, cameraFills: true))
    info.hasDesktop = true
    info.kind = .window  // e em volta da janela
    #expect(shown(info, edits))
    info.kind = .screen
    edits.frame.spacing = Sides(all: 0.01)
    #expect(shown(info, edits))
}

@Test func semPapelDeParedeOFundoAparecePelaTela() {
    var info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    info.hasDesktop = false
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
    edits.frame.background = .color("#FFFFFF")
    edits.frame.spacing = Sides(all: 0.5)  // 10% do lado menor
    edits.frame.shadowStrength = 1
    edits.cursor.visible = false
    let state = RenderState(info: info, events: [InputEvent(t: 0, x: 0.5, y: 0.5, kind: .move)], edits: edits, sprites: [:])
    // Só a metade de baixo da tela tem janela (vermelha); a de cima é o papel de parede que não foi gravado.
    let screen = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 500))
        .composited(over: CIImage(color: .clear).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000)))
    let image = FrameRenderer.image(screen: screen, camera: nil, at: 1, size: CGSize(width: 500, height: 500), state: state)
    func pixel(_ x: Double, _ y: Double) -> [UInt8] {  // origem embaixo
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }
    #expect(pixel(250, 150)[0] > 240 && pixel(250, 150)[1] < 20)      // a janela
    let top = pixel(250, 400)                                          // onde era papel de parede: o fundo branco
    #expect(top[0] > 240 && top[1] > 240 && top[2] > 240)
}

@Test func espacamentoRaioESombraValemParaTodaGravacao() {
    var frame = FrameStyle()
    frame.spacing = Sides(all: 0.5)
    frame.aspect = .vertical
    frame.verticalLayout = .split
    frame.fillsScreen = true
    for kind in [RecordingInfo.Kind.screen, .window, .camera] {
        var info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 2560, pixelHeight: 1600, pixelsPerPoint: 2,
                                 hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
        info.kind = kind
        var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
        edits.frame = frame
        // O estilo chega igual à renderização: nada o zera por tipo de gravação.
        #expect(RenderState(info: info, events: [], edits: edits, sprites: [:]).frame == frame)
        edits.frame.aspect = .auto
        let layout = RenderState(info: info, events: [], edits: edits, sprites: [:]).layout(CGSize(width: 1920, height: 1080), .screen)
        #expect(layout.screen.width < 1920 && layout.cornerRadius > 0)
    }
}

@Test func janelaNoMonitorMaiorEVerticalMostramOFundoEscolhidoNasFaixas() {
    var info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
    edits.frame.background = .color("#FFFFFF")
    edits.cursor.visible = false
    let screen = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    func pixel(_ kind: RecordingInfo.Kind, _ aspect: FrameStyle.Aspect, _ size: CGSize, x: Double, y: Double) -> [UInt8] {
        info.kind = kind
        // Só a janela guarda o monitor: uma 1000×1000 num 1920×1080 deixa faixas dos lados no Original.
        info.displayPixelWidth = kind == .window ? 1920 : nil
        info.displayPixelHeight = kind == .window ? 1080 : nil
        edits.frame.aspect = aspect
        let state = RenderState(info: info, events: [InputEvent(t: 0, x: 0.5, y: 0.5, kind: .move)], edits: edits, sprites: [:])
        let image = FrameRenderer.image(screen: screen, camera: nil, at: 1, size: size, state: state)
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }
    // A faixa é o fundo escolhido (branco), que a pessoa troca e desfoca no Fundo.
    #expect(pixel(.window, .auto, CGSize(width: 640, height: 360), x: 20, y: 180)[1] > 240)
    #expect(pixel(.window, .auto, CGSize(width: 640, height: 360), x: 320, y: 180)[1] < 100)  // o meio é a janela
    #expect(pixel(.screen, .vertical, CGSize(width: 360, height: 640), x: 180, y: 20)[1] > 240)  // na margem de cima e de baixo, no vertical
}

@Test func janelaGanhaSombraDoProprioFormato() {
    var info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    info.kind = .window
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
    edits.frame.background = .color("#FFFFFF")
    edits.frame.spacing = Sides(all: 0.5)  // 10% do lado menor
    edits.frame.shadowStrength = 1
    edits.cursor.visible = false
    let state = RenderState(info: info, events: [InputEvent(t: 0, x: 0.5, y: 0.5, kind: .move)], edits: edits, sprites: [:])
    // Só a metade de baixo tem janela: a sombra tem que nascer da borda dela, não da do quadro inteiro.
    let screen = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 500))
        .composited(over: CIImage(color: .clear).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000)))
    let image = FrameRenderer.image(screen: screen, camera: nil, at: 1, size: CGSize(width: 500, height: 500), state: state)
    func pixel(_ x: Double, _ y: Double) -> [UInt8] {  // origem embaixo
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }
    #expect(pixel(250, 150)[0] > 240 && pixel(250, 150)[1] < 20)  // a janela
    #expect(pixel(250, 400)[1] > 240)                              // longe dela, o fundo branco
    #expect(pixel(250, 262)[1] < pixel(250, 400)[1])               // logo acima da borda da janela, a sombra dela
}

@Test func telaEmPeTambemPreencheOsDoisTercosDeBaixo() {
    var style = FrameStyle()
    style.aspect = .vertical
    style.verticalLayout = .split
    style.fillsScreen = true
    style.spacing = Sides()
    let tall = RenderLayout(output: CGSize(width: 1080, height: 1920), source: CGSize(width: 1400, height: 1750), style: style, split: true)
    #expect(tall.cameraArea == CGRect(x: 0, y: 1280, width: 1080, height: 640))
    #expect(tall.screen.width == 1080 && tall.screen.height >= 1280)  // uma tela 4:5 preenche, sobrando só um pouco em cima e embaixo
}

@Test func telaQueNaoCabeSegueOMouseParaOsLados() {
    var cursorStyle = CursorStyle()
    cursorStyle.hideWhenIdle = false
    let events = [InputEvent(t: 0, x: 0.5, y: 0.5, kind: .move), InputEvent(t: 1, x: 0.95, y: 0.2, kind: .move),
                  InputEvent(t: 3, x: 0.05, y: 0.9, kind: .move), InputEvent(t: 5, x: 0.5, y: 0.5, kind: .move)]
    let cursor = CursorTrack(events: events, duration: 7, style: cursorStyle)
    var style = FrameStyle()
    style.aspect = .vertical
    style.verticalLayout = .split
    style.fillsScreen = true
    style.spacing = Sides()
    let layout = RenderLayout(output: CGSize(width: 1080, height: 1920), source: CGSize(width: 2940, height: 1912), style: style, split: true)
    let camera = CameraPath(zoom: [], cursor: cursor, duration: 7, viewRatio: layout.viewRatio)
    let half = layout.viewRatio.x / 2
    #expect(abs(camera.pose(at: 0.5).x - 0.5) < 0.02)          // mouse no meio: o meio
    #expect(abs(camera.pose(at: 2.8).x - (1 - half)) < 0.02)   // na direita: encosta na direita
    #expect(abs(camera.pose(at: 4.8).x - half) < 0.02)         // na esquerda: na esquerda
    #expect(abs(camera.pose(at: 6.8).x - 0.5) < 0.02)          // de volta ao meio
    #expect((0...70).allSatisfy { camera.pose(at: Double($0) / 10).scale == 1 && camera.pose(at: Double($0) / 10).y == 0.5 })
}

@Test func palavraFaladaSaiNaCorEscolhida() {
    let images = CaptionImages()
    // Há algum pixel na faixa que passa em `match`? Varre uma grade, para cair dentro das letras.
    func has(_ hex: String, _ match: ([UInt8]) -> Bool) -> Bool {
        var style = Captions(spoken: "pt-BR", lines: [])
        style.highlight = hex
        let image = images.image("oi mundo", fontSize: 80, maxWidth: 2000, highlight: NSRange(location: 0, length: 2), style: style)
        for x in stride(from: image.extent.minX, to: image.extent.maxX, by: 3) {
            for y in stride(from: image.extent.minY, to: image.extent.maxY, by: 5) {
                var rgba = [UInt8](repeating: 0, count: 4)
                RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                            format: .RGBA8, colorSpace: RenderContext.colorSpace)
                if match(rgba) { return true }
            }
        }
        return false
    }
    #expect(has("#00FF00") { $0[1] > 200 && $0[0] < 60 && $0[2] < 60 })                                  // a palavra em verde
    #expect(has(Captions.defaultHighlight) { $0[0] > 220 && $0[1] > 170 && $0[1] < 230 && $0[2] < 110 })  // ou no amarelo
    #expect(!has("#00FF00") { $0[0] > 220 && $0[1] > 170 && $0[1] < 230 && $0[2] < 110 })               // e nada de amarelo
}

@Test func maiusculasRefazemOTrechoDaPalavraFalada() {
    let text = "a Straße é longa"
    let german = Locale(identifier: "de")
    let (upper, word) = CaptionImages.uppercased(text, highlight: (text as NSString).range(of: "Straße"), locale: german)
    #expect(upper == "A STRASSE É LONGA")
    #expect(word.map { (upper as NSString).substring(with: $0) } == "STRASSE")
    // Depois do "ß", o trecho anda junto.
    let (_, last) = CaptionImages.uppercased(text, highlight: (text as NSString).range(of: "longa"), locale: german)
    #expect(last.map { (upper as NSString).substring(with: $0) } == "LONGA")
    #expect(CaptionImages.uppercased("istanbul", highlight: nil, locale: Locale(identifier: "tr")).0 == "İSTANBUL")
}

@Test func destaqueEmCaixaPintaAtrasDaPalavraSemMudarOTamanho() {
    var style = Captions(spoken: "pt-BR", lines: [])
    style.apply(.box, inverted: false)  // na caixa escura não há contorno nem sombra tingindo o verde
    (style.highlightBox, style.highlight) = (true, "#00FF00")
    let text = "oi mundo bonito"
    let images = CaptionImages()
    func image(_ word: String?) -> CIImage {
        images.image(text, fontSize: 80, maxWidth: 4000, highlight: word.map { (text as NSString).range(of: $0) }, style: style)
    }
    // As colunas com verde: só a caixa da palavra é verde (a letra fica branca).
    func green(_ image: CIImage) -> [Double] {
        stride(from: image.extent.minX, to: image.extent.maxX, by: 2).filter { x in
            stride(from: image.extent.minY, to: image.extent.maxY, by: 4).contains { y in
                let p = pixel(image, x, y)
                return p[1] > 200 && p[0] < 60 && p[2] < 60
            }
        }
    }
    let plain = image(nil), first = image("oi"), last = image("bonito")
    #expect(first.extent == plain.extent && last.extent == plain.extent)  // a faixa não pula entre palavras
    #expect(green(plain).isEmpty)
    let left = green(first), right = green(last)
    #expect(!left.isEmpty && left.allSatisfy { $0 < plain.extent.width / 3 })
    #expect(!right.isEmpty && right.allSatisfy { $0 > plain.extent.width / 2 })
}

@Test func fonteQueNaoExisteCaiNaDoSistema() {
    var style = Captions(spoken: "pt-BR", lines: [])
    func size() -> CGSize { CaptionImages().image("Legenda aqui", fontSize: 60, maxWidth: 2000, style: style).extent.size }
    let system = size()
    style.font = "Fonte Que Não Existe"
    #expect(size() == system)
    style.font = "Georgia"  // vem em todo Mac
    #expect(size() != system)
}

@Test func legendaArrastadaFicaOndeAPessoaPosEInteiraNoVideo() {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 1,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 1, end: 2, text: "Olá, pessoal")])
    let size = CGSize(width: 1000, height: 1000)
    func frame(_ position: Captions.Position?) -> CGRect? {
        edits.captions?.position = position
        return FrameRenderer.captionFrames(at: 1.5, size: size, state: RenderState(info: info, events: [], edits: edits, sprites: [:])).first?.frame
    }
    let standard = try! #require(frame(nil))
    #expect(abs(standard.minY - 70) <= 1 && abs(standard.midX - 500) <= 1)   // o lugar padrão: embaixo, no meio
    let top = try! #require(frame(Captions.Position(x: 0.5, y: 0.1)))
    #expect(abs(top.midY - 900) <= 1 && abs(top.midX - 500) <= 1)            // arrastada para cima (origem embaixo)
    let corner = try! #require(frame(Captions.Position(x: 0, y: 1)))
    #expect(corner.minX == 0 && corner.minY == 0)                             // no canto, encosta mas não sai do vídeo
    edits.captions?.position = nil
    #expect(FrameRenderer.captionFrames(at: 3, size: size, state: RenderState(info: info, events: [], edits: edits, sprites: [:])).isEmpty)
}

@Test func legendaDoSomDaTelaFicaEmCimaEADoMicrofoneEmbaixo() throws {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 1,
                             hasSystemAudio: true, hasMicrophone: true, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 1, end: 3, text: "Olá, pessoal", source: .microphone),
                                                       Caption(start: 1, end: 3, text: "Bem-vindos ao vídeo", source: .system)])
    let size = CGSize(width: 1000, height: 1000)
    func frames() -> [(source: Edits.Source, frame: CGRect)] {
        FrameRenderer.captionFrames(at: 2, size: size, state: RenderState(info: info, events: [], edits: edits, sprites: [:]))
    }
    var found = frames()
    #expect(found.map(\.source) == [.microphone, .system])
    #expect(try #require(found.first { $0.source == .microphone }).frame.midY < 500)  // origem embaixo: o microfone, na metade de baixo
    #expect(try #require(found.first { $0.source == .system }).frame.midY > 500)      // o som da tela, na de cima
    edits.captions?.systemPosition = Captions.Position(x: 0.5, y: 0.5)                // arrastar uma não mexe a outra
    found = frames()
    #expect(abs(try #require(found.first { $0.source == .system }).frame.midY - 500) <= 1)
    #expect(try #require(found.first { $0.source == .microphone }).frame.midY < 500)
}

@Test func cortePegaORostoSemTremerESemSairDaCamera() {
    #expect(FacePath(FaceTrack(points: []), duration: 5) == nil)  // sem rosto: a câmera fica no meio
    // A janela: a câmera 16:9 num círculo mostra 9/16 da largura; no retângulo alto (9:16), bem menos; a altura, inteira.
    let camera = CGSize(width: 1920, height: 1080)
    #expect(abs(FacePath.window(showing: CGSize(width: 300, height: 300), of: camera, crop: Sides()).x - 0.5625) < 1e-9)
    let tall = FacePath.window(showing: CGSize(width: 203, height: 360), of: camera, crop: Sides())
    #expect(abs(tall.x - 0.317) < 0.002 && tall.y == 1)
    let circle = SIMD2(0.5625, 1.0), narrow = SIMD2(0.3164, 1.0)

    // Balanço de 6% para os lados em volta de 0,45: no círculo e no alto o corte fica parado (cabe na folga).
    let sway = (0..<30).map { FaceTrack.Point(t: Double($0) * 0.2, x: 0.45 + ($0 % 2 == 0 ? 0.06 : -0.06), y: 0.5) }
    let swaying = try! #require(FacePath(FaceTrack(points: sway), duration: 6))
    for t in stride(from: 1.0, through: 5.5, by: 0.25) {
        #expect(abs(swaying.center(at: t, window: circle).x - swaying.center(at: 1, window: circle).x) < 0.001)
        #expect(abs(swaying.center(at: t, window: narrow).x - swaying.center(at: 1, window: narrow).x) < 0.001)
    }

    // Balanço de 10%: cabe na folga do círculo, mas passa da do alto, que mostra menos da câmera.
    let wider = (0..<30).map { FaceTrack.Point(t: Double($0) * 0.2, x: 0.45 + ($0 % 2 == 0 ? 0.1 : -0.1), y: 0.5) }
    let wide = try! #require(FacePath(FaceTrack(points: wider), duration: 6))
    #expect(abs(wide.center(at: 5, window: circle).x - wide.center(at: 1, window: circle).x) < 0.001)
    #expect(abs(wide.center(at: 5, window: narrow).x - wide.center(at: 1, window: narrow).x) > 0.01
            || abs(wide.center(at: 5.1, window: narrow).x - wide.center(at: 1, window: narrow).x) > 0.01)

    // Ida rápida de 0,4 a 0,8 em meio segundo: o corte vai junto, com o rosto sempre dentro da folga; parado, centra.
    let points = [FaceTrack.Point(t: 0, x: 0.4, y: 0.5), FaceTrack.Point(t: 2, x: 0.4, y: 0.5)]
        + (1...5).map { FaceTrack.Point(t: 2 + Double($0) * 0.1, x: 0.4 + Double($0) * 0.08, y: 0.5) }
        + [FaceTrack.Point(t: 6, x: 0.8, y: 0.5)]
    let path = try! #require(FacePath(FaceTrack(points: points), duration: 6))
    let zone = FacePath.slack * narrow.x / 2
    for t in stride(from: 1.8, through: 3.0, by: 0.02) {
        let face = t < 2 ? 0.4 : min(0.4 + (t - 2) * 0.8, 0.8)
        // Nunca fica para trás: o rosto passa no máximo um pouco da beira da folga, ainda dentro da bolha (metade: 0,158).
        #expect(abs(face - path.center(at: t, window: narrow).x) < zone + 0.025, "\(t)")
    }
    #expect(abs(path.center(at: 5, window: narrow).x - 0.8) < 0.005)  // parou: o rosto volta ao meio do corte

    // Travado: o meio do corte é o rosto em todo instante, no meio da ida e parado, sem folga e sem atraso.
    #expect(abs(path.center(at: 1, window: narrow, locked: true).x - 0.4) < 0.001)
    #expect(abs(path.center(at: 2.25, window: narrow, locked: true).x - 0.6) < 0.005)
    #expect(abs(path.center(at: 5, window: circle, locked: true).x - 0.8) < 0.001)

    // A câmera 16:9 num quadro em pé: o rosto vai para o meio, até onde a câmera ainda cobre tudo.
    let area = CGRect(x: 0, y: 0, width: 1080, height: 1920)
    let half = CGSize(width: 1707, height: 960)          // 3413×1920 / 2
    #expect(FrameRenderer.cameraCenter(focus: CGPoint(x: 0.5, y: 0.5), in: area, half: half, mirror: false) == CGPoint(x: 540, y: 960))
    let left = FrameRenderer.cameraCenter(focus: CGPoint(x: 0.3, y: 0.5), in: area, half: half, mirror: false)
    #expect(abs(left.x - (540 + 0.2 * 3413)) < 1)        // a câmera anda para a direita para o rosto da esquerda vir ao meio
    #expect(FrameRenderer.cameraCenter(focus: CGPoint(x: 0, y: 0.5), in: area, half: half, mirror: false).x == half.width)  // sem descobrir a borda
    let mirrored = FrameRenderer.cameraCenter(focus: CGPoint(x: 0.3, y: 0.5), in: area, half: half, mirror: true)
    #expect(abs(mirrored.x - (540 - 0.2 * 3413)) < 1)    // espelhada, o lado se inverte
}

@Test func soEuTambemMostraALegenda() {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 1,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: true, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    edits.shown.remove(.screen)  // só você
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 0, end: 4, text: "Olá, pessoal")])
    let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
    let camera = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1280, height: 720))
    let image = FrameRenderer.image(screen: nil, camera: camera, at: 1, size: CGSize(width: 1000, height: 1000), state: state)
    let frame = try! #require(FrameRenderer.captionFrames(at: 1, size: CGSize(width: 1000, height: 1000), state: state).first?.frame)
    // Em algum ponto da linha do texto, o verde da câmera some atrás das letras.
    let covered = stride(from: frame.minX, to: frame.maxX, by: 2).contains { x in
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: frame.midY, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba[1] < 150
    }
    #expect(covered)
}

@Test func semQuadroDaCameraOSoEuMostraATelaSemEsticar() {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1280, pixelHeight: 720, pixelsPerPoint: 1,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: true, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    edits.shown.remove(.screen)  // só você
    edits.cursor.visible = false
    let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
    // Tela em degradê, para esticar mudar os pixels.
    let screen = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 640, height: 720))
        .composited(over: CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 1280, height: 720)))
    let size = CGSize(width: 540, height: 960)
    func pixels(shot: Shot?) -> [[UInt8]] {
        let image = FrameRenderer.image(screen: screen, camera: nil, at: 1, size: size, state: state, shot: shot)
        return stride(from: 40.0, to: 540, by: 100).flatMap { x in
            stride(from: 40.0, to: 960, by: 100).map { y in
                var rgba = [UInt8](repeating: 0, count: 4)
                RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                            format: .RGBA8, colorSpace: RenderContext.colorSpace)
                return rgba
            }
        }
    }
    #expect(pixels(shot: nil) == pixels(shot: .screen))
}

@Test func spriteDoCursorUsaOHotspotGravado() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "foca-cursor-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let context = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                            space: RenderContext.colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(gray: 0, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
    let url = folder.appending(path: "ibeam.png")
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    #expect(CGImageDestinationFinalize(destination))

    let cursor = CursorImage(id: "ibeam", width: 32, height: 32, hotspotX: 16, hotspotY: 8)
    let sprite = try #require(CursorSprite.load(cursor, from: folder))
    #expect(sprite.levels.first?.extent.height == 64 && sprite.levels.count >= 3)
    let drawn = sprite.image(height: 32)  // o hotspot vai para a origem
    #expect(abs(drawn.extent.minX + 16) < 0.5 && abs(drawn.extent.maxY - 8) < 0.5)
}

// MARK: - Fundos

@Test func fundosTemNomesUnicosEDesenhamNoTamanhoPedido() {
    #expect(Set(BackgroundPresets.all.map(\.id)).count == BackgroundPresets.all.count)
    #expect(BackgroundPresets.all.first?.background == FrameStyle().background)
    for preset in BackgroundPresets.all {
        let image = BackgroundPresets.image(preset.background, size: CGSize(width: 64, height: 40))
        #expect(image.extent == CGRect(x: 0, y: 0, width: 64, height: 40))
    }
}

@Test func desfoqueDoFundoMisturaAsBordasSemEscurecerOsCantos() {
    let size = CGSize(width: 200, height: 100)
    // Metade esquerda preta, direita branca: o desfoque mistura perto da divisa e não mexe longe dela.
    let half = CIImage(color: .white).cropped(to: CGRect(x: 100, y: 0, width: 100, height: 100))
        .composited(over: CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: size)))
    func pixel(_ image: CIImage, _ x: Double) -> UInt8 {
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: 50, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba[0]
    }
    #expect(BackgroundPresets.blurred(half, blur: 0, size: size) === half)  // sem desfoque, a mesma imagem
    let blurred = BackgroundPresets.blurred(half, blur: 12, size: size)  // raio de 3,75 px: 12 num quadro de 640 de largura, a 200
    #expect(blurred.extent == CGRect(origin: .zero, size: size))
    #expect(pixel(blurred, 102) < 230 && pixel(blurred, 97) > 25)  // a divisa virou degradê
    #expect(pixel(blurred, 199) > 245)  // o canto branco não escurece com a borda
}

// MARK: - Vídeo de verdade

/// Projeto sintético: cada frame da tela é um cinza que cresce com o tempo (nível = frame × 2,5),
/// para saber pela cor qual instante da gravação apareceu.
func syntheticProject(seconds: Double = 3, fps: Int32 = 30, microphone: Bool = false) async throws -> (Project, RecordingInfo) {
    let folder = FileManager.default.temporaryDirectory.appending(path: "foca-render-\(UUID().uuidString).foca")
    let project = Project(folder: folder)
    try FileManager.default.createDirectory(at: project.cursorsFolder, withIntermediateDirectories: true)
    let writer = try AVAssetWriter(outputURL: project.screenURL, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 200,
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 200,
    ])
    writer.add(input)
    try #require(writer.startWriting(), "\(String(describing: writer.error))")
    writer.startSession(atSourceTime: .zero)
    let frames = Int(seconds * Double(fps))
    for i in 0..<frames {
        while !input.isReadyForMoreMediaData {
            try #require(writer.status == .writing, "\(String(describing: writer.error))")
            try await Task.sleep(for: .milliseconds(2))
        }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, try #require(adaptor.pixelBufferPool, "\(String(describing: writer.error))"), &buffer)
        let pixels = try #require(buffer)
        CVPixelBufferLockBaseAddress(pixels, [])
        let level = UInt8(min(255, Double(i) * 2.5))
        memset(CVPixelBufferGetBaseAddress(pixels), Int32(level), CVPixelBufferGetDataSize(pixels))
        CVPixelBufferUnlockBaseAddress(pixels, [])
        adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
    }
    input.markAsFinished()
    await writer.finishWriting()
    try #require(writer.status == .completed, "\(String(describing: writer.error))")
    let info = RecordingInfo(createdAt: .now, duration: seconds, pixelWidth: 320, pixelHeight: 200, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    try project.save(info)
    try project.save([InputEvent]())
    if microphone {
        // Um tom de 440 Hz, só para haver uma trilha de áudio para misturar e exportar.
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
        let file = try AVAudioFile(forWriting: project.microphoneURL, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1,
        ])
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(48_000 * seconds))!
        buffer.frameLength = buffer.frameCapacity
        for i in 0..<Int(buffer.frameLength) { buffer.floatChannelData![0][i] = 0.2 * sin(Float(i) * 2 * .pi * 440 / 48_000) }
        try file.write(from: buffer)
    }
    return (project, info)
}

/// O cinza no centro do frame `t` (tempo editado) renderizado pelo compositor.
private func centerLevel(_ video: EditedVideo, at t: Double) async throws -> Double {
    let generator = AVAssetImageGenerator(asset: video.composition)
    generator.videoComposition = video.videoComposition
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    let (image, _) = try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600))
    return centerLevel(image)
}

private func centerLevel(_ image: CGImage) -> Double {
    var pixel = [UInt8](repeating: 0, count: 4)
    let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image, in: CGRect(x: -image.width / 2, y: -image.height / 2, width: image.width, height: image.height))
    return Double(pixel[1])
}

@Test func compositorMostraOTempoDaGravacaoDepoisDoCorte() async throws {
    let (project, info) = try await syntheticProject()
    defer { try? FileManager.default.removeItem(at: project.folder) }
    var edits = Edits(keep: [TimeRange(start: 0, end: 1), TimeRange(start: 2, end: 3)], zoom: [])
    edits.frame.spacing = Sides()
    edits.cursor.visible = false
    let video = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
    #expect(abs(video.composition.duration.seconds - 2) < 0.01)
    for (edited, source) in [(0.5, 0.5), (1.5, 2.5)] {
        let frame = try await centerLevel(video, at: edited) / 2.5
        #expect(abs(frame - source * 30) < 3, "tempo editado \(edited) devia mostrar \(source) s da gravação")
    }
}

@Test func compositorTocaOTrechoAceleradoNoTempoCerto() async throws {
    let (project, info) = try await syntheticProject(microphone: true)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    var edits = Edits(keep: [TimeRange(start: 0, end: 2, speed: 2), TimeRange(start: 2, end: 3)], zoom: [])
    edits.frame.spacing = Sides()
    edits.cursor.visible = false
    let video = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
    #expect(abs(video.composition.duration.seconds - 2) < 0.01)
    for (edited, source) in [(0.25, 0.5), (1.5, 2.5)] {
        let frame = try await centerLevel(video, at: edited) / 2.5
        #expect(abs(frame - source * 30) < 3, "tempo editado \(edited) devia mostrar \(source) s da gravação")
    }
    // O microfone também foi escalado: senão a trilha terminaria em 3 s.
    let audio = try #require(video.composition.tracks(withMediaType: .audio).first)
    #expect(abs(audio.timeRange.end.seconds - 2) < 0.01)
    // As velocidades de fala (1,25× e 1,5×) escalam o vídeo e a voz do mesmo jeito.
    for speed in [1.25, 1.5] {
        edits.keep[0].speed = speed
        let retimed = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
        let voice = try #require(retimed.composition.tracks(withMediaType: .audio).first)
        #expect(abs(retimed.composition.duration.seconds - (2 / speed + 1)) < 0.01)
        #expect(abs(voice.timeRange.end.seconds - (2 / speed + 1)) < 0.01)
    }
}

@Test @MainActor func exportaSoOTrechoEMostraOPesoDoArquivo() async throws {
    let (project, info) = try await syntheticProject(microphone: true)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let edits = Edits(keep: [TimeRange(start: 0, end: 3)], zoom: [])
    let video = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
    let interval = TimeRange(start: 1, end: 2)
    var settings = ExportSettings()
    settings.resolution = .p720
    let url = project.folder.appending(path: "trecho.mp4")
    _ = NSApplication.shared  // o aviso do Dock no fim da exportação usa o NSApp
    let job = ExportJob()
    job.start(video, range: interval, settings: settings, to: url, project: project)
    await job.task?.value
    #expect(job.error == nil && job.finished == url)
    let asset = AVURLAsset(url: url)
    #expect(abs(try await asset.load(.duration).seconds - 1) < 0.05)
    let audio = try #require(try await asset.loadTracks(withMediaType: .audio).first)
    #expect(abs(try await audio.load(.timeRange).duration.seconds - 1) < 0.05)
    let generator = AVAssetImageGenerator(asset: asset)
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    for t in [0.0, 0.95] {
        let (image, _) = try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600))
        #expect(abs(centerLevel(image) - (1 + t) * 75) < 12)
    }
    #expect(video.edits == edits)
    #expect(job.finishedBytes == (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init))
}

@Test @MainActor func exportarLogoAoAbrirEsperaORostoEGuardaAsEdicoesDoClique() async throws {
    let (project, plain) = try await syntheticProject(seconds: 1)
    let (camera, _) = try await syntheticProject(seconds: 1, fps: 10)
    defer {
        try? FileManager.default.removeItem(at: project.folder)
        try? FileManager.default.removeItem(at: camera.folder)
    }
    try FileManager.default.copyItem(at: camera.screenURL, to: project.cameraURL)
    var info = plain
    info.hasCamera = true
    try project.save(info)
    var edits = Edits(keep: [TimeRange(start: 0, end: 1)], zoom: [])
    edits.autoCamera = false
    let video = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
    var asked = 0
    _ = NSApplication.shared
    let job = ExportJob(), url = project.folder.appending(path: "rosto.mp4")
    job.start(video, settings: ExportSettings(), to: url, project: project, findingFace: {
        asked += 1
        // O editor termina de achar o rosto na terceira pergunta.
        if asked == 3 { try? JSONEncoder().encode(FaceTrack(points: [.init(t: 0, x: 0.2, y: 0.5)])).write(to: project.facesURL) }
        return asked < 3
    })
    await job.task?.value
    #expect(asked == 3 && job.error == nil && job.finished == url)

    var later = edits
    later.keep = [TimeRange(start: 0, end: 0.5)]  // cortado enquanto a exportação esperava
    video.update(later)
    let ready = try await ExportJob.prepared(video, edits: edits, project: project)
    #expect(ready.state.current.face != nil && ready.edits == edits)
    #expect(video.state.current.face == nil)  // o vídeo do editor não é mexido
}

@Test func exportaArquivoComDuracaoTamanhoEFps() async throws {
    let (project, info) = try await syntheticProject(microphone: true)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let edits = Edits(keep: [TimeRange(start: 0, end: 1), TimeRange(start: 2, end: 3)], zoom: [ZoomSegment(start: 0.2, end: 2.5, x: 0.5, y: 0.5)])
    let video = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
    var settings = ExportSettings()
    settings.resolution = .p720
    settings.fps = 30
    let url = project.folder.appending(path: "export.mp4")
    let progress = ProgressLog()
    try await Exporter.export(video, settings: settings, to: url) { progress.add($0) }

    let asset = AVURLAsset(url: url)
    #expect(abs(try await asset.load(.duration).seconds - 2) < 0.05)
    let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
    #expect(try await track.load(.naturalSize) == CGSize(width: 1152, height: 720))
    #expect(abs(try await track.load(.nominalFrameRate) - 30) < 0.5)
    let audio = try #require(try await asset.loadTracks(withMediaType: .audio).first)
    #expect(abs(try await audio.load(.timeRange).duration.seconds - 2) < 0.1)
    #expect(progress.values.last == 1)
    #expect(progress.values == progress.values.sorted())

    // Mudar a proporção troca o tamanho do preview; a exportação segue as configurações.
    var square = edits
    square.frame.aspect = .vertical
    square.frame.verticalLayout = .split
    square.frame.fillsScreen = true
    video.update(square)
    #expect(video.videoComposition.renderSize == CGSize(width: 1080, height: 1920))
}

@Test func exportacaoCanceladaApagaOArquivo() async throws {
    let (project, info) = try await syntheticProject(seconds: 6)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let video = try await EditedVideo.make(project: project, info: info, events: [],
                                           edits: Edits(keep: [TimeRange(start: 0, end: 6)], zoom: []))
    let url = project.folder.appending(path: "cancelada.mp4")
    let task = Task { try await Exporter.export(video, settings: ExportSettings(), to: url) { _ in } }
    try await Task.sleep(for: .milliseconds(150))
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(!FileManager.default.fileExists(atPath: url.path))
}

@Test func exportacaoCanceladaMantemOArquivoAnterior() async throws {
    let (project, info) = try await syntheticProject(seconds: 6)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let video = try await EditedVideo.make(project: project, info: info, events: [],
                                           edits: Edits(keep: [TimeRange(start: 0, end: 6)], zoom: []))
    let url = project.folder.appending(path: "existente.mp4")
    try Data("antigo".utf8).write(to: url)
    let task = Task { try await Exporter.export(video, settings: ExportSettings(), to: url) { _ in } }
    try await Task.sleep(for: .milliseconds(150))
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(try Data(contentsOf: url) == Data("antigo".utf8))
}

@Test func cancelarExportacoesEmQualquerMomentoNaoQuebra() async throws {
    // Cancelar no meio de um quadro derrubava o app: o leitor e o escritor eram cancelados de outra fila.
    let (project, info) = try await syntheticProject(seconds: 6, microphone: true)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let video = try await EditedVideo.make(project: project, info: info, events: [],
                                           edits: Edits(keep: [TimeRange(start: 0, end: 6)], zoom: []))
    try await withThrowingTaskGroup(of: Void.self) { group in
        for (i, delay) in [0, 5, 15, 30, 60, 90, 120, 200].enumerated() {
            group.addTask {
                let url = project.folder.appending(path: "cancelada-\(i).mp4")
                let task = Task { try await Exporter.export(video, settings: ExportSettings(), to: url) { _ in } }
                try await Task.sleep(for: .milliseconds(delay))
                task.cancel()
                _ = await task.result  // cancelada ou já terminada: o que importa é não quebrar
                if (try? await task.value) == nil { #expect(!FileManager.default.fileExists(atPath: url.path)) }
            }
        }
        try await group.waitForAll()
    }
}

@Test func exportarParaUmaPastaNaoApagaNada() async throws {
    let (project, info) = try await syntheticProject(seconds: 3)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let video = try await EditedVideo.make(project: project, info: info, events: [],
                                           edits: Edits(keep: [TimeRange(start: 0, end: 3)], zoom: []))
    await #expect(throws: FocaError.self) { try await Exporter.export(video, settings: ExportSettings(), to: project.folder) { _ in } }
    #expect(FileManager.default.fileExists(atPath: project.screenURL.path))
}

@Test func clipeIlegivelNaoImpedeDeMontarOVideo() async throws {
    let (project, info) = try await syntheticProject()
    defer { try? FileManager.default.removeItem(at: project.folder) }
    try FileManager.default.createDirectory(at: project.mediaFolder, withIntermediateDirectories: true)
    try Data("não é áudio".utf8).write(to: project.mediaFolder.appending(path: "x.m4a"))
    var edits = Edits(keep: [TimeRange(start: 0, end: 3)], zoom: [])
    let sem = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
    edits.sounds = [MediaClip(file: "x.m4a", start: 0, length: 1)]
    let com = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
    #expect(abs(com.composition.duration.seconds - sem.composition.duration.seconds) < 0.01)
}

private final class ProgressLog: @unchecked Sendable {
    private let lock = NSLock()
    private var log: [Double] = []
    func add(_ value: Double) { lock.withLock { log.append(value) } }
    var values: [Double] { lock.withLock { log } }
}

// MARK: - Cursor

@Test func cursorSalvoPequenoNoCantoERecortado() throws {
    // PNG de 40×40 px para um cursor de 20×20 pt: o desenho só no canto de baixo, como saía antes da correção.
    func image(_ draw: (CGContext) -> Void) throws -> CGImage {
        let context = try #require(CGContext(data: nil, width: 40, height: 40, bitsPerComponent: 8, bytesPerRow: 160,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(gray: 0, alpha: 1)
        draw(context)
        return try #require(context.makeImage())
    }
    let legacy = try image { $0.fill(CGRect(x: 2, y: 2, width: 15, height: 15)) }  // origem do CGContext embaixo
    let repaired = CursorSprite.repairingSmallDrawing(legacy, points: CGSize(width: 20, height: 20))
    #expect(repaired.width == 20 && repaired.height == 20)

    // Um cursor certo, que usa a imagem toda, fica como está.
    let correct = try image { $0.fill(CGRect(x: 4, y: 4, width: 32, height: 32)) }
    #expect(CursorSprite.repairingSmallDrawing(correct, points: CGSize(width: 20, height: 20)).width == 40)
}

@Test func estiloDoCursorTrocaASetaEMantemOsOutrosFormatos() {
    let hand = CursorSprite(levels: CursorSprite.arrow.levels, hotspot: CGPoint(x: 0.4, y: 0.25), height: 32)
    let arrow = CursorSprite(levels: CursorSprite.arrow.levels, hotspot: CGPoint(x: 0.15, y: 0.1), height: 24)
    let recorded = ["mao": hand, "seta": arrow]
    func pick(_ id: String?, _ style: CursorStyle.Shape) -> CGPoint {
        CursorSprite.choose(id, recorded: recorded, style: style).hotspot
    }
    #expect(pick("mao", .system) == hand.hotspot)
    #expect(pick(nil, .system) == CursorSprite.arrow.hotspot)      // gravação sem formatos: a seta desenhada
    #expect(pick("seta", .modern) == CursorSprite.modern.hotspot)  // a seta vira a moderna
    #expect(pick("mao", .modern) == hand.hotspot)                   // a mão continua a gravada
    #expect(pick(nil, .modern) == CursorSprite.modern.hotspot)
    #expect(pick("mao", .dot) == CursorSprite.dot.hotspot)          // o ponto vale para tudo

    // Seta gravada só em 1x (gravação antiga): no estilo do sistema, vira a seta desenhada, nítida.
    let blurry = CursorSprite(levels: [CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 28, height: 40))],
                              hotspot: CGPoint(x: 0.18, y: 0.12), height: 40)
    #expect(CursorSprite.choose("borrada", recorded: ["borrada": blurry], style: .system).hotspot == CursorSprite.arrow.hotspot)
}

@MainActor
@Test func cursorDoSistemaEmBaixaResolucaoVoltaNitido() throws {
    // Como uma gravação antiga salvava: o cursor desenhado em 1x (32×32 px para 32×32 pt).
    let hand = NSCursor.pointingHand.image
    let size = hand.size
    let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    hand.draw(in: CGRect(origin: .zero, size: size))
    NSGraphicsContext.restoreGraphicsState()
    let legacy = try #require(rep.cgImage)

    let sharp = try #require(CursorSprite.sharpSystemCursor(matching: legacy, points: size))
    #expect(sharp.width == Int(size.width) * 8)

    // Uma imagem que não é cursor do sistema não é trocada.
    let other = try #require(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                       bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    other.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
    other.fill(CGRect(x: 4, y: 4, width: 10, height: 10))
    #expect(CursorSprite.sharpSystemCursor(matching: try #require(other.makeImage()), points: size) == nil)
}

@MainActor
@Test func cursorGravadoDoSistemaGuardaOPapelEmQualquerResolucao() throws {
    let expected: [(NSCursor, CursorRole)] = [
        (.arrow, .default), (.pointingHand, .pointer), (.iBeam, .text), (.openHand, .grab), (.closedHand, .grabbing),
        (.crosshair, .crosshair), (.contextualMenu, .contextMenu), (.operationNotAllowed, .notAllowed), (.dragCopy, .copy),
        (.dragLink, .alias), (.resizeLeftRight, .colResize), (.resizeUpDown, .rowResize), (.resizeLeft, .wResize),
        (.resizeRight, .eResize), (.resizeUp, .nResize), (.resizeDown, .sResize), (.iBeamCursorForVerticalLayout, .verticalText),
    ]
    for scale in [1, 2] {  // a gravação de antes salvava em 1x, a de agora em mais
        for i in expected.indices {
            let image = expected[i].0.image, size = image.size
            guard size.width > 0 else { continue }  // sem janela aberta, o macOS dá a seta e o cursor de texto sem tamanho
            let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
                                                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            image.draw(in: CGRect(x: 0, y: 0, width: size.width * Double(scale), height: size.height * Double(scale)))
            NSGraphicsContext.restoreGraphicsState()
            let found = CursorSprite.systemRole(matching: try #require(rep.cgImage), points: size)
            #expect(found == expected[i].1, "cursor \(i) em \(scale)x")
        }
    }
}

@Test func cursorComPacoUsaOPapelDoGravadoECaiNoGravadoSemEle() {
    func sprite(_ height: Double, _ role: CursorRole?, hotspot: CGPoint = CGPoint(x: 0.5, y: 0.5)) -> CursorSprite {
        CursorSprite(levels: CursorSprite.arrow.levels, hotspot: hotspot, height: height, role: role)
    }
    let recorded = ["mao": sprite(11, .pointer), "seta": sprite(12, .default, hotspot: CGPoint(x: 0.1, y: 0.1)), "texto": sprite(13, .text),
                    "estranho": sprite(14, nil), "colunas": sprite(15, .colResize)]
    let pack: [CursorRole: CursorSprite] = [.pointer: sprite(21, .pointer), .default: sprite(22, .default), .ewResize: sprite(25, .ewResize)]
    func pick(_ id: String?, _ style: CursorStyle.Shape = .modern, _ pack: [CursorRole: CursorSprite] = pack) -> Double {
        CursorSprite.choose(id, recorded: recorded, style: style, pack: pack).height
    }
    #expect(pick("mao") == 21 && pick("seta") == 22)   // o papel que o pacote tem: a imagem dele
    #expect(pick(nil) == 22)                            // sem cursor gravado quem aparece é a seta: o papel default
    #expect(pick("colunas") == 25)                      // col-resize e ew-resize valem um pelo outro
    #expect(pick("texto") == 13 && pick("estranho") == 14)  // o que o pacote não traz fica o gravado
    #expect(pick("texto", .dot) == 13 && pick("seta", .dot, [.pointer: sprite(21, .pointer)]) != CursorSprite.dot.height)  // sem o estilo desenhado
    // Sem pacote, nada muda.
    #expect(pick("mao", .modern, [:]) == 11 && pick("seta", .modern, [:]) == CursorSprite.modern.height)
}

@Test func cursorDoPacoSvgSaiDeCabecaParaCimaNoTamanhoDoSistema() throws {
    // Metade de cima vermelha, a de baixo vazia; viewBox 1:2.
    let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 20"><rect x="0" y="0" width="10" height="10" fill="#ff0000"/></svg>
        """
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(svg.utf8).write(to: folder.appending(path: "pointer.svg"))
    try Data(svg.utf8).write(to: folder.appending(path: "text.svg"))
    try Data(#"{"cursors": {"pointer": {"file": "pointer.svg", "hotspot": [0.4, 0.2]}, "text": {"file": "text.svg", "height": 40}}}"#.utf8)
        .write(to: folder.appending(path: "cursor.json"))
    let sprites = CursorSprite.loadPack(try CursorPack.load(from: folder), in: folder)
    let pointer = try #require(sprites[.pointer]), text = try #require(sprites[.text])
    #expect(pointer.role == .pointer && pointer.height == NSCursor.pointingHand.image.size.height)  // sem height: a do cursor do sistema
    #expect(text.height == 40 && abs(text.levels[0].extent.width - text.levels[0].extent.height / 2) < 1)
    #expect(pointer.hotspot == CGPoint(x: 0.4, y: 0.2) && pointer.levels.count == 5 && pointer.levels[0].extent.height == 256)
    let level = pointer.levels[0]
    var rgba = [UInt8](repeating: 0, count: 4 * 2)
    func alpha(atTop y: Double) -> UInt8 {  // y com origem em cima
        RenderContext.shared.render(level, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: 10, y: level.extent.height - y - 1, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba[3]
    }
    #expect(alpha(atTop: 20) == 255 && alpha(atTop: 230) == 0)
    // O pacote é achado pelo nome na primeira pasta que o tem; sem nome, sem pasta ou inválido, nada.
    let other = folder.deletingLastPathComponent().appending(path: "outra", directoryHint: .isDirectory)
    #expect(CursorSprite.loadPack(named: folder.lastPathComponent, in: [other, folder.deletingLastPathComponent()]).keys.count == 2)
    #expect(CursorSprite.loadPack(named: nil, in: [folder.deletingLastPathComponent()]).isEmpty)
    #expect(CursorSprite.loadPack(named: "não existe", in: [folder.deletingLastPathComponent()]).isEmpty)
}

@Test func semMargemATelaPreencheOVideoSemLinhaDeFundo() {
    // Proporção da gravação quase igual à da saída: o arredondamento deixava 1 px de fundo em cima e embaixo.
    var style = FrameStyle()
    style.spacing = Sides()
    let source = CGSize(width: 2940, height: 1912)
    let output = RenderLayout.outputSize(resolution: 1080, aspect: .auto, original: source)
    let layout = RenderLayout(output: output, source: source, style: style)
    #expect(layout.screen == CGRect(origin: .zero, size: output))
}

@Test func semATelaACameraOcupaOLugarDelaComAMargem() {
    let info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: true, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
    edits.shown.remove(.screen)
    edits.frame.background = .color("#0000FF")
    edits.frame.spacing = Sides(all: 0.5)
    let state = RenderState(info: info, events: [InputEvent(t: 0, x: 0.5, y: 0.5, kind: .move)], edits: edits, sprites: [:])
    let screen = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    let camera = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1280, height: 720))
    let image = FrameRenderer.image(screen: screen, camera: camera, at: 1, size: CGSize(width: 500, height: 500), state: state)
    func pixel(_ x: Double, _ y: Double) -> [UInt8] {
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }
    #expect(pixel(250, 250)[1] > 200 && pixel(250, 250)[0] < 40)  // no meio: a câmera, não a tela
    #expect(pixel(110, 250)[1] > 200)                              // a câmera preenche a área da tela até perto da borda
    #expect(pixel(5, 250)[2] > 200)                                // na margem: o fundo
}


@Test func gravacaoSemMouseNaoDesenhaCursor() {
    // Só a câmera: não há eventos de mouse, e não pode aparecer um cursor parado no meio.
    let info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 1,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
    edits.frame.spacing = Sides()
    edits.cursor.hideWhenIdle = false
    let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
    let screen = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    let image = FrameRenderer.image(screen: screen, camera: nil, at: 1, size: CGSize(width: 500, height: 500), state: state)
    var rgba = [UInt8](repeating: 0, count: 4)
    // Logo abaixo e à direita do meio, onde o corpo da seta estaria.
    RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: 255, y: 500 - 262 - 1, width: 1, height: 1),
                                format: .RGBA8, colorSpace: RenderContext.colorSpace)
    #expect(rgba == [0, 255, 0, 255])
}


@Test func divididoMostraATelaInteiraEACameraFicaComOResto() {
    var style = FrameStyle()
    style.spacing = Sides()
    style.fillsScreen = true
    let source = CGSize(width: 2940, height: 1912)
    let vertical = RenderLayout(output: CGSize(width: 1080, height: 1920), source: source, style: style, split: true)
    // Como nos cortes de live: a câmera no terço de cima (origem embaixo) e a tela nos dois terços de baixo.
    #expect(vertical.cameraArea == CGRect(x: 0, y: 1280, width: 1080, height: 640))
    #expect(vertical.viewport == CGRect(x: 0, y: 0, width: 1080, height: 1280))
    // A tela preenche a área dela sem sobra: a altura toda, e passa das laterais (o que fica de fora, o mouse mostra).
    #expect(vertical.screen.minY == 0 && vertical.screen.height == 1280 && vertical.screen.width > 1900)
    #expect(abs(vertical.screen.midX - 540) <= 1 && vertical.cornerRadius == 0)
    // Mouse na esquerda: a borda esquerda da tela encosta na do vídeo; na direita, a direita.
    #expect(abs(CGPoint(x: vertical.screen.minX, y: 0).applying(vertical.camera(CameraPose(scale: 1, x: 0, y: 0.5))).x) < 1)
    let right = CGPoint(x: vertical.screen.maxX, y: 0).applying(vertical.camera(CameraPose(scale: 1, x: 1, y: 0.5)))
    #expect(abs(right.x - 1080) < 1)

    // Horizontal: a tela não passa de 65% da largura e aparece inteira; a câmera fica com a direita.
    let wide = RenderLayout(output: CGSize(width: 1920, height: 1080), source: source, style: style, split: true)
    #expect(wide.screen.width == 1248 && abs(wide.screen.width / wide.screen.height - source.width / source.height) < 0.01)
    #expect(wide.cameraArea == CGRect(x: 1248, y: 0, width: 672, height: 1080))
}

@Test func verticalPreencherCobreAAreaDaMargemSemSobra() {
    var style = FrameStyle()
    style.aspect = .vertical
    style.fillsScreen = true
    style.verticalLayout = .bubble
    style.spacing = Sides(all: 0.5)
    let source = CGSize(width: 2940, height: 1912)
    let output = CGSize(width: 1080, height: 1920)
    let layout = RenderLayout(output: output, source: source, style: style)
    // A margem (10% de cada lado) abre o fundo em volta; a tela preenche a área que sobra sem sobra, e o mouse mostra o resto.
    #expect(layout.viewport == CGRect(x: 108, y: 192, width: 864, height: 1536) && layout.isCropped)
    #expect(layout.screen.height == 1536 && layout.screen.width > 1900 && abs(layout.screen.midX - 540) <= 1)
    #expect(layout.cornerRadius > 0 && !layout.coversOutput)
    style.spacing = Sides()                     // sem margem: o quadro todo, sem cantos e sem fundo
    let flush = RenderLayout(output: output, source: source, style: style)
    #expect(flush.viewport == CGRect(origin: .zero, size: output) && flush.screen.contains(flush.viewport) && flush.isCropped)
    #expect(flush.cornerRadius == 0 && flush.coversOutput)
    style.aspect = .auto                        // no horizontal a margem continua dos quatro lados
    style.spacing = Sides(all: 0.5)
    let wide = RenderLayout(output: CGSize(width: 1920, height: 1080), source: source, style: style)
    #expect(wide.screen.minX > 0 && wide.cornerRadius > 0)
}

@Test func verticalSemPreencherMostraATelaInteiraNoMeioDaAreaDaMargem() {
    var style = FrameStyle()
    style.aspect = .vertical
    style.verticalLayout = .bubble
    style.fillsScreen = false
    style.spacing = Sides()
    let source = CGSize(width: 2940, height: 1912)
    let output = CGSize(width: 1080, height: 1920)
    let flush = RenderLayout(output: output, source: source, style: style)
    #expect(flush.screen.width == 1080 && abs(flush.screen.midY - 960) <= 1 && flush.screen.height < 1920)
    #expect(flush.viewport.size == output && !flush.isCropped && flush.cameraArea == nil)
    style.spacing = Sides(all: 0.5)
    let margin = RenderLayout(output: output, source: source, style: style)
    #expect(margin.screen.width == 864 && abs(margin.screen.midX - 540) <= 1 && margin.cornerRadius > 0)
}

@Test func verticalDivididoComCameraEmbaixoUsaAMetadeDeBaixoENaoDeixaVaoSemMargem() throws {
    var style = FrameStyle()
    style.aspect = .vertical
    style.verticalLayout = .split
    style.fillsScreen = true
    style.cameraOnTop = false
    style.cameraShare = 0.5
    style.spacing = Sides()
    let source = CGSize(width: 2940, height: 1912)
    let output = CGSize(width: 1080, height: 1920)
    let flush = RenderLayout(output: output, source: source, style: style, split: true)
    #expect(flush.cameraArea == CGRect(x: 0, y: 0, width: 1080, height: 960))  // origem embaixo: a câmera é a de baixo
    #expect(flush.viewport == CGRect(x: 0, y: 960, width: 1080, height: 960) && flush.cornerRadius == 0)
    style.spacing = Sides(all: 0.25)
    let margin = RenderLayout(output: output, source: source, style: style, split: true)
    let camera = try #require(margin.cameraArea)
    // O vão é a média dos quatro lados (54, 54, 96 e 96 px = 75), e cada parte ganha cantos.
    #expect(camera.minY == 96 && margin.viewport.minY - camera.maxY == 75 && margin.viewport.maxY == 1824)
    #expect(camera.minX == 54 && camera.width == 972 && margin.cornerRadius > 0)
    style.cameraOnTop = true                    // em cima, a câmera toca o topo da área e a tela o pé dela
    let top = RenderLayout(output: output, source: source, style: style, split: true)
    #expect(top.cameraArea?.maxY == 1824 && top.viewport.minY == 96)
}

@Test func verticalDivididoSoComATelaPreencheAAreaToda() {
    var style = FrameStyle()
    style.aspect = .vertical
    style.verticalLayout = .split
    style.fillsScreen = true
    style.spacing = Sides()
    let layout = RenderLayout(output: CGSize(width: 1080, height: 1920), source: CGSize(width: 2940, height: 1912), style: style)
    // Câmera desligada num trecho (sem `split`): a geometria do Preencher, para a margem 0 ser mesmo sem fundo.
    #expect(layout.cameraArea == nil && layout.coversOutput && layout.cornerRadius == 0)
}

@Test func divididoSemPreencherMostraATelaInteiraNoRestoSemInvadirACamera() throws {
    var style = FrameStyle()
    style.aspect = .vertical
    style.verticalLayout = .split
    style.fillsScreen = false
    style.spacing = Sides()
    let source = CGSize(width: 2940, height: 1912)
    let output = CGSize(width: 1080, height: 1920)
    let flush = RenderLayout(output: output, source: source, style: style, split: true)
    // A câmera no terço de cima (origem embaixo); a tela com a largura toda e inteira, centrada nos dois terços de baixo.
    #expect(flush.cameraArea == CGRect(x: 0, y: 1280, width: 1080, height: 640))
    #expect(flush.viewport == CGRect(x: 0, y: 0, width: 1080, height: 1280))
    #expect(flush.screen.width == 1080 && abs(flush.screen.width / flush.screen.height - source.width / source.height) < 0.01)
    #expect(abs(flush.screen.midY - flush.viewport.midY) <= 1 && flush.screen.minY > 0 && flush.screen.maxY < flush.viewport.maxY)  // fundo acima e abaixo
    #expect(flush.fitsInViewport && !flush.coversOutput && flush.cornerRadius == 0)
    style.spacing = Sides(all: 0.5)             // margem de 10% dos lados: a tela encolhe, com cantos, dentro da área da margem
    let margin = RenderLayout(output: output, source: source, style: style, split: true)
    let camera = try #require(margin.cameraArea)
    #expect(margin.screen.width == 864 && margin.screen.width < flush.screen.width && margin.cornerRadius > 0)
    #expect(margin.viewport.contains(margin.screen) && camera.minY - margin.viewport.maxY == 150)
    style.fillsScreen = true                    // com Preencher a tela cobre a área e não cabe nela
    #expect(!RenderLayout(output: output, source: source, style: style, split: true).fitsInViewport)
    style.fillsScreen = false                   // sem câmera num trecho, vira a tela inteira na área da margem
    let alone = RenderLayout(output: output, source: source, style: style)
    #expect(alone.cameraArea == nil && alone.screen.width == 864 && alone.viewport.size == output)
}

@Test func verticalFlutuanteUsaABolhaEODivididoEmpilha() {
    let info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1600, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: true, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
    edits.frame.aspect = .vertical
    edits.frame.fillsScreen = true
    for layout in FrameStyle.VerticalLayout.allCases {
        edits.frame.verticalLayout = layout
        let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
        #expect(state.shot(atEdited: 1) == (layout == .split ? .split : .bubble))
    }
}

@Test func divididoVerticalPoeACameraEmCimaEATelaEmbaixoEAproxima() {
    let info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1600, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: true, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [ZoomSegment(start: 0, end: 2, x: 0.5, y: 0.5, scale: 3)])
    edits.frame.aspect = .vertical  // com a câmera, o vertical é o dividido
    edits.frame.verticalLayout = .split
    edits.frame.fillsScreen = true
    edits.frame.spacing = Sides()
    edits.cursor.visible = false
    let state = RenderState(info: info, events: [InputEvent(t: 0, x: 0.5, y: 0.5, kind: .move)], edits: edits, sprites: [:])
    #expect(state.camera.pose(at: 1).scale > 2)  // o zoom vale no vertical, como no horizontal
    // A tela: metade de cima vermelha, a de baixo azul; o zoom no meio mostra a emenda das duas.
    let screen = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 500, width: 1600, height: 500))
        .composited(over: CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 1600, height: 1000)))
    let camera = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1280, height: 720))
    let image = FrameRenderer.image(screen: screen, camera: camera, at: 1, size: CGSize(width: 540, height: 960), state: state)
    func pixel(_ x: Double, _ y: Double) -> [UInt8] {  // origem embaixo
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }
    #expect(pixel(270, 900)[1] > 200 && pixel(270, 660)[1] > 200)   // a câmera no terço de cima (640…960)
    #expect(pixel(10, 600)[0] > 200)                                 // a metade de cima da tela, de borda a borda
    #expect(pixel(530, 40)[2] > 200)                                 // a de baixo, até o pé do vídeo: sem sobra
}

@Test func legendaApareceEmbaixoSoNoTempoDela() {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 1,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    edits.frame.spacing = Sides()
    edits.camera.look = .hidden  // só a legenda sobre a tela: sem câmera e com microfone, o padrão é o orbe
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 1, end: 2, text: "Olá, pessoal")])
    let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
    let screen = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    // O verde mais fraco numa faixa da altura da legenda (ela começa a 7% da altura): o texto e a borda escurecem.
    func green(at t: Double) -> UInt8 {
        let image = FrameRenderer.image(screen: screen, camera: nil, at: t, size: CGSize(width: 1000, height: 1000), state: state)
        var least: UInt8 = 255
        for y in stride(from: 80.0, to: 120, by: 6) {
            for x in stride(from: 300.0, to: 700, by: 3) {
                var rgba = [UInt8](repeating: 0, count: 4)
                RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                            format: .RGBA8, colorSpace: RenderContext.colorSpace)
                least = min(least, rgba[1])
            }
        }
        return least
    }
    #expect(green(at: 0.5) == 255)  // antes: só a tela
    #expect(green(at: 1.5) < 200)   // no ar: o texto com a borda por cima
    #expect(green(at: 2.5) == 255)  // depois: some
}

@Test func karaokePintaSoAPalavraFalada() {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 1,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    edits.frame.spacing = Sides()
    edits.cursor.visible = false
    edits.camera.look = .hidden  // só a legenda sobre a tela: sem câmera e com microfone, o padrão é o orbe
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 1, end: 3, text: "Primeira segunda",
        words: [Word(text: "Primeira", start: 1, end: 1.5), Word(text: "segunda", start: 2, end: 2.5)])])
    let screen = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    /// Pixels amarelos na faixa de baixo, à esquerda e à direita do meio.
    func yellow(at t: Double, karaoke: Bool) -> (left: Int, right: Int) {
        var edits = edits
        edits.captions?.karaoke = karaoke
        let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
        let image = FrameRenderer.image(screen: screen, camera: nil, at: t, size: CGSize(width: 1000, height: 1000), state: state)
        var rgba = [UInt8](repeating: 0, count: 1000 * 200 * 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4000, bounds: CGRect(x: 0, y: 0, width: 1000, height: 200),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        var count = (left: 0, right: 0)
        for i in stride(from: 0, to: rgba.count, by: 4) where rgba[i] > 200 && rgba[i + 2] < 120 {
            if (i / 4) % 1000 < 500 { count.left += 1 } else { count.right += 1 }
        }
        return count
    }
    let first = yellow(at: 1.2, karaoke: true), second = yellow(at: 2.2, karaoke: true)
    #expect(first.left > 50 && first.right == 0)
    #expect(second.left == 0 && second.right > 50)
    #expect(yellow(at: 1.2, karaoke: false) == (0, 0))  // desligado: tudo branco
}

// MARK: S4

private func cutVideo(_ transition: TimeRange.Transition,
                      keep: [TimeRange] = [TimeRange(start: 0, end: 1), TimeRange(start: 2, end: 3)]) async throws -> (EditedVideo, Project) {
    let (project, info) = try await syntheticProject()
    var edits = Edits(keep: keep, zoom: [])  // emenda no editado 1
    edits.frame.spacing = Sides()
    edits.cursor.visible = false
    for i in edits.keep.indices.dropFirst() { edits.keep[i].transition = transition }
    return (try await EditedVideo.make(project: project, info: info, events: [], edits: edits), project)
}

@Test func mergulhoEscureceSoPertoDaEmenda() async throws {
    let (video, project) = try await cutVideo(.fadeBlack)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    #expect(abs(video.composition.duration.seconds - 2) < 0.01)
    #expect(abs(try await centerLevel(video, at: 0.5) - 0.5 * 30 * 2.5) < 8)  // longe: intacto
    #expect(try await centerLevel(video, at: 1.0) < 6)                         // na emenda: preto
    let near = try await centerLevel(video, at: 0.9)                           // a meio caminho: mais escuro
    #expect(near > 6 && near < 0.9 * 30 * 2.5 - 10)
    #expect(abs(try await centerLevel(video, at: 1.5) - 2.5 * 30 * 2.5) < 8)
}

@Test func dissolverMisturaOsDoisTrechosSemMudarADuracao() async throws {
    let (video, project) = try await cutVideo(.dissolve)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    #expect(abs(video.composition.duration.seconds - 2) < 0.01)
    #expect(abs(try await centerLevel(video, at: 0.5) - 0.5 * 30 * 2.5) < 8)
    // Na emenda, metade de cada: o fim do de antes (1 s da gravação, 75) e o começo do de depois (2 s, 150).
    let middle = try await centerLevel(video, at: 1.0)
    #expect(middle > 90 && middle < 135, "na emenda: \(middle)")
    // Antes da emenda já entra um pouco do de depois (1,9 s da gravação): mais claro que o 0,9 s sozinho.
    let before = try await centerLevel(video, at: 0.9)
    #expect(before > 0.9 * 30 * 2.5 + 8 && before < middle, "antes da emenda: \(before)")
    #expect(abs(try await centerLevel(video, at: 1.5) - 2.5 * 30 * 2.5) < 8)
}

@Test func dissolverSemSobraDeUmLadoEscureceOsDois() async throws {
    // O trecho repetido é o último da gravação: depois da emenda não há sobra, e o lado de antes não pode ficar misturando.
    let (video, project) = try await cutVideo(.dissolve, keep: [TimeRange(start: 2, end: 3), TimeRange(start: 2, end: 3)])
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let limit = 120.0  // intacto seria ~220 e misturando ~185; mergulhando, ~90
    #expect(try await centerLevel(video, at: 0.98) < limit)
    #expect(try await centerLevel(video, at: 1.02) < limit)
}

@Test func dissolverUsaAsSobrasNoRitmoDoTrechoVizinho() async throws {
    let (video, project) = try await cutVideo(.dissolve, keep: [TimeRange(start: 0, end: 1), TimeRange(start: 2, end: 3, speed: 2)])
    defer { try? FileManager.default.removeItem(at: project.folder) }
    #expect(abs(video.composition.duration.seconds - 1.5) < 0.01)
    let track = video.composition.tracks(withMediaType: .video)[1]
    // Fonte 1–2 em 0,5–1: o começo do trecho a 2× no ritmo dele; fonte 1–1,5 em 1–1,5: o fim do de antes em 1×.
    let mapped = track.segments.filter { !$0.isEmpty }.map { [$0.timeMapping.source.start.seconds, $0.timeMapping.source.end.seconds,
                                                              $0.timeMapping.target.start.seconds, $0.timeMapping.target.end.seconds] }
    #expect(mapped.count == 2)
    for (got, want) in zip(mapped, [[1, 2, 0.5, 1], [1, 1.5, 1, 1.5]]) {
        #expect(zip(got, want).allSatisfy { abs($0 - $1) < 0.01 }, "segmento \(got), esperado \(want)")
    }
}

@Test func anelFicaNoCliqueRealMesmoComOCursorAtrasado() {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    edits.frame.spacing = Sides()
    edits.cursor.visible = false  // o anel aparece mesmo sem o cursor
    edits.cursor.smoothing = 1
    (edits.cursor.clickEffect, edits.cursor.clickStyle, edits.cursor.clickColor) = (true, .ripple, CursorStyle.yellow)
    // O mouse pula do canto para o meio e clica na hora: o cursor suavizado ainda está longe do meio.
    let events = [InputEvent(t: 0, x: 0.1, y: 0.1, kind: .move), InputEvent(t: 1, x: 0.5, y: 0.5, kind: .down),
                  InputEvent(t: 1.05, x: 0.5, y: 0.5, kind: .up)]
    let state = RenderState(info: info, events: events, edits: edits, sprites: [:])
    let screen = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    func pixel(at t: Double, _ x: Double, _ y: Double) -> [UInt8] {  // saída 1080×1080, y com origem em cima
        let image = FrameRenderer.image(screen: screen, camera: nil, at: t, size: CGSize(width: 1080, height: 1080), state: state)
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: 1080 - y - 1, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }
    // 0,1 s depois do clique, a onda amarela passa a ~22 px do meio (540, 540); o meio dela é a tela.
    let ring = pixel(at: 1.1, 540 + 22, 540)
    #expect(ring[0] > 200 && ring[2] < 80, "onda: \(ring)")
    #expect(pixel(at: 1.1, 540, 540) == [0, 0, 255, 255])
    #expect(pixel(at: 0.9, 540, 540) == [0, 0, 255, 255])  // antes do clique, nada
    #expect(pixel(at: 1.8, 540, 540) == [0, 0, 255, 255])  // passada a duração, some
}

// MARK: Normalizar áudio

/// O volume médio (em LUFS) de blocos depois do ganho.
private func volumeDepois(_ squares: [Double], _ gains: [Float], _ range: Range<Int>) -> Double {
    AudioNormalizer.loudness(range.map { squares[$0] * Double(gains[$0] * gains[$0]) }.reduce(0, +) / Double(range.count))
}

@Test func vozBaixaEAltaChegamPertoDoAlvo() {
    // 20 blocos a −30 LUFS e 20 a −38, com silêncio no meio: a voz sobe e os dois trechos ficam iguais.
    let quiet = pow(10, (-38 + 0.691) / 10) / 2, loud = pow(10, (-30 + 0.691) / 10) / 2, silence = 1e-9
    let squares = Array(repeating: loud, count: 20) + Array(repeating: silence, count: 10) + Array(repeating: quiet, count: 20)
    let gains = AudioNormalizer.gains(meanSquares: squares, peaks: squares.map { Float($0.squareRoot() * 2) })
    #expect(abs(volumeDepois(squares, gains, 0..<12) - AudioNormalizer.target) < 1)
    #expect(abs(volumeDepois(squares, gains, 38..<50) - AudioNormalizer.target) < 1)
    #expect(gains[25] <= max(gains[19], gains[30]) + 1e-6)  // o silêncio não sobe mais que a fala em volta
}

@Test func ganhoNuncaEstouraOPico() {
    let squares = Array(repeating: pow(10, (-40 + 0.691) / 10) / 2, count: 10)
    var peaks = Array(repeating: Float(0.05), count: 10)
    peaks[5] = 0.6  // uma batida forte no meio da fala baixa
    let gains = AudioNormalizer.gains(meanSquares: squares, peaks: peaks)
    for i in 4...6 { #expect(gains[i] * 0.6 <= AudioNormalizer.ceiling + 1e-6) }
    #expect(gains[0] > gains[5])
}

@Test func semFalaOGanhoFicaEmUm() {
    #expect(AudioNormalizer.gains(meanSquares: [0, 0, 1e-12], peaks: [0, 0, 0]) == [1, 1, 1])
}

// MARK: Fontes por trecho

@Test func mudoNoMeioZeraSoOTrechoComRampaCurta() {
    let curve = EditedVideo.volumeCurve(volume: 1, start: 0, end: 10, fadeIn: 0, fadeOut: 0,
                                        muted: [TimeRange(start: 4, end: 6)], ramp: 0.03)
    let at = { (t: Double) in curve.first { abs($0.t - t) < 1e-9 }?.v }
    #expect(at(0) == 1 && at(3.97) == 1 && at(4) == 0 && at(6) == 0 && at(6.03) == 1 && at(10) == 1)
    #expect(curve.map(\.t) == curve.map(\.t).sorted())  // em ordem: as rampas não se sobrepõem
}

@Test func mudoSobreFadeDeEntradaContinuaSubindoDepois() {
    let curve = EditedVideo.volumeCurve(volume: 0.8, start: 0, end: 10, fadeIn: 2, fadeOut: 0,
                                        muted: [TimeRange(start: 0.5, end: 1)], ramp: 0.03)
    let at = { (t: Double) in curve.first { abs($0.t - t) < 1e-9 }?.v ?? -1 }
    #expect(at(0) == 0 && at(0.5) == 0 && at(1) == 0)
    #expect(abs(at(1.03) - Float(0.8 * 1.03 / 2)) < 1e-4)  // volta no ponto do fade, não no volume cheio
    #expect(at(2) == 0.8)
}

private func baseDeMixagem() -> Edits {
    var base = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: [])
    base.sounds = [MediaClip(file: "a.m4a", start: 1, length: 3)]
    return base
}

@Test func volumeFadeEMudoSoRefazemAMixagem() {
    let base = baseDeMixagem()
    let mudancas: [(inout Edits) -> Void] = [
        { $0.audio.systemVolume = 0.3 }, { $0.audio.microphoneVolume = 0 }, { $0.audio.fadeIn = 1 }, { $0.audio.fadeOut = 2 },
        { $0.sounds[0].volume = 0.2 }, { $0.sounds[0].fadeIn = 0.5 }, { $0.sounds[0].fadeOut = 0.3 },
        { $0.keep[0].sources[.system] = false }, { $0.shown.remove(.microphone) }, { $0.autoCamera = true },
        { $0.frame.background = .color("#FF0000") },
    ]
    for mudar in mudancas {
        var mudado = base
        mudar(&mudado)
        #expect(!EditedVideo.needsRebuild(from: base, to: mudado))
    }
}

private func baseComEmenda() -> Edits {
    var base = baseDeMixagem()
    base.keep = [TimeRange(start: 0, end: 4), TimeRange(start: 5, end: 10)]
    return base
}

@Test func tipoEDuracaoDaTransicaoSoRemontamQuemDissolve() {
    var base = baseComEmenda()
    var depois = base
    depois.keep[1].transition = .fadeBlack  // mergulho e duração só mudam o compositor, que lê do estado
    #expect(!EditedVideo.needsRebuild(from: base, to: depois))
    base = depois
    depois.keep[1].transitionDuration = 0.9
    #expect(!EditedVideo.needsRebuild(from: base, to: depois))
    depois.keep[1].transition = .dissolve  // vira dissolver: pede a 2ª trilha
    #expect(EditedVideo.needsRebuild(from: base, to: depois))
}

@Test func cortesDublagemEMidiaMexidaRemontamOVideo() {
    let base = baseDeMixagem()
    let mudancas: [(Edits, (inout Edits) -> Void)] = [
        (base, { $0.keep = [TimeRange(start: 0, end: 4), TimeRange(start: 5, end: 10)] }),
        (base, { $0.keep[0].speed = 2 }),
        (base, { $0.audio.denoise.toggle() }),
        (base, { $0.audio.voice = "en" }),
        (base, { $0.audio.voiceOffset = 0.2 }),
        (base, { $0.sounds[0].start = 2 }),
        (base, { $0.sounds[0].offset = 1 }),
        (base, { $0.sounds.append(MediaClip(file: "c.m4a", start: 0, length: 1)) }),
        (base, { $0.sounds[0].lane = 1 }),
        (baseComEmenda(), { $0.keep[1].transition = .dissolve }),
    ]
    for (de, mudar) in mudancas {
        var mudado = de
        mudar(&mudado)
        #expect(EditedVideo.needsRebuild(from: de, to: mudado))
    }
}

@Test func mixagemSegueAsEntradasNaOrdem() {
    let base = baseDeMixagem()
    #expect(EditedVideo.mix([], edits: base, hasCamera: false) == nil)
    let entradas = [EditedVideo.AudioInput(track: 1, source: .system, end: 10),
                    EditedVideo.AudioInput(track: 3, source: .sound(0), start: 1, end: 4)]
    #expect(EditedVideo.mix(entradas, edits: base, hasCamera: false)?.inputParameters.map(\.trackID) == [1, 3])
}

@Test func planoPorTrechoSegueTelaECameraETrocaSoNasBordas() {
    let info = RecordingInfo(createdAt: .now, duration: 10, pixelWidth: 1600, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: true, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4), TimeRange(start: 4, end: 7), TimeRange(start: 7, end: 10)], zoom: [])
    edits.setSource(.screen, false, clip: 1, hasCamera: true)   // trecho do meio: só eu
    edits.setSource(.camera, false, clip: 2, hasCamera: true)   // último: só a tela
    let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
    #expect(state.shot(atEdited: 2) == .bubble && state.shot(atEdited: 5) == .camera && state.shot(atEdited: 8) == .screen)
    #expect(state.shotChanges.map(\.at) == [4, 7])
    #expect(state.shotChange(near: 6.9)?.before == .camera && state.shotChange(near: 6.9)?.after == .screen)
    edits.frame.aspect = .vertical                                         // no vertical, as duas juntas = dividido
    edits.frame.verticalLayout = .split
    edits.frame.fillsScreen = true
    #expect(RenderState(info: info, events: [], edits: edits, sprites: [:]).shot(atEdited: 2) == .split)
}

@Test func planoSegueOTempoEditadoNoTrechoDuplicadoEATelaParada() {
    let info = RecordingInfo(createdAt: .now, duration: 40, pixelWidth: 1600, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: true, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 16), TimeRange(start: 0, end: 16), TimeRange(start: 16, end: 40)], zoom: [])
    edits.setSource(.screen, false, clip: 1, hasCamera: true)  // a cópia mostra só você; o original, os dois
    edits.autoCamera = true
    edits.markStill([TimeRange(start: 20, end: 40)])
    let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
    #expect(state.shot(atEdited: 8) == .bubble && state.shot(atEdited: 24) == .camera)
    #expect(state.shot(atEdited: 34) == .bubble && state.shot(atEdited: 38) == .camera)  // 20 s da gravação em diante (36 s editados): parada
    #expect(state.shotChanges.map(\.at) == [16, 32, 36])
}

@Test func soEuNoMeioMostraACameraNoLugarDaTela() {
    let info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 1,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: true, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
    edits.frame.spacing = Sides()
    edits.cursor.visible = false
    edits.setSource(.screen, false, in: TimeRange(start: 1, end: 2), hasCamera: true)
    let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
    let screen = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    let camera = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1280, height: 720))
    func center(_ t: Double) -> [UInt8] {
        let image = FrameRenderer.image(screen: screen, camera: camera, at: t, size: CGSize(width: 500, height: 500), state: state)
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: 250, y: 250, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }
    #expect(center(0.5)[0] > 200)  // tela (com a bolha no canto)
    #expect(center(1.5)[1] > 200)  // só eu: a câmera ocupa o meio
}

// MARK: - Bolha desviando do cursor

@Test func bolhaDesviaAntesDoCursorEDemoraParaVoltarSemPiscar() {
    var cursorStyle = CursorStyle()
    cursorStyle.smoothing = 0
    // Entra em 2 s, sai rápido por 0,5 s (< bubbleHold) em 3 s, volta em 3,5 s e sai de vez em 4,5 s.
    let events = [
        InputEvent(t: 0, x: 0.2, y: 0.5, kind: .move),
        InputEvent(t: 2, x: 0.96, y: 0.95, kind: .move),
        InputEvent(t: 3, x: 0.2, y: 0.5, kind: .move),
        InputEvent(t: 3.5, x: 0.96, y: 0.95, kind: .move),
        InputEvent(t: 4.5, x: 0.2, y: 0.5, kind: .move),
    ]
    var frame = FrameStyle()
    frame.spacing = Sides()
    let layout = RenderLayout(output: CGSize(width: 1920, height: 1080), source: CGSize(width: 1920, height: 1080), style: frame)
    let cursor = CursorTrack(events: events, duration: 7, style: cursorStyle)
    let camera = CameraPath(zoom: [], cursor: cursor, duration: 7, viewRatio: layout.viewRatio)
    let bubble = BubblePath(cursor: cursor, camera: camera, layout: layout, style: CameraStyle())

    #expect(bubble.dodge(at: 1.5) == 0)
    #expect(bubble.dodge(at: 1.85) > 0.1 && bubble.dodge(at: 1.85) < 0.9)  // antecipa com easing antes de t = 2
    #expect(bubble.dodge(at: 2.1) == 1)
    // Não pisca na saída curta (3…3,5 s) e só começa a voltar 0,8 s depois de sair de vez (4,5 s).
    for t in stride(from: 2.1, through: 4.5 + ZoomTuning.bubbleHold - 0.05, by: 0.1) {
        #expect(bubble.dodge(at: t) == 1)
    }
    let returning = bubble.dodge(at: 4.5 + ZoomTuning.bubbleHold + ZoomTuning.bubbleSlide / 2)
    #expect(returning > 0.1 && returning < 0.9)
    #expect(bubble.dodge(at: 4.5 + ZoomTuning.bubbleHold + ZoomTuning.bubbleSlide + 0.05) == 0)

    // Determinismo e continuidade: qualquer ordem de consulta devolve os mesmos valores suaves.
    let times = (0...1400).map { Double($0) / 200 }
    let forward = times.map { bubble.dodge(at: $0) }
    let backward = Array(times.reversed().map { bubble.dodge(at: $0) }.reversed())
    #expect(forward == backward)
    for (a, b) in zip(forward, forward.dropFirst()) { #expect(abs(b - a) < 0.05) }
}

@Test func bolhaDesviaPelaPosicaoDoCursorDepoisDoZoom() {
    var cursorStyle = CursorStyle()
    cursorStyle.smoothing = 0
    var frame = FrameStyle()
    frame.spacing = Sides()
    let layout = RenderLayout(output: CGSize(width: 1920, height: 1080), source: CGSize(width: 1920, height: 1080), style: frame)
    // Em 1x, (0,72; 0,72) fica longe do canto; com zoom 2x preso no meio da tela, vai parar em cima da bolha.
    let cursor = CursorTrack(events: [InputEvent(t: 0, x: 0.72, y: 0.72, kind: .move)], duration: 6, style: cursorStyle)
    let noZoom = CameraPath(zoom: [], cursor: cursor, duration: 6, viewRatio: layout.viewRatio)
    var segment = ZoomSegment(start: 1, end: 5, x: 0.5, y: 0.5, scale: 2)
    segment.pans = [.init(t: 1, x: 0.5, y: 0.5)]
    let zoomed = CameraPath(zoom: [segment], cursor: cursor, duration: 6, viewRatio: layout.viewRatio)
    let cameraStyle = CameraStyle(position: .bottomRight)
    #expect(BubblePath(cursor: cursor, camera: noZoom, layout: layout, style: cameraStyle).dodge(at: 3) == 0)
    #expect(BubblePath(cursor: cursor, camera: zoomed, layout: layout, style: cameraStyle).dodge(at: 3) == 1)
}

@Test func desfoqueSuavePoeACameraOndeElaAindaAparece() {
    let box = CGRect(x: 0, y: 0, width: 180, height: 320)
    #expect(SceneAssets.bubbleImage(in: box, look: .standard) == box)
    // O esfumado leva 12% do lado menor; a câmera vai até a metade dele, igual nos quatro lados.
    let soft = SceneAssets.bubbleImage(in: box, look: .soft)
    #expect(abs(soft.minX - 10.8) < 0.001 && abs(soft.minY - 10.8) < 0.001)
    #expect(abs(soft.width - (180 - 21.6)) < 0.001 && abs(soft.height - (320 - 21.6)) < 0.001)
}

@Test func bolhaNaoSaiQuandoOCursorSoPassaPorCima() {
    var cursorStyle = CursorStyle()
    cursorStyle.smoothing = 0
    var frame = FrameStyle()
    frame.spacing = Sides()
    let layout = RenderLayout(output: CGSize(width: 1920, height: 1080), source: CGSize(width: 1920, height: 1080), style: frame)
    func dodge(staying: Double) -> Double {
        let events = [InputEvent(t: 0, x: 0.2, y: 0.5, kind: .move), InputEvent(t: 2, x: 0.95, y: 0.5, kind: .move),
                      InputEvent(t: 2 + staying, x: 0.95, y: 0.95, kind: .move)]
        let cursor = CursorTrack(events: events, duration: 6, style: cursorStyle)
        let camera = CameraPath(zoom: [], cursor: cursor, duration: 6, viewRatio: layout.viewRatio)
        return BubblePath(cursor: cursor, camera: camera, layout: layout, style: CameraStyle(position: .middleRight)).dodge(at: 2.1)
    }
    // No meio da direita, o mouse que fica só um instante a caminho do canto de baixo não a tira; o que fica, sim.
    #expect(dodge(staying: 0.1) == 0)
    #expect(dodge(staying: 1) == 1)
}

// Cópia reaproveitada divide o buffer; cálculo novo não.
private func sameStorage<T>(_ a: [T], _ b: [T]) -> Bool {
    a.withUnsafeBufferPointer { x in b.withUnsafeBufferPointer { $0.baseAddress == x.baseAddress } }
}

/// O caso do teste da bolha (ela desvia em t = 3), montado para comparar estados em sequência.
private func caminhosBase() -> (info: RecordingInfo, events: [InputEvent], edits: Edits) {
    let info = RecordingInfo(createdAt: .now, duration: 6, pixelWidth: 1920, pixelHeight: 1080, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: true, cursors: [])
    var segment = ZoomSegment(start: 1, end: 5, x: 0.5, y: 0.5, scale: 2)
    segment.pans = [.init(t: 1, x: 0.5, y: 0.5)]
    var edits = Edits(keep: [TimeRange(start: 0, end: 6)], zoom: [segment])
    edits.frame.spacing = Sides()
    edits.cursor.smoothing = 0
    edits.camera = CameraStyle(position: .bottomRight)
    return (info, [InputEvent(t: 0, x: 0.72, y: 0.72, kind: .move)], edits)
}

@Test func estiloQueNaoMexeNosCaminhosReaproveitaCursorCameraEBolha() {
    let (info, events, edits) = caminhosBase()
    let a = RenderState(info: info, events: events, edits: edits, sprites: [:])
    #expect(a.bubble.dodge(at: 3) == 1)
    #expect(!a.bubble.spans.isEmpty)
    var changed = edits
    changed.frame.background = .color("#FF0000")
    changed.cursor.size = 3
    changed.cursor.shape = .dot
    let b = RenderState(info: info, events: events, edits: changed, sprites: [:], previous: a)
    #expect(sameStorage(a.cursor.samples, b.cursor.samples))
    #expect(sameStorage(a.camera.samples, b.camera.samples))
    #expect(sameStorage(a.bubble.spans, b.bubble.spans))
}

@Test func suavizacaoZoomProporcaoECameraRefazemSoOQueDependeDeles() {
    let (info, events, edits) = caminhosBase()
    let a = RenderState(info: info, events: events, edits: edits, sprites: [:])
    func next(_ change: (inout Edits) -> Void) -> RenderState {
        var e = edits
        change(&e)
        return RenderState(info: info, events: events, edits: e, sprites: [:], previous: a)
    }
    let smooth = next { $0.cursor.smoothing = 0.6 }
    #expect(!sameStorage(a.cursor.samples, smooth.cursor.samples) && !sameStorage(a.camera.samples, smooth.camera.samples))
    let zoom = next { $0.zoom[0].scale = 3 }
    #expect(sameStorage(a.cursor.samples, zoom.cursor.samples) && !sameStorage(a.camera.samples, zoom.camera.samples))
    let square = next { $0.frame.aspect = .vertical }
    #expect(sameStorage(a.cursor.samples, square.cursor.samples) && !sameStorage(a.camera.samples, square.camera.samples))
    let corner = next { $0.camera.position = .topLeft }
    #expect(sameStorage(a.cursor.samples, corner.cursor.samples) && sameStorage(a.camera.samples, corner.camera.samples))
    #expect(corner.bubble.dodge(at: 3) == 0)  // a bolha foi refeita: o cursor agora está longe dela
}

@Test func efeitosDeCliqueSeguemOTempoDeCadaDesenho() throws {
    for style in CursorStyle.ClickStyle.allCases {
        #expect(ClickEffect.marks(style, progress: -0.1).isEmpty && ClickEffect.marks(style, progress: 1).isEmpty)
        #expect(ClickEffect.marks(style, progress: 0.999).allSatisfy { $0.alpha < 0.02 })  // some no fim
        #expect(ClickEffect.duration(style) > 0 && !ClickEffect.marks(style, progress: 0.1).isEmpty)
    }
    func radii(_ marks: [(mark: ClickEffect.Mark, alpha: Double)]) -> [Double] {
        marks.compactMap { if case .ring(let r, _) = $0.mark { r } else if case .disk(let r) = $0.mark { r } else { nil } }
    }
    // Um clique, uma onda só, que abre: duas davam a impressão de um clique duplo.
    let wave = radii(ClickEffect.marks(.ripple, progress: 0.6))
    #expect(radii(ClickEffect.marks(.ripple, progress: 0.1)).count == 1 && wave.count == 1)
    #expect(try wave[0] > #require(radii(ClickEffect.marks(.ripple, progress: 0.1)).first))
    // A faísca dispara do centro: as duas pontas dos traços vão para fora, a de dentro atrás da de fora.
    func spoke(_ p: Double) -> (from: Double, to: Double)? {
        if case .spoke(_, let from, let to, _) = ClickEffect.marks(.burst, progress: p).first?.mark { (from, to) } else { nil }
    }
    let early = try #require(spoke(0.1)), late = try #require(spoke(0.6))
    #expect(early.to > early.from && late.from > early.from && late.to > early.to)
    #expect(ClickEffect.marks(.burst, progress: 0.3).count == 8 && radii(ClickEffect.marks(.dot, progress: 0.3)).count == 1)
}

@Test func faiscasEOndasDesenhamNaCorEscolhidaNoLugarDoClique() {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    let events = [InputEvent(t: 1, x: 0.5, y: 0.5, kind: .down), InputEvent(t: 1.05, x: 0.5, y: 0.5, kind: .up)]
    let screen = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    func pixel(_ style: CursorStyle.ClickStyle, at t: Double, dx: Double, dy: Double) -> [UInt8] {  // saída 1080×1080
        var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
        edits.frame.spacing = Sides()
        (edits.cursor.visible, edits.cursor.clickEffect, edits.cursor.clickStyle, edits.cursor.clickColor) = (false, true, style, "#FF0000")
        let state = RenderState(info: info, events: events, edits: edits, sprites: [:])
        let image = FrameRenderer.image(screen: screen, camera: nil, at: t, size: CGSize(width: 1080, height: 1080), state: state)
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: 540 + dx, y: 540 - dy, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }
    // Faíscas a 30% (t = 1,18): traços de 27,7 a 40,2 do centro, a cada 45°; entre dois, a tela.
    #expect(pixel(.burst, at: 1.18, dx: 34, dy: 0)[0] > 200 && pixel(.burst, at: 1.18, dx: 24, dy: 24)[0] > 200)
    #expect(pixel(.burst, at: 1.18, dx: 31, dy: 13) == [0, 0, 255, 255] && pixel(.burst, at: 0.9, dx: 34, dy: 0) == [0, 0, 255, 255])
    // Ondas a 50% (t = 1,35): o primeiro anel, de 43,5 a 46,5, a meia opacidade.
    let wave = pixel(.ripple, at: 1.35, dx: 44, dy: 0)
    #expect(wave[0] > 80 && wave[2] < 200, "anel das ondas: \(wave)")
    #expect(pixel(.ripple, at: 1.35, dx: 0, dy: 0) == [0, 0, 255, 255])
}

@Test func efeitoDeCliqueSaiDoCursorDesenhadoQueAindaNaoChegou() throws {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    edits.frame.spacing = Sides()
    edits.cursor.smoothing = 1
    (edits.cursor.clickEffect, edits.cursor.clickStyle, edits.cursor.clickColor) = (true, .dot, "#FF0000")
    // O mouse pula do canto para o meio e clica na hora: o cursor suavizado ainda está a caminho.
    let events = [InputEvent(t: 0, x: 0.1, y: 0.1, kind: .move), InputEvent(t: 1, x: 0.5, y: 0.5, kind: .down),
                  InputEvent(t: 1.05, x: 0.5, y: 0.5, kind: .up)]
    let state = RenderState(info: info, events: events, edits: edits, sprites: [:])
    let drawn = state.cursor.state(at: 1)  // onde a ponta estava no instante do clique: o efeito nasce e fica ali
    let point = CGPoint(x: drawn.x * 1080, y: (1 - drawn.y) * 1080)  // origem embaixo
    try #require(hypot(point.x - 540, point.y - 540) > 120, "o cursor já chegou: o teste não separa os dois lugares")
    let screen = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    let image = FrameRenderer.image(screen: screen, camera: nil, at: 1.12, size: CGSize(width: 1080, height: 1080), state: state)
    func pixel(_ x: Double, _ y: Double) -> [UInt8] {
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }
    #expect(pixel(point.x - 20, point.y)[0] > 60, "à esquerda da ponta do cursor, o disco")  // a seta vai para a direita e para baixo
    #expect(pixel(540, 540) == [0, 0, 255, 255])  // no lugar real do clique, ainda nada
}

@Test func cursorSoRefazComSuavizacaoOuEsconderParadoOuDigitando() {
    let base = CursorStyle()
    func same(_ change: (inout CursorStyle) -> Void) -> Bool {
        var other = base
        change(&other)
        return CursorTrack.sameTrack(base, other)
    }
    #expect(same { $0.size = 3 } && same { $0.shape = .dot } && same { $0.clickEffect.toggle() }
            && same { $0.clickStyle = .burst } && same { $0.clickColor = "#FF0000" } && same { $0.visible.toggle() })
    #expect(!same { $0.smoothing = 0.1 } && !same { $0.hideWhenIdle.toggle() } && !same { $0.hideWhileTyping.toggle() })
}

@Test func bolhaSaiParaABordaOpostaNosFormatosHorizontalEVertical() throws {
    let layout = RenderLayout(output: CGSize(width: 1920, height: 1080), source: CGSize(width: 1920, height: 1080), style: FrameStyle())
    let upright = RenderLayout(output: CGSize(width: 1080, height: 1920), source: CGSize(width: 1920, height: 1080), style: FrameStyle())
    // Meio de um lado vai ao outro lado; topo e baixo trocam; o centro sobe; o canto troca pelo lado mais curto do vídeo.
    let wide: [GridPosition: GridPosition] = [.middleLeft: .middleRight, .middleRight: .middleLeft, .topCenter: .bottomCenter,
                                              .bottomCenter: .topCenter, .middleCenter: .topCenter, .topLeft: .bottomLeft,
                                              .topRight: .bottomRight, .bottomLeft: .topLeft, .bottomRight: .topRight]
    let uprightAways = wide.merging([.topLeft: .topRight, .topRight: .topLeft, .bottomLeft: .bottomRight, .bottomRight: .bottomLeft]) { $1 }
    for (layout, aways) in [(layout, wide), (upright, uprightAways)] {
        for (position, away) in aways {
            #expect(layout.bubbleRect(style: CameraStyle(position: position), zoom: 1, dodge: 1)
                    == layout.bubbleRect(style: CameraStyle(position: away), zoom: 1, dodge: 0), "\(position)")
        }
    }
    // A distância da borda multiplica a margem: em 0 a bolha encosta no canto, em 2 fica ao dobro; fora de 0...2, prende.
    let usual = layout.bubbleRect(style: CameraStyle(position: .bottomLeft), zoom: 1).origin
    #expect(usual.x > 0 && layout.bubbleRect(style: CameraStyle(position: .bottomLeft, edgeDistance: 0), zoom: 1).origin == .zero)
    #expect(layout.bubbleRect(style: CameraStyle(position: .bottomLeft, edgeDistance: 2), zoom: 1).origin == CGPoint(x: usual.x * 2, y: usual.y * 2))
    #expect(layout.bubbleRect(style: CameraStyle(position: .bottomLeft, edgeDistance: 9), zoom: 1).origin == CGPoint(x: usual.x * 2, y: usual.y * 2))
    #expect(try JSONDecoder().decode(CameraStyle.self, from: Data(#"{"edgeDistance":-3}"#.utf8)).edgeDistance == 0)
    #expect(try JSONDecoder().decode(CameraStyle.self, from: Data("{}".utf8)).edgeDistance == 1)  // edits.json de antes do campo

    let screen = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1920, height: 1920))
    let camera = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1280, height: 720))
    func pixel(_ image: CIImage, _ x: Double, _ y: Double) -> [UInt8] {
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }

    // Horizontal: bolha inferior direita sobe para superior direita quando o cursor entra ali, e depois volta.
    let wideInfo = RecordingInfo(createdAt: .now, duration: 5, pixelWidth: 1920, pixelHeight: 1080, pixelsPerPoint: 2,
                                 hasSystemAudio: false, hasMicrophone: false, hasCamera: true, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 5)], zoom: [])
    edits.frame.aspect = .auto
    edits.frame.spacing = Sides()
    edits.cursor.visible = false
    edits.cursor.smoothing = 0
    edits.camera.position = .bottomRight
    let events = [InputEvent(t: 0, x: 0.2, y: 0.5, kind: .move), InputEvent(t: 2, x: 0.95, y: 0.95, kind: .move),
                  InputEvent(t: 3, x: 0.2, y: 0.5, kind: .move)]
    let wideState = RenderState(info: wideInfo, events: events, edits: edits, sprites: [:])
    let wideSize = CGSize(width: 960, height: 540)
    let before = FrameRenderer.image(screen: screen, camera: camera, at: 1, size: wideSize, state: wideState)
    let during = FrameRenderer.image(screen: screen, camera: camera, at: 2.5, size: wideSize, state: wideState)
    let after = FrameRenderer.image(screen: screen, camera: camera, at: 4.5, size: wideSize, state: wideState)
    #expect(pixel(before, 888, 71)[1] > 200 && pixel(before, 888, 469)[0] > 200)
    #expect(pixel(during, 888, 71)[0] > 200 && pixel(during, 888, 469)[1] > 200)
    #expect(pixel(after, 888, 71)[1] > 200 && pixel(after, 888, 469)[0] > 200)

    // Vertical com bolha: a bolha no canto de cima, fora da área da tela.
    let tallInfo = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1080, pixelHeight: 1920, pixelsPerPoint: 2,
                                 hasSystemAudio: false, hasMicrophone: false, hasCamera: true, cursors: [])
    edits.frame.aspect = .vertical
    edits.frame.verticalLayout = .split
    edits.frame.fillsScreen = true
    edits.camera.position = .topLeft
    let tallState = RenderState(info: tallInfo, events: [InputEvent(t: 0, x: 0.05, y: 0.05, kind: .move)], edits: edits, sprites: [:])
    let tall = FrameRenderer.image(screen: screen, camera: camera, at: 1, size: CGSize(width: 540, height: 960), state: tallState)
    // A tela fica nos dois terços do meio: o mouse no topo dela não passa por baixo da bolha, que fica no canto.
    #expect(pixel(tall, 71, 889)[1] > 200 && pixel(tall, 71, 71)[1] < 150)

    // Dividido (o vertical com a câmera) não tem bolha para desviar: o terço da câmera continua inteiro no lugar.
    edits.frame.aspect = .vertical
    edits.frame.verticalLayout = .split
    edits.frame.fillsScreen = true
    let splitState = RenderState(info: wideInfo, events: events, edits: edits, sprites: [:])
    #expect(splitState.bubble.spans.isEmpty)
    let split = FrameRenderer.image(screen: screen, camera: camera, at: 2.5, size: CGSize(width: 540, height: 960), state: splitState)
    #expect(pixel(split, 500, 940)[1] > 200 && pixel(split, 40, 660)[1] > 200)
}

@Test func vozSemRuidoTemOMesmoTamanhoEEntraNoVideo() async throws {
    let (project, info) = try await syntheticProject(microphone: true)
    try await VoiceCleaner.prepare(project)
    let original = try AVAudioFile(forReading: project.microphoneURL).length
    let clean = try AVAudioFile(forReading: project.cleanMicrophoneURL).length
    // O atraso do filtro (~0,13 s) é descontado: nem sobra nem falta voz no fim.
    #expect(abs(clean - original) < 1024)
    try await AudioNormalizer.prepare(project.cleanMicrophoneURL, in: project)
    let normalized = project.microphone(denoised: true, normalized: true)
    #expect(normalized == project.normalizedURL(of: project.cleanMicrophoneURL))
    #expect(abs(try AVAudioFile(forReading: normalized).length - clean) < 1024)
    #expect(!FileManager.default.fileExists(atPath: project.folder.appending(path: "microphone-clean.partial.m4a").path))
    let edits = Edits(keep: [TimeRange(start: 0, end: info.duration)], zoom: [])
    let video = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
    #expect(try await video.composition.loadTracks(withMediaType: .audio).count == 1)
}

@Test(arguments: [8_000.0, 16_000, 24_000, 48_000])
func vozDeFoneBluetoothPassaPeloVolumePadraoEPeloIsolamento(rate: Double) async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "foca-voz-\(UUID().uuidString).foca")
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let project = Project(folder: folder)
    let frames = AVAudioFrameCount(rate * 2)
    try {  // o arquivo só fecha quando o AVAudioFile sai de cena
        let file = try AVAudioFile(forWriting: project.microphoneURL, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
        ])
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames)!
        buffer.frameLength = frames
        for i in 0..<Int(frames) { buffer.floatChannelData![0][i] = 0.2 * sin(Float(i) * 2 * .pi * 440 / Float(rate)) }
        try file.write(from: buffer)
    }()
    try await AudioNormalizer.prepare(project.microphoneURL, in: project)
    try await VoiceCleaner.prepare(project)
    for url in [project.normalizedURL(of: project.microphoneURL), project.cleanMicrophoneURL] {
        let length = try AVAudioFile(forReading: url).length
        #expect(abs(Double(length) / rate - 2) < 0.1, "\(url.lastPathComponent)")
    }
}

@Test func quadroCopiadoSaiNoTamanhoDaExportacaoAteNoFim() async throws {
    let (project, info) = try await syntheticProject(seconds: 2)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let video = try await EditedVideo.make(project: project, info: info, events: [],
                                           edits: Edits(keep: [TimeRange(start: 0, end: 2)], zoom: []))
    let size = video.outputSize(resolution: 720)
    let middle = try await video.still(atEdited: 1, resolution: 720)
    #expect(CGSize(width: middle.width, height: middle.height) == size)
    // No fim exato (a agulha parada depois de tocar tudo) não há quadro: sai o último, sem erro.
    let end = try await video.still(atEdited: 2, resolution: 720)
    #expect(end.width == middle.width)
}


@Test func vozDaAuraIgnoraORuidoSobeRapidoEDesceDevagar() {
    // Ruído baixo, meio segundo de fala, ruído de novo por 4 s.
    let rms: [Float] = Array(repeating: 0.01, count: 30) + Array(repeating: 0.3, count: 15) + Array(repeating: 0.01, count: 120)
    let pulse = VoicePulse(rms: rms)
    #expect(pulse.level(at: 0.5) == 0)                                         // o ruído da sala não pulsa
    #expect(abs(pulse.level(at: 40.0 / 30) - Double(VoicePulse.speech)) < 0.02)  // a fala típica no meio da escala
    #expect(pulse.level(at: 70.0 / 30) > 0.1)    // quase 1 s depois da fala, ainda acalmando, como água
    #expect(pulse.level(at: 160.0 / 30) < 0.02)  // e depois de uns 4 s, parada
    #expect(VoicePulse(rms: Array(repeating: 0.2, count: 10)).level(at: 0.1) == 0)  // sem variação: nada para pulsar
}

@Test func gritoPulsaMuitoMaisQueAFalaNormal() {
    // Fala normal quase o tempo todo e um grito curto, 18 dB acima: o grito chega no alto da escala, a fala fica no meio.
    let normal: Float = 0.04, shout = normal * pow(10, 18 / 20)
    let rms = Array(repeating: Float(0.003), count: 30) + Array(repeating: normal, count: 300) + Array(repeating: shout, count: 15)
    let pulse = VoicePulse(rms: rms)
    #expect(abs(pulse.level(at: 200.0 / 30) - Double(VoicePulse.speech)) < 0.02)
    #expect(pulse.level(at: 340.0 / 30) > 0.95)
}

@Test func liquidoDaAuraAndaMaisRapidoComAVoz() {
    let rms: [Float] = Array(repeating: 0.01, count: 60) + Array(repeating: 0.3, count: 60)
    let pulse = VoicePulse(rms: rms)
    let quiet = VoicePulse.travel(pulse, at: 1.5) - VoicePulse.travel(pulse, at: 0.5)
    let talking = VoicePulse.travel(pulse, at: 3.5) - VoicePulse.travel(pulse, at: 2.5)
    #expect(abs(quiet - VoicePulse.calm) < 0.01 && talking > 3 * quiet)
    #expect(VoicePulse.travel(pulse, at: 10) > VoicePulse.travel(pulse, at: 3.9))  // depois do fim, segue calmo
    #expect(VoicePulse.travel(nil, at: 2) == 2 * VoicePulse.calm)
}

@Test func orbeNaoPulaNemParaDeRepenteNumCorte() {
    // 2 s de sala, 2 s de fala, 6 s de sala. O vídeo editado é a fala e, colado nela, o fim da sala (de 8 a 10 s).
    let rms: [Float] = Array(repeating: 0.01, count: 60) + Array(repeating: 0.3, count: 60) + Array(repeating: 0.01, count: 180)
    let pulse = VoicePulse(rms: rms)
    let edited = pulse.edited([TimeRange(start: 2, end: 4), TimeRange(start: 8, end: 10)])
    #expect(pulse.level(at: 8.1) < 0.02)  // na gravação, ali a voz já tinha acalmado
    // No vídeo editado o corte cai em 2 s: o orbe vinha falando e acalma devagar, sem cair de uma vez.
    #expect(edited.level(at: 1.9) > 0.4 && edited.level(at: 2.1) > 0.3 && edited.level(at: 3.9) < 0.1)
    // O líquido segue do ponto em que estava: em 0,2 s não anda mais do que andaria falando alto.
    let step = VoicePulse.travel(edited, at: 2.1) - VoicePulse.travel(edited, at: 1.9)
    #expect(step > 0 && step < 0.2 * (VoicePulse.calm + VoicePulse.stir))
    #expect(pulse.edited([TimeRange(start: 0, end: 10)]).levels == pulse.levels)  // sem cortes, é a mesma voz
    // No dobro da velocidade, a fala dura a metade.
    let fast = pulse.edited([TimeRange(start: 0, end: 10, speed: 2)])
    #expect(fast.levels.count == 150 && fast.level(at: 1.4) > 0.3 && fast.level(at: 0.5) == 0)
}

/// Um pixel do quadro (origem embaixo), para os testes do orbe.
private func pixel(_ image: CIImage, _ x: Double, _ y: Double) -> [UInt8] {
    var rgba = [UInt8](repeating: 0, count: 4)
    RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                format: .RGBA8, colorSpace: RenderContext.colorSpace)
    return rgba
}

@Test func orboApareceNoCantoSobreATelaEmGravacaoSemCamera() {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1600, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    edits.frame.background = .color("#000000")
    edits.cursor.visible = false
    edits.camera.look = .orb
    edits.camera.position = .bottomRight
    let events = [InputEvent(t: 0, x: 0.5, y: 0.5, kind: .move)]
    let state = RenderState(info: info, events: events, edits: edits, sprites: [:])
    #expect(state.shot(atEdited: 1) == .orb)
    let screen = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 1600, height: 1000))
    let size = CGSize(width: 800, height: 500)
    // O orbe (laranja, não o azul da tela) no meio da bolha do canto de baixo à direita; longe dele, a tela.
    let image = FrameRenderer.image(screen: screen, camera: nil, at: 1, size: size, state: state, shot: .orb)
    let corner = state.scene(size, .orb).layout.bubbleRect(style: state.cameraStyle, zoom: 1)
    #expect(pixel(image, corner.midX, corner.midY)[0] > 100)  // a tela é azul pura (vermelho 0): ali está o orbe
    #expect(pixel(image, 100, 400)[0] < 20)
    // Ocultar: só a tela.
    edits.camera.look = .hidden
    #expect(RenderState(info: info, events: events, edits: edits, sprites: [:]).shot(atEdited: 1) == .screen)
    // No vertical o orbe fica no terço de cima, onde estaria a câmera.
    edits.camera.look = .orb
    edits.frame.aspect = .vertical
    edits.frame.verticalLayout = .split
    edits.frame.fillsScreen = true
    let vertical = RenderState(info: info, events: events, edits: edits, sprites: [:])
    let tall = CGSize(width: 450, height: 800)
    let top = vertical.scene(tall, .orb).layout
    #expect(vertical.shot(atEdited: 1) == .orb && top.cameraArea != nil)
    let portrait = FrameRenderer.image(screen: screen, camera: nil, at: 1, size: tall, state: vertical, shot: .orb)
    #expect(pixel(portrait, top.cameraArea!.midX, top.cameraArea!.midY)[0] > 100)
}

@Test func aparenciaDoApresentadorDecideQuemApareceEOTrechoGanha() {
    let info = RecordingInfo(createdAt: .now, duration: 6, pixelWidth: 1600, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: true, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 2), TimeRange(start: 2, end: 4), TimeRange(start: 4, end: 6)], zoom: [])
    edits.setSource(.camera, true, clip: 1, hasCamera: true)    // o segundo trecho liga a câmera à mão
    edits.setSource(.screen, false, clip: 2, hasCamera: true)   // o terceiro tira a tela, o que liga a câmera nele
    func shots(_ look: CameraStyle.Look, track: Bool = true) -> [Shot] {
        var e = edits
        e.camera.look = look
        if !track { e.setSource(.camera, false, hasCamera: true) }
        let state = RenderState(info: info, events: [], edits: e, sprites: [:])
        return [1, 3, 5].map { state.shot(atEdited: $0) }
    }
    // Padrão e Desfoque: a bolha, e só a câmera onde a tela sai.
    #expect(shots(.standard) == [.bubble, .bubble, .camera] && shots(.soft) == [.bubble, .bubble, .camera])
    // Ocultar e Orbe tiram a câmera do vídeo todo, menos onde o trecho a liga.
    #expect(shots(.hidden) == [.screen, .bubble, .camera] && shots(.orb) == [.orb, .bubble, .camera])
    // A faixa desligada ganha da regra global, e o trecho ganha da faixa.
    #expect(shots(.standard, track: false) == [.screen, .bubble, .camera])
    // Com a tela desligada na faixa, Ocultar e Orbe não esvaziam o vídeo: fica só a câmera.
    var onlyCamera = edits
    onlyCamera.camera.look = .hidden
    onlyCamera.setSource(.screen, false, hasCamera: true)
    #expect(onlyCamera.cameraInTrack(hasCamera: true) && onlyCamera.isOn(.camera, atEdited: 1, hasCamera: true))
    #expect(!onlyCamera.isOn(.screen, atEdited: 1, hasCamera: true))
    // A câmera automática não age com a câmera escondida.
    edits.autoCamera = true
    edits.keep[0].still = true
    edits.camera.look = .hidden
    #expect(!edits.isOn(.camera, atEdited: 1, hasCamera: true))
    edits.camera.look = .standard
    #expect(edits.isOn(.camera, atEdited: 1, hasCamera: true) && !edits.isOn(.screen, atEdited: 1, hasCamera: true))
}

@Test func gravacaoSoDaCameraSempreMostraACamera() {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1600, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: true, cursors: [], kind: .camera)
    var edits = Edits.initial(info: info, events: [])
    for look in CameraStyle.Look.allCases {  // nem Ocultar nem o orbe valem: a câmera é o vídeo
        edits.camera.look = look
        for visual: Set<Edits.Source> in [[.screen, .camera], [.camera], [.screen], []] {
            edits.shown = visual.union([.system, .microphone])
            let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
            #expect(state.shot(atEdited: 1) == .camera)
        }
    }
}

@Test func videoSempreMostraATelaOuACamera() {
    typealias Case = (camera: Bool, microphone: Bool, kind: RecordingInfo.Kind?)
    let recordings: [Case] = [(false, false, .screen), (false, true, .screen), (true, false, .screen), (true, true, nil),
                              (true, true, .window), (true, true, .camera), (true, false, .camera)]
    let choices: [Bool?] = [nil, true, false]
    var seen = Set<String>()
    for (camera, microphone, kind) in recordings {
        let info = RecordingInfo(createdAt: .now, duration: 10, pixelWidth: 1600, pixelHeight: 1000, pixelsPerPoint: 2,
                                 hasSystemAudio: false, hasMicrophone: microphone, hasCamera: camera, cursors: [], kind: kind)
        for look in CameraStyle.Look.allCases {
            for visual: Set<Edits.Source> in [[.screen, .camera], [.camera], [.screen], []] {
                for (screen, cam) in choices.flatMap({ s in choices.map { (s, $0) } }) {
                    for autoCamera in [false, true] {
                        for aspect in FrameStyle.Aspect.allCases {
                            var edits = Edits(keep: [TimeRange(start: 0, end: 5), TimeRange(start: 5, end: 10)], zoom: [])
                            edits.camera.look = look
                            edits.shown = visual.union([.system, .microphone])
                            edits.autoCamera = autoCamera
                            edits.frame.aspect = aspect
                            edits.frame.verticalLayout = .split  // o dividido é o plano que só ele tem
                            // Mesmo à mão (edits.json escrito por agente), a escolha do trecho não pode deixar o vídeo vazio.
                            if let screen { edits.keep[1].sources[.screen] = screen }
                            if let cam { edits.keep[1].sources[.camera] = cam }
                            // A tela parada no segundo trecho: a câmera automática o assume.
                            edits.keep[1].still = true
                            let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
                            for t in [2.5, 7.5] {
                                let shot = state.shot(atEdited: t)
                                seen.insert("\(shot)")
                                // Só a câmera de verdade aparece como câmera ou bolha; o orbe só enfeita a tela e só quando escolhido.
                                if [.camera, .bubble, .split].contains(shot) { #expect(camera, "\(shot) sem câmera gravada") }
                                if shot == .orb { #expect(edits.presenter(info) == .orb && kind != .camera, "orbe sem ser escolhido") }
                                if kind == .camera { #expect(shot == .camera) }
                                if !camera { #expect(shot == .screen || shot == .orb) }
                            }
                        }
                    }
                }
            }
        }
    }
    #expect(seen == ["screen", "bubble", "split", "camera", "orb"])  // o varrido passou por todos os planos
}

@Test func bolhaVaiAtrasDoRostoSoComAChaveLigada() {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1600, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: true, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    edits.cursor.visible = false
    edits.camera.mirror = false
    // Câmera larga: até x = 1000 vermelha, depois verde; o rosto parado no verde. O corte quadrado (900 de lado) vai
    // até o centro em 1150, no limite do quadro.
    let camera = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 900))
        .composited(over: CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1600, height: 900)))
    let face = FacePath(FaceTrack(points: [FaceTrack.Point(t: 0, x: 0.9, y: 0.5)]), duration: 4)
    let screen = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 1600, height: 1000))
    let size = CGSize(width: 800, height: 500)
    func middle(follow: Bool) -> [UInt8] {
        edits.camera.followFace = follow
        let state = RenderState(info: info, events: [InputEvent(t: 0, x: 0.5, y: 0.5, kind: .move)], edits: edits, sprites: [:], face: face)
        let image = FrameRenderer.image(screen: screen, camera: camera, at: 2, size: size, state: state, shot: .bubble)
        let rect = state.scene(size, .bubble).layout.bubbleRect(style: state.cameraStyle, zoom: 1)
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: rect.midX, y: rect.midY, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }
    let followed = middle(follow: true), centered = middle(follow: false)
    #expect(followed[1] > 200 && followed[0] < 50)   // o rosto (verde) no meio da bolha
    #expect(centered[0] > 200 && centered[1] < 50)   // desligado: o meio do quadro (vermelho)
}

@Test func volumeDoTrechoMudaNaEmendaComRampaCurta() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 2), TimeRange(start: 5, end: 7)], zoom: [])
    edits.setVolume(.microphone, 0.3, clip: 1)
    let curve = EditedVideo.volumeCurve(volume: 1, start: 0, end: 4, fadeIn: 0, fadeOut: 0, muted: [],
                                        steps: edits.volumeSteps(.microphone))
    func at(_ t: Double) -> Float {  // o volume em `t`, interpolado como a mixagem faz
        guard let i = curve.lastIndex(where: { $0.t <= t }), i + 1 < curve.count else { return curve.last!.v }
        let a = curve[i], b = curve[i + 1]
        return a.v + (b.v - a.v) * Float((t - a.t) / (b.t - a.t))
    }
    #expect(at(1) == 1 && abs(at(3) - 0.3) < 1e-6)
    #expect(at(1.98) < 1 && at(1.98) > 0.3)  // a rampa antes da emenda, sem estalo
    #expect(!EditedVideo.needsRebuild(from: Edits(keep: edits.keep.map { var c = $0; c.volumes = [:]; return c }, zoom: []),
                                      to: Edits(keep: edits.keep, zoom: [])))  // volume só mexe na mixagem
}

@Test func orboNaoVazaLinhasParaForaDele() {
    // O Core Image pede um pixel a mais em volta e estica essa beira: um orbe que vaza nela desenha uma cruz pelo centro.
    let orb = AudioOrb.image(size: 280, colors: ["#FFC48A", "#E2562B"], time: 3, voice: 0.5, spoken: 1)
    let background = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: CGRect(x: 0, y: 0, width: 600, height: 600))
    let image = orb.transformed(by: CGAffineTransform(translationX: 100, y: 100)).composited(over: background)
    let cg = RenderContext.shared.createCGImage(image, from: CGRect(x: 0, y: 0, width: 600, height: 600))!
    let pixels = CFDataGetBytePtr(cg.dataProvider!.data)!
    let centerRow = 600 - 1 - 240  // a linha do meio do orbe, longe dele (x = 20)
    #expect(pixels[centerRow * cg.bytesPerRow + 20 * 4] == 128)
    #expect(pixels[(600 - 1 - 240) * cg.bytesPerRow + 240 * 4 + 3] == 255)  // e o orbe está lá
}

@Test func soloNoVerticalVaiDaLarguraDoQuadroAteAAlturaDele() {
    let area = CGRect(x: 0, y: 0, width: 1080, height: 1920), camera = CGSize(width: 1920, height: 1080)
    #expect(FrameRenderer.soloRect(size: 0, camera: camera, in: area) == CGRect(x: 0, y: 656, width: 1080, height: 608))  // 16:9 na largura, no meio
    #expect(FrameRenderer.soloRect(size: 1, camera: camera, in: area) == area)  // o 9:16 inteiro, como antes
    #expect(FrameRenderer.soloRect(size: 0.5, camera: camera, in: area) == CGRect(x: 0, y: 328, width: 1080, height: 1264))
    #expect(FrameRenderer.soloRect(size: 7, camera: camera, in: area) == area)  // fora de 0...1 não passa do quadro
}

// MARK: - Teclas na tela

extension KeystrokeTrack {
    /// O texto da pílula mais nova; nil sem nenhuma.
    fileprivate func text(at t: Double) -> String? { shown(at: t).first?.text }
}

private func stroke(_ t: Double, _ label: String, _ modifiers: String? = nil) -> InputEvent {
    InputEvent(t: t, x: 0.5, y: 0.5, kind: .key, keyLabel: label, modifiers: modifiers)
}

@Test func previaDasTeclasUsaAsDaGravacaoEAAmostraSoSemNenhuma() {
    let style = KeystrokeStyle()
    let track = KeystrokeTrack(events: [stroke(1, "K", "⌘")], style: style)
    #expect(track.preview(at: 1.2, sample: true, style: style) == track.shown(at: 1.2))  // com tecla à vista, ela
    #expect(track.preview(at: 60, sample: true, style: style) == KeystrokeTrack.sample(style))
    #expect(track.preview(at: 60, sample: false, style: style).isEmpty)
}

@Test func atalhoViraPilulaFicaUmSegundoEMeioEDepoisSomeComFade() {
    let style = KeystrokeStyle(), end = 1 + style.linger
    let track = KeystrokeTrack(events: [stroke(1, "K", "⌘")], style: style)
    #expect(track.shown(at: 0.9).isEmpty)
    #expect(track.text(at: 1) == "⌘K" && track.shown(at: 2.4).first?.opacity == 1)
    let fading = track.shown(at: end + style.fadeDuration / 2).first
    #expect(fading?.text == "⌘K" && abs((fading?.opacity ?? 0) - 0.5) < 1e-9)
    #expect(track.shown(at: end + style.fadeDuration + 1e-9).isEmpty)
}

@Test func mesmoAtalhoEmSequenciaRapidaJuntaNumaPilulaComContador() {
    let track = KeystrokeTrack(events: [stroke(1, "Z", "⌘"), stroke(1.5, "Z", "⌘"), stroke(2, "Z", "⌘"),
                                        stroke(3.5, "Z", "⌘"), stroke(3.7, "Y", "⌘")], style: KeystrokeStyle())
    #expect(track.text(at: 1.2) == "⌘Z")
    #expect(track.text(at: 2.1) == "⌘Z ×3")
    #expect(track.text(at: 3.6) == "⌘Z")   // passou de 1 s: começa de novo
    #expect(track.text(at: 3.8) == "⌘Y")   // outro atalho: outra pílula, que fica por cima
}

@Test func cincoAtalhosSeguidosMostramSoTresComOpacidadeQueCai() {
    let events = ["A", "B", "C", "D", "E"].enumerated().map { stroke(1 + 0.3 * Double($0.offset), $0.element, "⌘") }
    let stack = KeystrokeTrack(events: events, style: KeystrokeStyle()).shown(at: 2.6)  // o deslize da última já acabou
    #expect(stack.map(\.text) == ["⌘E", "⌘D", "⌘C"])
    #expect(stack.map(\.position) == [0, 1, 2])
    #expect(zip(stack.map(\.opacity), [1, 0.8, 0.4]).allSatisfy { abs($0 - $1) < 1e-9 })
}

@Test func cadaPilulaDaPilhaSomeNoSeuTempoSemMexerNasOutras() {
    let events = [stroke(1, "A", "⌘"), stroke(1.5, "B", "⌘"), stroke(2, "C", "⌘")]
    let track = KeystrokeTrack(events: events, style: KeystrokeStyle())  // cada uma vive 1,5 s e some em 0,3 s
    #expect(track.shown(at: 2.6).map(\.text) == ["⌘C", "⌘B", "⌘A"])
    let fading = track.shown(at: 2.65).last
    #expect(abs((fading?.opacity ?? 0) - 0.4 * 0.5) < 1e-9)  // a da posição vezes a do fade, na metade dele
    let later = track.shown(at: 2.85)  // a mais velha já sumiu; as outras ficam onde estão
    #expect(later.map(\.text) == ["⌘C", "⌘B"] && later.map(\.position) == [0, 1])
    #expect(track.shown(at: 3.35).map(\.text) == ["⌘C"])
    #expect(track.shown(at: 3.85).isEmpty)
}

@Test func pilulaNovaEmpurraAsOutrasUmLugarEmMeioSegundoFracionadoSemPular() {
    let track = KeystrokeTrack(events: [stroke(1, "A", "⌘"), stroke(2, "B", "⌘")], style: KeystrokeStyle())
    func older(_ t: Double) -> KeystrokeTrack.Pill? { track.shown(at: t).last }
    #expect(older(1.5)?.position == 0)
    #expect(track.shown(at: 2).map(\.position) == [0, 0])  // acabou de chegar: ainda não saiu do lugar
    let halfway = older(2.1)  // ease-out: na metade do tempo já andou mais da metade
    #expect(halfway.map { $0.position > 0.5 && $0.position < 1 } == true && halfway.map { $0.opacity > 0.8 && $0.opacity < 1 } == true)
    #expect(older(2.2)?.position == 1 && older(2.4)?.position == 1)
    #expect(track.shown(at: 2.1).first?.position == 0)  // a nova fica na âncora
}

private func caret(_ t: Double) -> InputEvent { InputEvent(t: t, x: 0.5, y: 0.5, kind: .caret) }

@Test func atalhosETeclasEspeciaisAparecemEOTextoSemContextoNao() {
    // Sem caret nem papel de clique (sem Acessibilidade) não se sabe se era texto: letra, com ou sem ⇧ ou ⌥, fica escondida.
    let events = [stroke(1, "a"), stroke(1.1, "B", "⇧"), stroke(1.2, "é", "⌥"), stroke(2, KeyLabel.space), stroke(4, "↩"), stroke(6, "⎋"),
                  stroke(8, "⌫"), stroke(10, "⇥"), stroke(12, "⌦"), stroke(14, "←", "⇧"), stroke(16, "F5"), stroke(18, "c", "⌃⇧"),
                  stroke(20, "A", "⇧⌘"), stroke(22, KeyLabel.space, "⇧"), stroke(24, "?", "⇧⌘")]
    let track = KeystrokeTrack(events: events, style: KeystrokeStyle())
    #expect(track.shown(at: 1.3).isEmpty)
    #expect([2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24].map { track.text(at: $0 + 0.1) }
        == ["␣", "↩", "⎋", "⌫", "⇥", "⌦", "⇧←", "F5", "⌃⇧C", "⇧⌘A", "␣", "⇧⌘?"])
}

@Test func letraNoCampoDeTextoEhTextoEForaDeleEhAtalhoDoApp() {
    // O caret anda logo depois da tecla quando ela cai num campo de texto (e fica valendo uns segundos, como no zoom).
    let events = [stroke(10, "a"), caret(10.06), stroke(20, "C", "⇧"), caret(20.06), stroke(30, "k"), stroke(40, "K", "⇧"),
                  stroke(50, "?", "⇧"), stroke(60, "é", "⌥"), caret(60.05), stroke(62, "´", "⌥"), stroke(70, "E", "⌥"),
                  stroke(80, KeyLabel.space)]
    let track = KeystrokeTrack(events: events, style: KeystrokeStyle())
    #expect(track.shown(at: 10.1).isEmpty && track.shown(at: 20.1).isEmpty)  // ⇧C só para a maiúscula: texto
    #expect(track.text(at: 30.1) == "K" && track.text(at: 40.1) == "⇧K" && track.text(at: 50.1) == "?")  // sem caret: atalho do app
    #expect(track.shown(at: 60.1).isEmpty && track.shown(at: 62.1).isEmpty)  // ⌥ no campo é caractere; o caret de 2 s atrás ainda vale
    #expect(track.text(at: 70.1) == "⌥E" && track.text(at: 80.1) == "␣")  // ⌥ fora do campo é atalho; o espaço sempre aparece
}

@Test func letrasEmRajadaSaoDigitacaoMesmoSemCaretLido() {
    let known = InputEvent(t: 0, x: 0.5, y: 0.5, kind: .down, role: "AXGroup")  // gravada com Acessibilidade, sem caret: fora de campo
    let events = [known, stroke(1, "o"), stroke(1.15, "l"), stroke(1.3, "á"), stroke(5, "j"), stroke(8, "K", "⌘")]
    let track = KeystrokeTrack(events: events, style: KeystrokeStyle())
    #expect(track.shown(at: 1.4).isEmpty)
    #expect(track.text(at: 5.1) == "J" && track.text(at: 8.1) == "⌘K")
}

@Test func mesmaTeclaRepetidaViraContadorQueOTextoNaoQuebra() {
    let backspaces = (0..<10).map { stroke(1 + 0.1 * Double($0), "⌫") }
    let track = KeystrokeTrack(events: backspaces + [stroke(2.5, "⌫"), stroke(2.7, "←"), stroke(2.9, "⌫")], style: KeystrokeStyle())
    #expect(track.shown(at: 1.95).map(\.text) == ["⌫ ×10"])
    #expect(track.text(at: 2.6) == "⌫ ×11")  // a menos de `lineBreakDelay` da anterior: ainda junta
    #expect(track.shown(at: 3).map(\.text) == ["⌫", "←", "⌫ ×11"])  // outra tecla no meio recomeça
    // Espaço entre palavras digitadas: as letras não aparecem e não quebram a contagem.
    let words = "olá mundo bom".enumerated().map { stroke(10 + 0.1 * Double($0.offset), $0.element == " " ? KeyLabel.space : String($0.element)) }
    #expect(KeystrokeTrack(events: words, style: KeystrokeStyle()).shown(at: 11.4).map(\.text) == ["␣ ×2"])
    let slow = KeystrokeTrack(events: [stroke(1, "Z", "⌘"), stroke(2.5, "Z", "⌘")], style: KeystrokeStyle(lineBreakDelay: 2))
    #expect(slow.text(at: 2.6) == "⌘Z ×2")  // a junção é a do estilo
}

@Test func teclaSemRotuloNuncaApareceNemQuebraOContador() {
    let track = KeystrokeTrack(events: [stroke(1, "K", "⌘"), InputEvent(t: 1.2, x: 0, y: 0, kind: .key), stroke(1.4, "K", "⌘"),
                                        InputEvent(t: 5, x: 0, y: 0, kind: .key)], style: KeystrokeStyle())
    #expect(track.shown(at: 1.5).map(\.text) == ["⌘K ×2"])
    #expect(track.shown(at: 5.1).isEmpty)
}

@Test func osTemposDaPilulaVemDoEstilo() {
    let events = [stroke(1, "Z", "⌘"), stroke(1.5, "Z", "⌘")]
    #expect(KeystrokeTrack(events: events, style: KeystrokeStyle()).text(at: 1.6) == "⌘Z ×2")
    let quick = KeystrokeTrack(events: events, style: KeystrokeStyle(lineBreakDelay: 0.4))
    #expect(quick.shown(at: 1.6).map(\.text) == ["⌘Z", "⌘Z"])  // passou da junção: outra pílula
    let style = KeystrokeStyle(linger: 0.5, fadeDuration: 0)
    let cut = KeystrokeTrack(events: [stroke(1, "K", "⌘")], style: style)
    #expect(cut.shown(at: 1.49).first?.opacity == 1 && cut.shown(at: 1.5).isEmpty)  // sem sumiço, some na hora
    let fade = KeystrokeTrack(events: [stroke(1, "K", "⌘")], style: KeystrokeStyle(linger: 0.5, fadeDuration: 1))
    #expect(abs((fade.shown(at: 2).first?.opacity ?? 0) - 0.5) < 1e-9)
    #expect(KeystrokeTrack.sameTrack(style, KeystrokeStyle(size: 2, position: .topLeft, linger: 0.5, fadeDuration: 0)))
    #expect(!KeystrokeTrack.sameTrack(style, KeystrokeStyle(linger: 0.5, fadeDuration: 0, showClicks: true)))
}

@Test func cliquesViramPilulaSoQuandoLigadosEOTextoNaoTrocaAPilula() {
    func click(_ t: Double, clicks: Int? = 1, _ modifiers: String? = nil) -> InputEvent {
        InputEvent(t: t, x: 0.5, y: 0.5, kind: .down, clicks: clicks, modifiers: modifiers)
    }
    let events = [click(1), click(2, clicks: 2), click(3, "⌘"), click(5, clicks: 3), stroke(6, "a"), click(7, clicks: nil)]
    #expect(KeystrokeTrack(events: events, style: KeystrokeStyle()).shown(at: 1.1).isEmpty)  // desligado: nenhuma
    let track = KeystrokeTrack(events: events, style: KeystrokeStyle(showClicks: true))  // o "a" é texto e não entra; o clique sim
    #expect(track.text(at: 1.1) == "Click" && track.text(at: 2.1) == "Double Click")
    #expect(track.text(at: 3.1) == "⌘ Click")
    #expect(track.text(at: 5.1) == "Triple Click" && track.text(at: 6.1) == "Triple Click")  // o "a" não troca a pílula
    #expect(track.text(at: 7.1) == "Click")
    let again = KeystrokeTrack(events: [click(1), click(1.5)], style: KeystrokeStyle(showClicks: true))  // clique repetido também conta
    #expect(again.shown(at: 1.6).map(\.text) == ["Click ×2"])
}

@Test func corDaPilulaVemDoEstiloComAlfa() throws {
    let red = try #require(CIColor(hex: "#FF000080")), opaque = try #require(CIColor(hex: "#00FF00"))
    #expect(red.red == 1 && red.green == 0 && abs(red.alpha - 128.0 / 255) < 1e-9 && opaque.green == 1 && opaque.alpha == 1)
    #expect(CIColor(hex: "#FF00") == nil && CIColor(hex: "azul") == nil)
    func pixel(_ bezel: String) throws -> [UInt8] {  // o meio da borda esquerda da pílula, antes da letra
        let image = try #require(KeystrokePill.images("W", bezelColor: bezel, textColor: "#FFFFFFFF", fontSize: 40)).pill
        let data = try #require(image.dataProvider?.data) as Data
        let (x, y) = (Int(KeystrokePill.padding(fontSize: 40)) + 4, image.height / 2)
        return Array(data[(y * image.bytesPerRow + x * 4)..<(y * image.bytesPerRow + x * 4 + 4)])
    }
    let solid = try pixel("#FF0000FF"), clear = try pixel("#FF000000")
    #expect(solid[3] == 255 && solid[0] > 200 && solid[1] < 60)
    #expect(clear[3] < 10)
}

@Test func formaDaPilulaTemCantoDe28PorCentoDaAlturaEUmaTeclaFicaQuadrada() throws {
    let rect = CGRect(x: 10, y: 20, width: 200, height: 100)
    let shape = KeystrokePill.shape(rect)
    #expect(shape.boundingBox == rect)
    #expect(!shape.contains(CGPoint(x: 10 + 6, y: 20 + 6)) && shape.contains(CGPoint(x: 10 + 10, y: 20 + 10)))  // fora e dentro do arco de raio 28
    let one = KeystrokePill.size(textWidth: 10, textHeight: 40, fontSize: 40), long = KeystrokePill.size(textWidth: 400, textHeight: 40, fontSize: 40)
    #expect(one.width == one.height && long.width > long.height && long.height == one.height)
    let masks = try #require(KeystrokePill.images("↩", bezelColor: "#000000BF", textColor: "#FFFFFFFF", fontSize: 40))
    #expect(masks.mask.width == masks.pill.width && masks.mask.height == masks.pill.height)
}

@Test func pilulaDaTeclaApareceNoQuadroNoLugarEscolhidoESomeSemEla() {
    let info = RecordingInfo(createdAt: .now, duration: 10, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: [])
    edits.frame.spacing = Sides()
    edits.cursor.visible = false
    edits.keystrokes.visible = true  // vêm desligadas por padrão
    (edits.keystrokes.position, edits.keystrokes.edgeDistance) = (.bottomCenter, 1)  // o lugar que as contas abaixo esperam
    let events = [stroke(1, "K", "⌘")]
    let screen = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    func green(_ edits: Edits, at time: Double, x: Double, y: Double) -> UInt8 {  // y com origem em cima
        let state = RenderState(info: info, events: events, edits: edits, sprites: [:])
        let image = FrameRenderer.image(screen: screen, camera: nil, at: time, size: CGSize(width: 500, height: 500), state: state)
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: 500 - y - 1, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba[1]
    }
    // Embaixo no centro: o lado esquerdo da pílula, antes da letra sobre a tela verde.
    #expect(green(edits, at: 1.1, x: 233, y: 455) < 200)  // o preto a 75% misturado em luz linear: ~125, longe dos 255 da tela
    #expect(green(edits, at: 1.1, x: 250, y: 100) == 255)  // fora da pílula, só a tela
    #expect(green(edits, at: 5, x: 233, y: 455) == 255)    // sem tecla recente
    edits.keystrokes.visible = false
    #expect(green(edits, at: 1.1, x: 233, y: 455) == 255)
    edits.keystrokes = KeystrokeStyle(visible: true, position: .topLeft)
    #expect(green(edits, at: 1.1, x: 233, y: 455) == 255)  // em cima à esquerda, não embaixo
}

@Test func amostraDasTeclasMostraTresPilulasComOAtalhoCompletoPorCima() {
    func texts(_ style: KeystrokeStyle) -> [String] { KeystrokeTrack.sample(style).map(\.text) }
    for clicks in [true, false] {
        let stack = KeystrokeTrack.sample(KeystrokeStyle(showClicks: clicks))
        #expect(stack.count == 3 && stack.first?.text == "⌃⌥⇧⌘P" && stack.map(\.position) == [0, 1, 2])
        #expect(zip(stack.map(\.opacity), [1, 0.8, 0.4]).allSatisfy { abs($0 - $1) < 1e-9 })
    }
    #expect(texts(KeystrokeStyle()) == ["⌃⌥⇧⌘P", "⌘A", "⌫ ×3"])
    #expect(texts(KeystrokeStyle(showClicks: true)) == ["⌃⌥⇧⌘P", "Click", "⌘A"])
    // A amostra é parada: a permanência curta e a junção mais curta ou mais longa não a mudam.
    #expect(texts(KeystrokeStyle(lineBreakDelay: 0.2, linger: 0.5, fadeDuration: 0)) == ["⌃⌥⇧⌘P", "⌘A", "⌫ ×3"])
    #expect(texts(KeystrokeStyle(lineBreakDelay: 3)) == ["⌃⌥⇧⌘P", "⌘A", "⌫ ×3"])
}

@Test func amostraDasTeclasApareceNoQuadroSemTeclasNaGravacaoESoQuandoPedida() {
    let info = RecordingInfo(createdAt: .now, duration: 10, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: [])
    edits.frame.spacing = Sides()
    edits.cursor.visible = false
    edits.keystrokes.visible = true  // vêm desligadas por padrão
    (edits.keystrokes.position, edits.keystrokes.edgeDistance) = (.bottomCenter, 1)  // o lugar que a conta abaixo espera
    let screen = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    func dimmed(_ edits: Edits, sample: Bool) -> Bool {  // alguma parte da pílula, embaixo no centro, escurece o verde
        let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
        let image = FrameRenderer.image(screen: screen, camera: nil, at: 5, size: CGSize(width: 500, height: 500), state: state, sampleKeys: sample)
        var rgba = [UInt8](repeating: 0, count: 4 * 100)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 400, bounds: CGRect(x: 200, y: 500 - 455 - 1, width: 100, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return stride(from: 1, to: rgba.count, by: 4).contains { rgba[$0] < 200 }
    }
    #expect(dimmed(edits, sample: true))
    #expect(!dimmed(edits, sample: false))
    edits.keystrokes.visible = false
    #expect(!dimmed(edits, sample: true))  // "Mostrar teclas" desligado: nem a amostra
}

@Test func pilhaNoTopoMantemAMaisVelhaEmCimaEAsNovasDescem() {
    let pill = { (position: Double, life: Double) in KeystrokeTrack.Pill(text: "⌘K", opacity: 1, position: position, life: life) }
    // Três paradas: a mais velha (posição 2) na borda, a mais nova dois lugares abaixo.
    #expect(KeystrokeTrack.slotsBelowTop([pill(0, 1), pill(1, 1), pill(2, 1)]) == [2, 1, 0])
    // Chegando a quarta no meio do deslize: as de baixo sobem junto com a que sai por cima.
    #expect(KeystrokeTrack.slotsBelowTop([pill(0, 1), pill(0.5, 1), pill(1.5, 1), pill(2.5, 1)]) == [2, 1.5, 0.5, -0.5])
    // A mais velha sumindo pelo tempo: as outras sobem com o fade dela, sem pular.
    #expect(KeystrokeTrack.slotsBelowTop([pill(0, 1), pill(1, 1), pill(2, 0.5)]) == [1.5, 0.5, -0.5])
    #expect(KeystrokeTrack.slotsBelowTop([pill(0, 1)]) == [0])
}

// MARK: - Cena

private func rgba(_ image: CIImage, _ x: Double, _ y: Double) -> [UInt8] {  // origem embaixo
    var rgba = [UInt8](repeating: 0, count: 4)
    RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                                format: .RGBA8, colorSpace: RenderContext.colorSpace)
    return rgba
}

@Test func espacamentoDeCemPorCentoEVinteDoQuadroEmCadaLado() {
    let output = CGSize(width: 1920, height: 1080), source = CGSize(width: 2560, height: 1600)
    var style = FrameStyle()
    style.spacing = Sides(top: 0.5, bottom: 0.5, left: 1, right: 0)
    let inset = RenderLayout.insets(style.spacing, in: output)
    #expect(inset.left == 384 && inset.right == 0 && inset.top == 108 && inset.bottom == 108)  // 20% da largura; 10% da altura
    // O vídeo encolhe na área que sobra, sem mudar de proporção, centrado nela.
    let layout = RenderLayout(output: output, source: source, style: style)
    let area = CGRect(x: 384, y: 108, width: 1536, height: 864)
    #expect(layout.screen.width <= area.width + 1 && layout.screen.height <= area.height + 1)
    #expect(abs(layout.screen.width / layout.screen.height - 1.6) < 0.01)
    #expect(abs(layout.screen.midX - area.midX) <= 1 && abs(layout.screen.midY - area.midY) <= 1)
    // Acima de 100% não cresce a margem: o espaçamento é tirado a 100%.
    #expect(RenderLayout.insets(Sides(top: 2.5, left: 3), in: output).top == 216 && RenderLayout.insets(Sides(left: 3), in: output).left == 384)
    // Desvinculado o tamanho não é simétrico, e o 1x continua a identidade: o quadro todo não anda.
    #expect(layout.camera(CameraPose(scale: 1, x: 0.3, y: 0.8)) == .identity)
}

@Test func superiorEInferiorAcimaDeCemViramPosicaoVertical() {
    let output = CGSize(width: 1920, height: 1080), source = CGSize(width: 2560, height: 800)  // larga: sobra altura
    func layout(_ top: Double, _ bottom: Double) -> RenderLayout {
        var style = FrameStyle()
        style.spacing = Sides(top: top, bottom: bottom)
        return RenderLayout(output: output, source: source, style: style)
    }
    // Sem lados, a largura limita: 1920 × 600. O tamanho usa até 100% (216 px) de cada lado: a área tem 648 e sobram 48.
    let centered = layout(1, 1)
    #expect(centered.screen.width == 1920 && centered.screen.height == 600 && centered.screen.midY == 540)
    // Mais que 100% só desloca, e dentro do espaço livre: o tamanho não muda.
    let down = layout(2.5, 0.0)   // só a de cima: desce todo o espaço livre da metade
    #expect(down.screen.size == CGSize(width: 1920, height: 600))
    #expect(down.screen.minY == 0 || down.screen.minY < centered.screen.minY)
    let up = layout(0.0, 2.5)
    #expect(up.screen.maxY == 1080 || up.screen.minY > centered.screen.minY)
    let more = layout(2.5, 1), equal = layout(2.5, 2.5), same = layout(1, 1)
    #expect(equal.screen == same.screen && more.screen.minY < same.screen.minY)  // iguais não deslocam; só a diferença
    #expect(RenderLayout.verticalShift(Sides(top: 2.5, bottom: 0)) == 1 && RenderLayout.verticalShift(Sides(top: 0, bottom: 2.5)) == -1)
    #expect(RenderLayout.verticalShift(Sides(top: 1, bottom: 1)) == 0 && RenderLayout.verticalShift(Sides(top: 1.25, bottom: 0)) == 0.5)
}

@Test func raioNoMaximoMetadeDoLadoMenorEZeroQuandoOVideoEnche() {
    let output = CGSize(width: 1920, height: 1080)
    #expect(RenderLayout.cornerRadius(0.04, video: CGSize(width: 1000, height: 500), output: output) == 20)  // 4% do lado menor
    #expect(RenderLayout.cornerRadius(0.5, video: CGSize(width: 1000, height: 500), output: output) == 250)  // metade: uma pílula
    #expect(RenderLayout.cornerRadius(2, video: CGSize(width: 1000, height: 500), output: output) == 250)    // nunca passa disso
    #expect(RenderLayout.cornerRadius(0.04, video: output, output: output) == 0)                              // enche o quadro
    #expect(RenderLayout.cornerRadius(0.04, video: CGSize(width: 1920, height: 800), output: output) > 0)     // só uma das dimensões
    var style = FrameStyle()
    style.spacing = Sides()
    #expect(RenderLayout(output: output, source: CGSize(width: 1920, height: 1080), style: style).cornerRadius == 0)
    style.spacing = Sides(all: 0.5)
    style.radius = 0.5
    let layout = RenderLayout(output: output, source: CGSize(width: 1920, height: 1080), style: style)
    #expect(abs(layout.cornerRadius - min(layout.screen.width, layout.screen.height) / 2) <= 1)
}

@Test func recorteTiraOsLadosDaTelaEOCursorSegueARecortada() {
    let output = CGSize(width: 1920, height: 1080), source = CGSize(width: 2560, height: 1600)
    var style = FrameStyle()
    style.spacing = Sides()
    style.crop = Sides(left: 0.25, right: 0.25)
    let layout = RenderLayout(output: output, source: source, style: style)
    #expect(layout.sourceSize == CGSize(width: 1280, height: 1600))  // o que sobra da gravação
    #expect(abs(layout.screen.width / layout.screen.height - 0.8) < 0.01 && layout.screen.height == 1080)
    // O ponto do meio da gravação é o meio da tela recortada, e as bordas do recorte são as bordas dela.
    #expect(abs(layout.scenePoint(x: 0.5, y: 0.5).x - layout.screen.midX) < 1e-9)
    #expect(abs(layout.scenePoint(x: 0.25, y: 0.5).x - layout.screen.minX) < 1e-9 && abs(layout.scenePoint(x: 0.75, y: 0.5).x - layout.screen.maxX) < 1e-9)
    // A saída mostra menos da gravação inteira, e o zoom não sai do que sobrou dela.
    #expect(abs(layout.viewRatio.x - layout.viewport.width / layout.screen.width * 0.5) < 1e-9 && layout.viewRatio.y == layout.viewport.height / layout.screen.height)
    let limited = CameraPath.limit(SIMD2(0.1, 0.5), scale: 2, viewRatio: SIMD2(0.5, 0.5), crop: style.crop)
    #expect(abs(limited.x - 0.375) < 1e-9 && limited.y == 0.5)  // 0,25 de recorte + metade da área vista (0,125)
    #expect(CameraPath.limit(SIMD2(0.9, 0.5), scale: 2, viewRatio: SIMD2(0.5, 0.5), crop: style.crop).x == 0.625)
    // Sem recorte, tudo como antes.
    #expect(CameraPath.limit(SIMD2(0.1, 0.5), scale: 2, viewRatio: SIMD2(1, 1)).x == 0.25)
    // O recorte aparece no quadro: a metade esquerda da tela é vermelha e a direita verde; cortando o meio, só o centro fica.
    var info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    info.kind = .screen
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
    edits.frame.spacing = Sides()
    edits.frame.crop = Sides(left: 0.5)  // só a metade direita (verde) sobra
    edits.cursor.visible = false
    let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
    let screen = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 500, y: 0, width: 500, height: 1000))
        .composited(over: CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000)))
    let image = FrameRenderer.image(screen: screen, camera: nil, at: 1, size: CGSize(width: 500, height: 500), state: state)
    let layoutNow = state.layout(CGSize(width: 500, height: 500), .screen)
    #expect(layoutNow.screen.width == 250 && layoutNow.screen.height == 500)  // 500 × 1000 encaixada no quadro
    #expect(rgba(image, layoutNow.screen.midX, 250)[1] > 240 && rgba(image, layoutNow.screen.midX, 250)[0] < 20)
    #expect(rgba(image, layoutNow.screen.minX + 2, 250)[0] < 20)  // nem um pixel do vermelho cortado
}

@Test func sombraEmDuasCamadasNaEscalaDaEspecificacao() {
    let a = SceneAssets.shadowLayers(strength: 0.5, width: 640)
    #expect(a.count == 2 && a[0].offset == 12 && a[0].blur == 28 && abs(a[0].alpha - 0.24) < 1e-9)  // a larga
    #expect(a[1].offset == 2 && a[1].blur == 3 && abs(a[1].alpha - 0.38) < 1e-9)                      // a justa
    // A 100%, deslocamentos, desfoques e opacidades dobram; escala com a largura de saída.
    let b = SceneAssets.shadowLayers(strength: 1, width: 1280)
    #expect(b[0].offset == 48 && b[0].blur == 112 && abs(b[0].alpha - 0.48) < 1e-9)
    #expect(b[1].offset == 8 && b[1].blur == 12 && abs(b[1].alpha - 0.76) < 1e-9)
    #expect(SceneAssets.shadowLayers(strength: 0, width: 1920).isEmpty)
    #expect(SceneAssets.shadowLayers(strength: 3, width: 640).map(\.alpha) == SceneAssets.shadowLayers(strength: 1, width: 640).map(\.alpha))  // passa de 100%: vale 100%
}

@Test func desfoqueDoFundoEORaioNumQuadroDe640() {
    #expect(BackgroundPresets.blurRadius(8, width: 1280) == 16 && BackgroundPresets.blurRadius(0.25, width: 640) == 0.25)
    #expect(BackgroundPresets.blurRadius(0, width: 1920) == 0 && BackgroundPresets.blurRadius(-1, width: 1920) == 0)
}

@Test func degradeDaPessoaSegueOAnguloComoNoCSS() {
    let size = CGSize(width: 200, height: 200)
    func colors(_ angle: Double) -> (start: [UInt8], end: [UInt8]) {
        let image = BackgroundPresets.image(.custom(["#FF0000", "#0000FF"], angle: angle), size: size)
        let points = angle == 90 ? ((2.0, 100.0), (197.0, 100.0)) : angle == 180 ? ((100.0, 197.0), (100.0, 2.0)) : ((100.0, 2.0), (100.0, 197.0))
        return (rgba(image, points.0.0, points.0.1), rgba(image, points.1.0, points.1.1))
    }
    for angle in [90.0, 180, 0] {  // 90: para a direita; 180: para baixo; 0: para cima (a primeira cor começa no lado oposto)
        let (start, end) = colors(angle)
        #expect(start[0] > 200 && start[2] < 60 && end[2] > 200 && end[0] < 60)
    }
    // Três cores igualmente espaçadas: a do meio no meio.
    let three = BackgroundPresets.image(.custom(["#FF0000", "#00FF00", "#0000FF"], angle: 90), size: size)
    #expect(rgba(three, 100, 100)[1] > 200)
}

@Test func videoDeFundoDaVoltaNaDuracaoDoVideoEditado() {
    // Em tempo editado: a cada volta o vídeo recomeça, e a última só vai até o fim; cortes e velocidades não mexem nisso.
    let pieces = EditedVideo.loopPieces(length: 4, total: 10)
    #expect(pieces.map(\.at) == [0, 4, 8] && pieces.map(\.duration) == [4, 4, 2])
    #expect(EditedVideo.loopPieces(length: 4, total: 4).count == 1 && EditedVideo.loopPieces(length: 30, total: 10).map(\.duration) == [10])
    #expect(EditedVideo.loopPieces(length: 0, total: 10).isEmpty && EditedVideo.loopPieces(length: 4, total: 0).isEmpty)
    // Trocar o vídeo de fundo refaz a composição; as outras mudanças da Cena não.
    var a = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    var b = a
    b.frame.background = .video(URL(filePath: "/tmp/fundo.mov"))
    #expect(EditedVideo.needsRebuild(from: a, to: b) && b.backgroundVideo != nil)
    a.frame.background = b.frame.background
    b.frame.blur = 4
    b.frame.spacing = Sides(all: 0.5)
    b.frame.crop = Sides(left: 0.1)
    #expect(!EditedVideo.needsRebuild(from: a, to: b))
    b.frame.background = .color("#000000")
    #expect(EditedVideo.needsRebuild(from: a, to: b))
}

@Test func fundoDeVideoApareceNasFaixasEDesfocaSoOFundo() {
    var info = RecordingInfo(createdAt: .now, duration: 2, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    info.kind = .screen
    var edits = Edits(keep: [TimeRange(start: 0, end: 2)], zoom: [])
    edits.frame.background = .video(URL(filePath: "/tmp/fundo.mov"))
    edits.frame.spacing = Sides(all: 0.5)  // 10% de cada lado num quadro quadrado
    edits.frame.blur = 8
    edits.cursor.visible = false
    let state = RenderState(info: info, events: [], edits: edits, sprites: [:])
    let screen = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    let frame = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 320, height: 180))  // o quadro do vídeo, em outra proporção
    let size = CGSize(width: 500, height: 500)
    let image = FrameRenderer.image(screen: screen, camera: nil, at: 1, size: size, state: state, background: frame)
    #expect(rgba(image, 10, 10)[0] > 240 && rgba(image, 10, 10)[2] < 20)      // o quadro do vídeo preenche o fundo, até o canto
    #expect(rgba(image, 250, 250)[2] > 240 && rgba(image, 250, 250)[0] < 20)  // o vídeo gravado fica nítido por cima
    // Sem o quadro (o vídeo ainda não chegou ou não abre), o fundo de reserva, não o preto nem um erro.
    let waiting = FrameRenderer.image(screen: screen, camera: nil, at: 1, size: size, state: state)
    #expect(rgba(waiting, 10, 10)[0] < 60 && rgba(waiting, 10, 10)[3] == 255)
}

@Test func janelaQuaseOpacaDoHEVCComAlfaNaoDeixaOFundoAparecer() {
    func alpha(_ a: Double) -> UInt8 {
        let image = FrameRenderer.solid(CIImage(color: CIColor(red: 30 / 255 * a, green: 30 / 255 * a, blue: 29 / 255 * a, alpha: a))
            .cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4)))
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: 1, y: 1, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba[3]
    }
    #expect(alpha(254 / 255) == 255 && alpha(250 / 255) == 255)  // o que o codificador guarda de uma janela opaca
    #expect(alpha(0) == 0)  // o lugar do papel de parede continua transparente
    #expect((126...134).contains(alpha(0.5)))  // a borda suave da janela quase não muda
}

// MARK: - Pacote de efeito de clique

/// Um PNG animado com um quadro vermelho sólido de 16×16 para cada tempo (segundos); um tempo só dá um PNG comum.
private func animatedPNG(_ delays: [Double], to url: URL) throws {
    let context = CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
    let image = context.makeImage()!
    let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, delays.count, nil))
    CGImageDestinationSetProperties(destination, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGLoopCount: 0]] as CFDictionary)
    for delay in delays {
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: delay]] as CFDictionary)
    }
    #expect(CGImageDestinationFinalize(destination))
}

private func clickFolder(_ name: String, delays: [Double], json: String? = nil) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try animatedPNG(delays, to: folder.appending(path: "clique.png"))
    if let json { try Data(json.utf8).write(to: folder.appending(path: "click.json")) }
    return folder
}

@Test func animacaoDeCliqueLeOsQuadrosEOsTemposDeUmAPNG() throws {
    let folder = try clickFolder("Anime", delays: [0.1, 0.2, 0.1], json: #"{"anchor": [0, 1], "size": 0.1}"#)
    let animation = try ClickAnimation.load(ClickPack.load(from: folder), in: folder)
    #expect(animation.frames.count == 3 && animation.starts.count == 3)
    #expect(zip(animation.starts, [0, 0.1, 0.3]).allSatisfy { abs($0 - $1) < 1e-6 } && abs(animation.duration - 0.4) < 1e-6)
    #expect(animation.anchor == CGPoint(x: 0, y: 1) && animation.size == 0.1)
    // O quadro sai do tempo desde o clique: o último que já entrou, e nada antes nem depois da animação. Larguras diferentes dizem qual.
    func image(_ width: Int) -> CGImage {
        CGContext(data: nil, width: width, height: 1, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
    }
    var picked = animation
    (picked.frames, picked.starts, picked.duration) = ([image(1), image(2), image(3)], [0, 0.1, 0.3], 0.4)
    #expect([0, 0.099, 0.1, 0.29, 0.3, 0.39].map { picked.frame(at: $0)?.width } == [1, 1, 2, 2, 3, 3])
    #expect(picked.frame(at: -0.01) == nil && picked.frame(at: 0.4) == nil)
}

@Test func animacaoDeUmQuadroSoEhRecusadaComUmTextoQueDizOQueFazer() throws {
    let folder = try clickFolder("Parado", delays: [0.1])
    let png = try ClickPack.load(from: folder)
    #expect(message { try ClickAnimation.validate(png, in: folder) }.contains("quadro só") && message { _ = try ClickAnimation.load(png, in: folder) }.contains("WebP ou PNG animado"))
    // O mesmo arquivo chamado .jxl (o ImageIO lê pelo conteúdo) é o JXL que o macOS não animou.
    let jxl = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).appending(path: "Parado", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: jxl, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: folder.appending(path: "clique.png"), to: jxl.appending(path: "clique.jxl"))
    #expect(message { try ClickAnimation.validate(ClickPack.load(from: jxl), in: jxl) }.hasPrefix("Este JXL abriu parado"))
    let ok = try clickFolder("Anime", delays: [0.1, 0.1])
    #expect(message { try ClickAnimation.validate(ClickPack.load(from: ok), in: ok) }.isEmpty)
}

/// Uma pasta temporária com PNGs parados e transparentes (nome → lado em px) e, se vier, um click.json.
private func framesFolder(_ name: String, _ frames: [String: Int], json: String? = nil) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for (file, side) in frames {
        let image = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
        let destination = try #require(CGImageDestinationCreateWithURL(folder.appending(path: file) as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
    }
    if let json { try Data(json.utf8).write(to: folder.appending(path: "click.json")) }
    return folder
}

@Test func pastaDeQuadrosPngViraUmPngAnimadoNaInstalacao() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    // Ordem natural: 2 vem antes de 10; o nome do pacote é o da pasta e o `name` do JSON sobrevive.
    let source = try framesFolder("Quadros", ["1.png": 8, "2.png": 8, "10.png": 8], json: #"{"name": "Meu efeito", "size": 0.3, "fps": 10}"#)
    let installed = try ClickPack.install(source, in: library, check: ClickAnimation.validate)
    #expect(try FileManager.default.contentsOfDirectory(atPath: installed.path).sorted() == ["Quadros.png", "click.json"])  // os quadros soltos sumiram
    let pack = try ClickPack.load(from: installed)
    #expect(pack.file == "Quadros.png" && pack.name == "Meu efeito" && pack.height == 0.3 && pack.fps == 10)  // o JSON gravado relê igual
    let source2 = try #require(CGImageSourceCreateWithURL(installed.appending(path: pack.file) as CFURL, nil))
    #expect(CGImageSourceGetCount(source2) == 3)
    let animation = try ClickAnimation.load(pack, in: installed)
    #expect(animation.frames.count == 3 && abs(animation.duration - 0.3) < 1e-6)  // 3 quadros a 10 por segundo
    // Sem JSON: fps 30 e o nome da pasta, que não fica gravado.
    let plain = try ClickPack.install(framesFolder("Simples", ["a.png": 8, "b.png": 8]), in: library, check: ClickAnimation.validate)
    // O APNG guarda o tempo em milésimos: 1/30 s vira 0,033.
    #expect(try abs(ClickAnimation.load(ClickPack.load(from: plain), in: plain).duration - 2.0 / 30) < 0.005)
    #expect(try ClickPack.load(from: plain).name == "Simples" && !String(contentsOf: plain.appending(path: "click.json"), encoding: .utf8).contains("Simples\""))
}

@Test func quadrosDePngComProblemaNaoEntramNaBiblioteca() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    func install(_ folder: URL) -> String { message { try ClickPack.install(folder, in: library, check: ClickAnimation.validate) } }
    #expect(try install(framesFolder("Fps", ["a.png": 8, "b.png": 8], json: #"{"fps": 0}"#)).contains("fps"))
    #expect(try install(framesFolder("Fps", ["a.png": 8, "b.png": 8], json: #"{"fps": 61}"#)).contains("fps"))
    #expect(try install(framesFolder("Tamanhos", ["a.png": 8, "b.png": 9])).contains("“b.png”"))
    #expect(try install(framesFolder("Muitos", Dictionary(uniqueKeysWithValues: (0...ClickAnimation.maxFrames).map { ("\($0).png", 2) }))).contains("\(ClickAnimation.maxFrames)"))
    // Um PNG só continua sendo o efeito parado de antes, com o texto de antes.
    #expect(try install(framesFolder("Um", ["a.png": 8])).contains("quadro só"))
    #expect(ClickPack.installed(in: library).isEmpty)
}

@Test func quadroDaAnimacaoApareceNoPontoDoCliqueNoTempoCerto() throws {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1000, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    edits.frame.spacing = Sides()
    edits.cursor.visible = false
    edits.cursor.clickEffect = true
    edits.cursor.clickPack = "Anime"
    let events = [InputEvent(t: 1, x: 0.5, y: 0.5, kind: .down), InputEvent(t: 1.05, x: 0.5, y: 0.5, kind: .up)]
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    // 16×16 vermelho, 0,1 de altura: 108 px na saída de 1080, centrado no clique (540, 540) com o anchor padrão.
    try ClickPack.install(clickFolder("Anime", delays: [0.1, 0.2, 0.1], json: #"{"size": 0.1}"#), in: library)
    let screen = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 1000))
    func pixel(_ state: RenderState, at t: Double, _ x: Double, _ y: Double) -> [UInt8] {  // saída 1080×1080, y com origem em cima
        let image = FrameRenderer.image(screen: screen, camera: nil, at: t, size: CGSize(width: 1080, height: 1080), state: state)
        var rgba = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: 1080 - y - 1, width: 1, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return rgba
    }
    let state = RenderState(info: info, events: events, edits: edits, sprites: [:], clickPacks: [ClickPack.folder(in: library)])
    #expect(state.click != nil && abs((state.click?.duration ?? 0) - 0.4) < 1e-6)
    let drawn = pixel(state, at: 1.15, 540, 540)
    #expect(drawn[0] > 240 && drawn[2] < 20, "quadro: \(drawn)")
    #expect(pixel(state, at: 1.15, 540 + 70, 540) == [0, 0, 255, 255])  // fora dos 108 px da animação é a tela
    #expect(pixel(state, at: 0.9, 540, 540) == [0, 0, 255, 255] && pixel(state, at: 1.45, 540, 540) == [0, 0, 255, 255])  // antes e depois
    // O anchor [0, 0] põe o canto de cima à esquerda da animação no clique: ela cresce para a direita e para baixo.
    var corner = edits
    corner.cursor.clickPack = "Anime"
    let cornerLibrary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: cornerLibrary) }
    try ClickPack.install(clickFolder("Anime", delays: [0.1, 0.2, 0.1], json: #"{"size": 0.1, "anchor": [0, 0]}"#), in: cornerLibrary)
    let cornerState = RenderState(info: info, events: events, edits: corner, sprites: [:], clickPacks: [ClickPack.folder(in: cornerLibrary)])
    #expect(pixel(cornerState, at: 1.15, 540 + 50, 540 + 50)[0] > 240 && pixel(cornerState, at: 1.15, 540 - 20, 540 - 20) == [0, 0, 255, 255])
    // Sem pacote (nome que não existe), vale o efeito desenhado.
    corner.cursor.clickPack = "Não existe"
    #expect(RenderState(info: info, events: events, edits: corner, sprites: [:], clickPacks: [ClickPack.folder(in: library)]).click == nil)
}

@Test func efeitoEmBrancoPintaComACorEscolhidaEOColoridoFicaComAsDele() throws {
    let white = try #require(CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
                                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    white.setFillColor(gray: 1, alpha: 1)
    white.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
    let frame = try #require(white.makeImage())
    let black = CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))
    func drawn(tinted: Bool) -> [UInt8] {
        let animation = ClickAnimation(frames: [frame], starts: [0], duration: 1, anchor: CGPoint(x: 0.5, y: 0.5), size: 0.1,
                                       tinted: tinted)
        return rgba(animation.draw(frame, over: black, at: CGPoint(x: 50, y: 50), unit: 1, color: CIColor(red: 1, green: 0, blue: 0)), 50, 50)
    }
    let red = drawn(tinted: true), kept = drawn(tinted: false)
    #expect(red[0] > 240 && red[1] < 20 && red[2] < 20, "pintado: \(red)")       // o branco vira a cor do painel
    #expect(kept[0] > 240 && kept[1] > 240 && kept[2] > 240, "colorido: \(kept)")  // sem tint, a cor do arquivo fica
}

// MARK: - Original e GIF

@Test func tamanhoOriginalEOLadoMenorDaGravacaoEmQualquerProporcao() {
    let mac = CGSize(width: 2560, height: 1600)
    func size(_ aspect: FrameStyle.Aspect, _ original: CGSize = mac) -> CGSize {
        RenderLayout.outputSize(resolution: 0, aspect: aspect, original: original)
    }
    #expect(size(.auto) == mac)
    #expect(size(.wide) == CGSize(width: 2844, height: 1600))  // a tela mantém os pixels: o quadro cresce no lado que encosta
    #expect(size(.vertical) == CGSize(width: 1600, height: 2844))
    // Acima de 2160 de lado menor (um MacBook Pro de 16") o Original não encolhe.
    #expect(size(.auto, CGSize(width: 3456, height: 2234)) == CGSize(width: 3456, height: 2234))
    #expect(size(.auto, CGSize(width: 1001, height: 700)) == CGSize(width: 1002, height: 700))  // pares
}

@Test func gifNuncaPassaDoLadoMenorDaGravacao() {
    #expect(GIFFit.candidates(recordingShortSide: 1600) == GIFFit.options)
    #expect(GIFFit.candidates(recordingShortSide: 600).map(\.shortSide) == [600, 600, 480])  // "até": uma gravação de 600 não vira 720
    #expect(GIFFit.candidates(recordingShortSide: 400) == [GIFFit.Option(shortSide: 400, fps: 15), GIFFit.Option(shortSide: 400, fps: 10)])
}

@Test func qualidadeMaximaAumentaATaxaDoMP4SemMudarResolucaoOuFPS() {
    let size = CGSize(width: 1920, height: 1080)
    for codec in ExportSettings.Codec.allCases {
        var settings = ExportSettings()
        settings.codec = codec
        let standard = Exporter.estimatedBytes(settings, size: size, duration: 10)
        settings.maximumQuality = true
        #expect(Exporter.estimatedBytes(settings, size: size, duration: 10) == 3 * standard)
        #expect(settings.resolution == .original && settings.fps == 60)
    }
}

@Test func curvaDaComposicaoSegueACapturaMesmoComOutraQualidadeDeSaida() async throws {
    let (project, original) = try await syntheticProject(seconds: 0.5)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    for maximum in [false, true] {
        var info = original
        info.maximumQuality = maximum
        var edits = Edits.initial(info: info, events: [])
        edits.export.maximumQuality = !maximum
        let video = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
        let transfer = maximum ? AVVideoTransferFunction_IEC_sRGB : AVVideoTransferFunction_ITU_R_709_2
        #expect(video.videoComposition.colorTransferFunction == transfer)
        #expect(video.exportVideoComposition(size: info.originalSize, fps: 60).colorTransferFunction == transfer)
    }
}

@Test func estimativaDoMP4SegueOBitrate() {
    let size = CGSize(width: 1280, height: 720)
    #expect(Exporter.estimatedBytes(ExportSettings(), size: size, duration: 10) == Double(Exporter.bitrate(ExportSettings(), size: size, fps: 60)) / 8 * 10)
}

@Test func pesoDoGifEstendeAAmostraSemContarOQuadroInteiroVariasVezes() {
    // Três pedaços de 10 quadros (a conta vale para qualquer número deles): cada um tem 1000 bytes de cabeçalho e quadro inteiro, mais 9 quadros de 100 bytes.
    let piece = GIFFit.Piece(bytes: 1000 + 9 * 100, whole: 1000, frames: 10)
    let pieces = [piece, piece, piece]
    #expect(GIFFit.extrapolate(pieces, totalFrames: 150) == 1000 + 149 * 100)  // um quadro inteiro e 149 só com o que mudou
    #expect(GIFFit.extrapolate(pieces, totalFrames: 1) == 1000)
    // Quadros inteiros diferentes entre os pedaços: vale a média deles.
    #expect(GIFFit.extrapolate([.init(bytes: 1500, whole: 1000, frames: 6), .init(bytes: 3000, whole: 3000, frames: 1)], totalFrames: 11)
            == 2000 + 100 * 10)
    // Pedaços de um quadro só (trecho minúsculo) não têm o que medir: sem divisão por zero.
    #expect(GIFFit.extrapolate([.init(bytes: 800, whole: 800, frames: 1)], totalFrames: 5) == 800)
    #expect(GIFFit.extrapolate([], totalFrames: 5) == 0)
}

@Test func amostraDoGifEspalhaSeisPedacosDoComecoAoFimSemSobrepor() {
    #expect(GIFFit.samplePlan(totalFrames: 150, fps: 15) == [0..<7, 28..<35, 57..<64, 85..<92, 114..<121, 143..<150])  // ~0,5 s cada
    #expect(GIFFit.samplePlan(totalFrames: 15, fps: 15) == [0..<2, 2..<4, 5..<7, 7..<9, 10..<12, 13..<15])  // trecho de 1 s: um sexto cada
    #expect(GIFFit.samplePlan(totalFrames: 2, fps: 15).allSatisfy { $0.count == 1 })
}

@Test func gifEscolheAPrimeiraOpcaoQueCabeEMarcaQuandoNenhumaCabe() async throws {
    let options = GIFFit.options
    func choose(_ weights: [Int]) async throws -> (GIFFit.Choice, asked: [GIFFit.Option]) {
        var asked: [GIFFit.Option] = []
        let choice = try await GIFFit.choose(options) { option in
            asked.append(option)
            return weights[options.firstIndex(of: option)!]
        }
        return (choice, asked)
    }
    let first = try await choose([8_000_000, 5_000_000, 3_000_000])
    #expect(first.0 == GIFFit.Choice(option: options[0], bytes: 8_000_000, fits: true))
    #expect(first.asked == [options[0]])  // para na primeira que cabe: as outras nem são medidas
    let second = try await choose([12_000_000, 8_900_000, 3_000_000])
    #expect(second.0.option == options[1] && second.0.fits)
    #expect(second.asked == [options[0], options[1]])
    // A margem: 9,5 MB cabe nos 10 MB, mas não nos 90% que a estimativa mira.
    #expect(!GIFFit.fits(9_500_000) && GIFFit.fits(9_000_000) && !GIFFit.fits(GIFFit.limit))
    let third = try await choose([20_000_000, 15_000_000, 11_000_000])
    #expect(third.0 == GIFFit.Choice(option: options[2], bytes: 11_000_000, fits: false))  // a mais leve, avisando
    #expect(third.asked == options)
}

/// Os quadros, o tempo de cada um e o laço de um GIF, lidos de volta pelo ImageIO.
private func readGIF(_ url: URL) throws -> (frames: Int, delays: [Double], loops: Int?, size: CGSize, source: CGImageSource) {
    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    let container = CGImageSourceCopyProperties(source, nil) as? [String: Any]
    let gif = container?["{GIF}"] as? [String: Any]
    let delays = (0..<CGImageSourceGetCount(source)).map { i -> Double in
        let properties = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [String: Any]
        return ((properties?["{GIF}"] as? [String: Any])?["DelayTime"] as? Double) ?? -1
    }
    let first = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
    let size = CGSize(width: first?["PixelWidth"] as? Double ?? 0, height: first?["PixelHeight"] as? Double ?? 0)
    return (delays.count, delays, gif?["LoopCount"] as? Int, size, source)
}

private func solidImage(_ red: Double, _ green: Double, _ blue: Double, width: Int = 32, height: Int = 20) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(CGColor(red: red, green: green, blue: blue, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}

@Test func gifWriterJuntaOsQuadrosComPaletaTempoELaco() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "foca-\(UUID().uuidString).gif")
    defer { try? FileManager.default.removeItem(at: url) }
    let writer = try GIFWriter(to: url, loops: true)
    let colors = [(1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0)]
    for (color, delay) in zip(colors, [7, 6, 7]) { try writer.add(solidImage(color.0, color.1, color.2), delay: delay) }
    try writer.finish()

    let gif = try readGIF(url)
    #expect(gif.frames == 3)
    #expect(gif.delays.map { ($0 * 100).rounded() } == [7, 6, 7])
    #expect(gif.loops == 0)  // 0 = para sempre
    #expect(gif.size == CGSize(width: 32, height: 20))
    for (i, color) in colors.enumerated() {  // cada quadro tem a sua paleta
        let image = try #require(CGImageSourceCreateImageAtIndex(gif.source, i, nil))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: -16, y: -10, width: 32, height: 20))
        // Folga pequena: o ImageIO lê a cor do GIF com a gestão de cor dele (o vermelho puro volta 255, 38, 0).
        let expected = [color.0, color.1, color.2].map { Int($0 * 255) }
        #expect(zip(pixel.prefix(3), expected).allSatisfy { abs(Int($0) - $1) < 60 }, "quadro \(i): \(pixel)")
    }
}

@Test func gifWriterSemLacoTocaUmaVez() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "foca-\(UUID().uuidString).gif")
    defer { try? FileManager.default.removeItem(at: url) }
    let writer = try GIFWriter(to: url, loops: false)
    try writer.add(solidImage(1, 0, 0), delay: 5)
    try writer.add(solidImage(0, 0, 1), delay: 5)
    try writer.finish()
    let gif = try readGIF(url)
    #expect(gif.frames == 2 && gif.loops != 0)  // sem o bloco de laço o ImageIO diz 1 (uma vez); 0 é para sempre
}

@Test(arguments: [true, false])
func jpegXLAnimaOIntervaloComTempoCoresERepeticao(loops: Bool) async throws {
    let (project, info) = try await syntheticProject()
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let video = try await EditedVideo.make(project: project, info: info, events: [],
                                           edits: Edits(keep: [TimeRange(start: 0, end: 3)], zoom: []))
    var settings = ExportSettings()
    settings.format = .jxl
    settings.gif.loops = loops
    let url = project.folder.appending(path: "trecho.jxl")
    let progress = ProgressLog()
    try await Exporter.export(video, range: TimeRange(start: 1, end: 2), settings: settings, to: url) { progress.add($0) }
    #expect(progress.values.last == 1)
    #expect(progress.values == progress.values.sorted())

    // O ImageIO pode abrir só o primeiro quadro. Decodificar todos confere também a duração e a última imagem.
    let decoder = try #require(JxlDecoderCreate(nil))
    defer { JxlDecoderDestroy(decoder) }
    let events = JXL_DEC_BASIC_INFO.rawValue | JXL_DEC_FRAME.rawValue | JXL_DEC_FULL_IMAGE.rawValue
    try #require(JxlDecoderSubscribeEvents(decoder, Int32(events)) == JXL_DEC_SUCCESS)
    var levels: [Int] = [], ticks: UInt32 = 0
    var pixels = [UInt8](repeating: 0, count: 320 * 200 * 3)
    try Data(contentsOf: url).withUnsafeBytes { data in
        try #require(JxlDecoderSetInput(decoder, data.bindMemory(to: UInt8.self).baseAddress, data.count) == JXL_DEC_SUCCESS)
        JxlDecoderCloseInput(decoder)
        try pixels.withUnsafeMutableBytes { buffer in
            while true {
                switch JxlDecoderProcessInput(decoder) {
                case JXL_DEC_BASIC_INFO:
                    var basic = JxlBasicInfo()
                    try #require(JxlDecoderGetBasicInfo(decoder, &basic) == JXL_DEC_SUCCESS)
                    #expect(basic.have_animation == 1 && basic.xsize == 320 && basic.ysize == 200)
                    #expect(basic.animation.num_loops == (loops ? 0 : 1))
                    #expect(basic.animation.tps_numerator == 15 && basic.animation.tps_denominator == 1)
                case JXL_DEC_FRAME:
                    var header = JxlFrameHeader()
                    try #require(JxlDecoderGetFrameHeader(decoder, &header) == JXL_DEC_SUCCESS)
                    ticks += header.duration
                case JXL_DEC_NEED_IMAGE_OUT_BUFFER:
                    var format = JxlPixelFormat(num_channels: 3, data_type: JXL_TYPE_UINT8, endianness: JXL_NATIVE_ENDIAN, align: 0)
                    try #require(JxlDecoderSetImageOutBuffer(decoder, &format, buffer.baseAddress, buffer.count) == JXL_DEC_SUCCESS)
                case JXL_DEC_FULL_IMAGE:
                    levels.append(Int(buffer[(100 * 320 + 160) * 3]))
                case JXL_DEC_SUCCESS: return
                default: Issue.record("Não foi possível ler o JPEG XL animado."); return
                }
            }
        }
    }
    #expect(ticks == 15 && levels.count > 1)
    #expect(abs(try #require(levels.first) - 75) < 12)
    #expect(abs(try #require(levels.last) - 145) < 12)
}

@Test func gifExportaSomenteOsQuadrosMarcados() async throws {
    let (project, info) = try await syntheticProject()
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let video = try await EditedVideo.make(project: project, info: info, events: [],
                                           edits: Edits(keep: [TimeRange(start: 0, end: 3)], zoom: []))
    var settings = ExportSettings()
    settings.format = .gif
    let url = project.folder.appending(path: "intervalo.gif")
    try await Exporter.export(video, range: TimeRange(start: 1, end: 2), settings: settings,
                              gif: GIFFit.Option(shortSide: 200, fps: 10), to: url) { _ in }
    let gif = try readGIF(url)
    #expect(abs(gif.delays.reduce(0, +) - 1) < 0.05)
    let first = try #require(CGImageSourceCreateImageAtIndex(gif.source, 0, nil))
    #expect(abs(centerLevel(first) - 75) < 12)
}

@Test func exportaGifDeVerdadeComQuadrosTempoETamanho() async throws {
    let (project, info) = try await syntheticProject(seconds: 2)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let video = try await EditedVideo.make(project: project, info: info, events: [],
                                           edits: Edits(keep: [TimeRange(start: 0, end: 2)], zoom: []))
    var settings = ExportSettings()
    settings.format = .gif
    let url = project.folder.appending(path: "saida.gif")
    let progress = ProgressLog()
    try await Exporter.export(video, settings: settings, gif: GIFFit.Option(shortSide: 200, fps: 20), to: url) { progress.add($0) }

    let gif = try readGIF(url)
    // 2 s a 20 quadros por segundo: o que se repete vira um quadro só, com o tempo somado (o vídeo de teste quase não mexe).
    #expect(gif.frames >= 1 && gif.frames <= 41)
    #expect(gif.delays.allSatisfy { ($0 * 100).rounded() .truncatingRemainder(dividingBy: 5) == 0 })  // múltiplos de 1/20 s
    #expect(abs(gif.delays.reduce(0, +) - 2) < 0.06)
    #expect(gif.loops == 0)
    #expect(gif.size == CGSize(width: 320, height: 200))  // o lado menor da opção
    #expect(progress.values.last == 1 && progress.values == progress.values.sorted())
    // Sem opção, o Foca escolhe: um vídeo pequeno cabe na primeira (15 fps, que dá centésimos que não fecham): o tempo total
    // não escorrega, e a gravação é menor que os 720 da opção, então fica como está.
    settings.gif.loops = false
    try await Exporter.export(video, settings: settings, to: url) { _ in }
    let once = try readGIF(url)
    #expect(abs(once.delays.reduce(0, +) - 2) < 0.08 && once.loops != 0)
    #expect(once.size == CGSize(width: 320, height: 200))
    // A estimativa grava de verdade uma amostra: pesa algo e, num vídeo de 2 s, cabe.
    let choice = try await GIFFit.choose(video, from: 0, to: 2)
    #expect(choice.option == GIFFit.Option(shortSide: 200, fps: 15) && choice.fits && choice.bytes > 0)
}

@Test(arguments: [ExportSettings.Format.gif, .jxl])
func animacaoCanceladaNaoDeixaArquivoNemApagaOAnterior(format: ExportSettings.Format) async throws {
    let (project, info) = try await syntheticProject(seconds: 6)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let video = try await EditedVideo.make(project: project, info: info, events: [],
                                           edits: Edits(keep: [TimeRange(start: 0, end: 6)], zoom: []))
    var settings = ExportSettings()
    settings.format = format
    let url = project.folder.appending(path: "cancelado.\(format.rawValue)")
    let task = Task { try await Exporter.export(video, settings: settings, to: url) { _ in } }
    try await Task.sleep(for: .milliseconds(150))
    task.cancel()
    _ = await task.result  // cancelado ou já terminado: o que importa é não deixar um arquivo pela metade
    if (try? await task.value) == nil { #expect(!FileManager.default.fileExists(atPath: url.path)) }

    try Data("antigo".utf8).write(to: url)
    let again = Task { try await Exporter.export(video, settings: settings, to: url) { _ in } }
    again.cancel()
    if (try? await again.value) == nil { #expect(try Data(contentsOf: url) == Data("antigo".utf8)) }
}

@Test func gifGravaSoOQueMudouEJuntaQuadrosIguais() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "foca-\(UUID().uuidString).gif")
    defer { try? FileManager.default.removeItem(at: url) }
    // Vermelho com um quadradinho azul de 3×3 em (20, 4) (origem em cima, como no CGImage recortado).
    let context = CGContext(data: nil, width: 32, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.draw(solidImage(1, 0, 0), in: CGRect(x: 0, y: 0, width: 32, height: 20))
    context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
    context.fill(CGRect(x: 20, y: 20 - 4 - 3, width: 3, height: 3))  // o CGContext tem a origem embaixo
    let marked = context.makeImage()!

    let writer = try GIFWriter(to: url, loops: true)
    try writer.add(solidImage(1, 0, 0), delay: 7)
    try writer.add(solidImage(1, 0, 0), delay: 6)  // igual: só soma o tempo
    try writer.add(marked, delay: 7)
    try writer.finish()

    let gif = try readGIF(url)
    #expect(gif.frames == 2)
    #expect(gif.delays.map { ($0 * 100).rounded() } == [13, 7])
    #expect(gif.size == CGSize(width: 32, height: 20))  // a tela do GIF é a do primeiro quadro, inteiro
    let bytes = try Data(contentsOf: url)
    // O segundo quadro é só o quadradinho: o descritor diz 3×3 em (20, 4).
    let descriptors = bytes.indices.dropLast(10).filter { bytes[$0] == 0x2C && bytes[$0 + 5] | bytes[$0 + 7] != 0 && bytes[$0 + 6] == 0 && bytes[$0 + 8] == 0 }
    #expect(descriptors.contains { bytes[$0 + 1] == 20 && bytes[$0 + 3] == 4 && bytes[$0 + 5] == 3 && bytes[$0 + 7] == 3 })
    #expect(GIFWriter.changed([UInt8](repeating: 7, count: 4), from: [UInt8](repeating: 7, count: 4), width: 2, height: 2) == nil)
    #expect(GIFWriter.changed([7, 7, 7, 9], from: [7, 7, 7, 7], width: 2, height: 2) == CGRect(x: 1, y: 1, width: 1, height: 1))
}

@Test func paletaDoGifDaOMesmoTomParaAMesmaCorEmTodoQuadro() {
    // Duas imagens com muitas cores: a paleta tem no máximo 255 (sobra o índice transparente) e a mesma cor sempre cai no mesmo índice.
    let images = (0..<2).map { k -> CGImage in
        let context = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        for x in 0..<64 { for y in 0..<64 {
            context.setFillColor(CGColor(red: Double(x) / 63, green: Double(y) / 63, blue: Double(k), alpha: 1))
            context.fill(CGRect(x: x, y: y, width: 1, height: 1))
        } }
        return context.makeImage()!
    }
    var palette = GIFPalette(images)
    #expect(palette.colors.count / 3 <= GIFPalette.capacity)
    // Cor que a paleta tem fica lisa em qualquer posição; a que foge dela é pontilhada, sempre igual na mesma posição (o
    // que está parado não muda de um quadro para o outro).
    let own = Array(palette.colors[0..<3]) + [255]
    #expect(Set(palette.indices(Array([[UInt8]](repeating: own, count: 64).joined()), width: 8)).count == 1)
    let between: [UInt8] = Array([[UInt8]](repeating: [37, 91, 143, 255], count: 64).joined())
    #expect(palette.indices(between, width: 8) == palette.indices(between, width: 8))
    var uniform = GIFPalette.uniform
    let red = uniform.indices([255, 0, 0, 255], width: 1)[0]
    #expect(Array(uniform.colors[Int(red) * 3..<Int(red) * 3 + 3]) == [255, 0, 0])  // a neutra tem as cores puras
}

@Test func gifLeDeVoltaAsCoresExatasSemRastroDoCursor() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "foca-\(UUID().uuidString).gif")
    defer { try? FileManager.default.removeItem(at: url) }
    let space = CGColorSpace(name: CGColorSpace.sRGB)!, (w, h) = (300, 200)
    func image(_ pixels: [UInt8]) -> CGImage {
        var p = pixels
        return CGContext(data: &p, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()!
    }
    func read(_ i: Int, _ source: CGImageSource) -> [UInt8] {
        // No espaço de cor da própria imagem: desenhar em sRGB passaria pela gestão de cor do macOS, que muda o GIF um pouco.
        let frame = CGImageSourceCreateImageAtIndex(source, i, nil)!
        var p = [UInt8](repeating: 0, count: w * h * 4)
        CGContext(data: &p, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: frame.colorSpace ?? space,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(frame, in: CGRect(x: 0, y: 0, width: w, height: h))
        return p
    }
    let colors = GIFPalette.uniform.colors
    var random = SystemRandomNumberGenerator()
    // Cores ao acaso da paleta: o LZW enche e recomeça o dicionário várias vezes.
    let noise = (0..<w * h).flatMap { _ -> [UInt8] in let c = Int.random(in: 0..<252, using: &random) * 3; return [colors[c], colors[c + 1], colors[c + 2], 255] }
    // Fundo escuro com um quadrado branco (o cursor) andando.
    func dark(_ x: Int) -> [UInt8] {
        (0..<w * h).flatMap { i -> [UInt8] in (i % w) >= x && (i % w) < x + 12 && (i / w) >= 90 && (i / w) < 110 ? [255, 255, 255, 255] : [51, 42, 51, 255] }
    }
    let frames = [noise, dark(10), dark(40), dark(70)]
    let writer = try GIFWriter(to: url, loops: true)
    for frame in frames { try writer.add(image(frame), delay: 5) }
    try writer.finish()
    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    #expect(CGImageSourceGetCount(source) == frames.count)
    for (i, frame) in frames.enumerated() {
        let back = read(i, source)
        let wrong = stride(from: 0, to: back.count, by: 4).filter { p in (0..<3).contains { back[p + $0] != frame[p + $0] } }.count
        #expect(wrong == 0, "quadro \(i): \(wrong) pixels com outra cor")  // a cor da paleta, exata, e nada do cursor de antes
    }
}

@Test func bolhaNasNovePosicoesENasQuatroFormas() {
    let layout = RenderLayout(output: CGSize(width: 1920, height: 1080), source: CGSize(width: 1920, height: 1080), style: FrameStyle())
    let margin = 24 * layout.unit
    var style = CameraStyle(position: .topLeft, size: 0.25, shrinkWhenZoomed: false)
    // Círculo e quadrado: um quadrado de 25% do lado menor; os retângulos, 16:9 e 9:16 com a mesma área.
    #expect(layout.bubbleSize(style) == CGSize(width: 270, height: 270))
    style.shape = .square
    #expect(layout.bubbleSize(style) == CGSize(width: 270, height: 270))
    style.shape = .tall
    #expect(layout.bubbleSize(style) == CGSize(width: 203, height: 360))
    style.shape = .wide
    #expect(layout.bubbleSize(style) == CGSize(width: 360, height: 203))
    for position in GridPosition.allCases {
        style.position = position
        let rect = layout.bubbleRect(style: style, zoom: 1)
        let (column, row) = position.cell
        let x = [margin, (1920 - rect.width) / 2, 1920 - margin - rect.width][column]
        let y = [1080 - margin - rect.height, (1080 - rect.height) / 2, margin][row]  // a origem é embaixo
        #expect(rect.minX == x && rect.minY == y && rect.size == layout.bubbleSize(style), "\(position)")
    }
    // O largo cabe no 9:16 mesmo no maior tamanho.
    let tall = RenderLayout(output: CGSize(width: 1080, height: 1920), source: CGSize(width: 1920, height: 1080), style: FrameStyle())
    style.size = 0.5
    #expect(tall.bubbleSize(style).width < 1080 - 2 * margin)
    // E o alto cabe no 16:9 no maior tamanho.
    style.shape = .tall
    style.size = 0.6
    #expect(layout.bubbleSize(style).height < 1080 - 2 * margin)
}

@Test func bordaSuaveSomeAteABordaSemDegrau() {
    var style = CameraStyle(size: 0.25)
    let layout = RenderLayout(output: CGSize(width: 1920, height: 1080), source: CGSize(width: 1920, height: 1080), style: FrameStyle())
    func alphas(_ look: CameraStyle.Look) -> [Int] {
        style.look = look
        let mask = SceneAssets(layout: layout, frame: FrameStyle(), camera: style).bubbleMask
        let side = Int(layout.bubbleSize(style).height)
        var rgba = [UInt8](repeating: 0, count: 4 * side)
        // A linha do meio, da borda esquerda ao centro.
        RenderContext.shared.render(mask, toBitmap: &rgba, rowBytes: 4 * side, bounds: CGRect(x: 0, y: side / 2, width: side, height: 1),
                                    format: .RGBA8, colorSpace: RenderContext.colorSpace)
        return (0..<side / 2).map { Int(rgba[4 * $0 + 3]) }
    }
    let hard = alphas(.standard), soft = alphas(.soft)
    #expect(hard[10] == 255 && hard.last! == 255)  // nítida: cheia logo depois da borda
    // Suave: começa em ~0 na borda, sobe sempre, sem salto, e chega ao cheio antes do meio.
    #expect(soft.first! <= 3 && soft.last! == 255)
    for (a, b) in zip(soft, soft.dropFirst()) { #expect(b >= a && b - a <= 12) }
    #expect(soft.filter { $0 > 0 && $0 < 255 }.count > 30)  // uma faixa larga, não uma linha
}

@Test func recorteDaCameraViraOCorteCertoEORostoNaoSaiDele() {
    let camera = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 500))
    // 20% fora à esquerda e 10% em cima (a origem da imagem é embaixo).
    let crop = Sides(top: 0.1, left: 0.2)
    #expect(FrameRenderer.cropped(camera, crop).extent == CGRect(x: 200, y: 0, width: 800, height: 450))
    #expect(FrameRenderer.cropped(camera, Sides()).extent == camera.extent)
    // O rosto em coordenadas da câmera inteira vai para as do recorte.
    let p = FrameRenderer.inCrop(CGPoint(x: 0.6, y: 0.55), crop)
    #expect(abs(p.x - 0.5) < 1e-9 && abs(p.y - 0.5) < 1e-9)
    // Um rosto fora do recorte (à esquerda) não leva o corte para fora: a área continua coberta pela parte recortada.
    let area = CGRect(x: 0, y: 0, width: 300, height: 300)
    let half = CGSize(width: 800 * 300 / 450 / 2, height: 150)
    let outside = FrameRenderer.inCrop(CGPoint(x: 0.05, y: 0.5), crop)
    let center = FrameRenderer.cameraCenter(focus: outside, in: area, half: half, mirror: false)
    #expect(center.x - half.width <= area.minX && center.x + half.width >= area.maxX)
}

@Test func bolhaMostraSoORecorteDaCamera() {
    let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 1600, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: true, cursors: [])
    var edits = Edits(keep: [TimeRange(start: 0, end: 4)], zoom: [])
    edits.cursor.visible = false
    edits.camera.mirror = false
    edits.camera.followFace = false
    // A câmera: metade esquerda vermelha, metade direita verde. Recortada só a direita, a bolha fica verde de borda a borda.
    let camera = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 800, height: 900))
        .composited(over: CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1600, height: 900)))
    let screen = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 1600, height: 1000))
    let size = CGSize(width: 800, height: 500)
    for (crop, color) in [(Sides(), 0), (Sides(left: 0.45), 1)] {
        edits.camera.crop = crop
        let state = RenderState(info: info, events: [InputEvent(t: 0, x: 0.5, y: 0.5, kind: .move)], edits: edits, sprites: [:])
        let image = FrameRenderer.image(screen: screen, camera: camera, at: 2, size: size, state: state, shot: .bubble)
        let rect = state.scene(size, .bubble).layout.bubbleRect(style: state.cameraStyle, zoom: 1)
        let left = pixel(image, rect.minX + rect.width * 0.3, rect.midY)
        #expect(left[color] > 200 && left[1 - color] < 50, "\(crop)")
    }
}

@Test func ocultarCameraProtegeAsDuasPontasEADissolucaoNoMeio() async throws {
    let (project, sourceInfo) = try await syntheticProject()
    let (camera, _) = try await syntheticProject(fps: 10)
    defer {
        try? FileManager.default.removeItem(at: project.folder)
        try? FileManager.default.removeItem(at: camera.folder)
    }
    try FileManager.default.copyItem(at: camera.screenURL, to: project.cameraURL)
    var info = sourceInfo
    info.hasCamera = true
    var edits = Edits(keep: [TimeRange(start: 0, end: 1.3), TimeRange(start: 1.7, end: 3)], zoom: [])
    edits.setTransition(1, .dissolve)
    edits.setSource(.screen, false, hasCamera: true)
    edits.setSource(.camera, on: false, inEdited: [TimeRange(start: 0.8, end: 2)], hasCamera: true)
    let video = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
    for t in [0.8, 0.84, 1.25, 1.35, 1.95] {
        let actual = try await centerLevel(video, at: t)
        let expected = Timeline(keep: edits.keep).sourceTime(t) * 75
        #expect(abs(actual - expected) < 9, "Em \(t) s, o quadro tem nível \(actual) em vez de \(expected)")
    }
    #expect(try await centerLevel(video, at: 0.4) < 20)
}

@Test func dissolucaoDesfocaOTrechoVizinhoAntesEDepoisDaEmenda() async throws {
    let (project, info) = try await syntheticProject()
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let size = CGSize(width: 640, height: 400)
    // Um ponto do fundo preto a 4 px do vídeo: só fica claro se o desfoque espalhar a borda dele.
    func besideVideo(_ blurred: Int, at t: Double) async throws -> UInt8 {
        var edits = Edits(keep: [TimeRange(start: 1, end: 1.9), TimeRange(start: 2, end: 3)], zoom: [])
        edits.setTransition(1, .dissolve)
        edits.keep[blurred].blurAreas = [Sides()]
        edits.frame.background = .color("#000000")
        edits.frame.shadowStrength = 0
        edits.frame.radius = 0
        edits.cursor.visible = false
        let video = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
        let rect = video.state.current.scene(size, .screen).layout.screen
        try #require(rect.minX > 8)
        let generator = AVAssetImageGenerator(asset: video.composition)
        generator.videoComposition = video.videoComposition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let (frame, _) = try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600))
        let image = CIImage(cgImage: frame)
        let scale = image.extent.width / size.width
        return pixel(image, (rect.minX - 4) * scale, image.extent.midY)[1]
    }
    // A emenda fica em 0,9 s: o vizinho entra na mistura dos dois lados dela, cada um com o desfoque dele.
    #expect(try await besideVideo(1, at: 0.4) < 3)
    #expect(try await besideVideo(1, at: 0.86) > 8)
    #expect(try await besideVideo(0, at: 0.94) > 8)
}

@Test func desfoqueSoAlteraOInteriorDoRetangulo() {
    let size = CGSize(width: 200, height: 100)
    let image = CIImage(color: .white).cropped(to: CGRect(x: 100, y: 0, width: 100, height: 100))
        .composited(over: CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: size)))
    let result = FrameRenderer.blurred(image, areas: [Sides(top: 0, bottom: 0.5, left: 0.4, right: 0.4)], size: size)
    let top = pixel(result, 99, 75)
    #expect(top[0] > 20 && top[0] < 235)
    #expect(pixel(result, 99, 25)[0] == 0)
}

@Test func apresentadorEntraSoNoIntervaloDeleMesmoSemCameraGravada() async throws {
    let (project, info) = try await syntheticProject()
    defer { try? FileManager.default.removeItem(at: project.folder) }
    var edits = Edits.initial(info: info, events: [])
    let media = try await PresenterImport.copy(project.screenURL, into: project, at: 1, edits: edits, length: 1)
    try edits.addPresenter(media, at: 1, audio: nil, hasCamera: false)
    edits.camera.position = .middleCenter
    try project.save(edits)
    let reloaded = try project.loadEdits(info: info, events: [])
    let video = try await EditedVideo.make(project: project, info: info, events: [], edits: reloaded)
    try video.validatePresenters()
    #expect(video.state.current.shot(atEdited: 0.9) == .screen)
    #expect(video.state.current.shot(atEdited: 1) == .bubble)
    #expect(video.state.current.shot(atEdited: 2) == .screen)
    let mid = try await centerLevel(video, at: 1.5)
    let later = try await centerLevel(video, at: 2.5)
    #expect(mid < 75 && later > 130)
    edits.frame.aspect = .vertical
    edits.frame.verticalLayout = .split
    video.update(edits)
    #expect(video.state.current.shot(atEdited: 1.5) == .split)
    #expect(video.state.current.shot(atEdited: 2.5) == .screen)
    try FileManager.default.removeItem(at: project.mediaFolder.appending(path: media.file))
    let missing = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
    #expect(throws: FocaError.self) { try missing.validatePresenters() }
}

@Test func apresentadorCalaMicrofoneSoQuandoUsaOAudioImportado() throws {
    var edits = Edits(keep: [TimeRange(start: 0, end: 6)], zoom: [])
    try edits.addPresenter(PresenterImport(file: "a.mov", length: 2, hasAudio: true), at: 2, audio: true, hasCamera: false)
    let inputs = [EditedVideo.AudioInput(track: 1, source: .voice, end: 6),
                  EditedVideo.AudioInput(track: 2, source: .sound(0), start: 2, end: 4)]
    let voice = try #require(EditedVideo.mix(inputs, edits: edits, hasCamera: false)?.inputParameters.first)
    var start: Float = -1, end: Float = -1
    var span = CMTimeRange.invalid
    #expect(voice.getVolumeRamp(for: CMTime(seconds: 1.99, preferredTimescale: 60000), startVolume: &start, endVolume: &end, timeRange: &span))
    #expect(start == 1 && end == 0)
    #expect(voice.getVolumeRamp(for: CMTime(seconds: 4.01, preferredTimescale: 60000), startVolume: &start, endVolume: &end, timeRange: &span))
    #expect(start == 0 && end == 1)
}

@Test func videoDeFundoGiradoEComAudioMaisLongoFicaEmPeESemBuraco() async throws {
    let (project, info) = try await syntheticProject(microphone: true)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    // Como o celular grava em pé: a imagem deitada (vermelho à esquerda, azul à direita) e a ordem de girar 90°.
    let file = project.folder.appending(path: "fundo.mov")
    let writer = try AVAssetWriter(outputURL: file, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 200,
    ])
    input.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 200, ty: 0)
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 200,
    ])
    writer.add(input)
    // Um segundo de imagem com três de som.
    let sound = AVURLAsset(url: project.microphoneURL), reader = try AVAssetReader(asset: sound)
    let track = try #require(try await sound.loadTracks(withMediaType: .audio).first)
    let samples = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
    let voice = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: try await track.load(.formatDescriptions).first)
    reader.add(samples)
    writer.add(voice)
    try #require(reader.startReading())
    try #require(writer.startWriting())
    writer.startSession(atSourceTime: .zero)
    let red = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 160, height: 200))
    let image = red.composited(over: CIImage(color: .blue).cropped(to: CGRect(x: 0, y: 0, width: 320, height: 200)))
    for i in 0..<10 {
        while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, try #require(adaptor.pixelBufferPool), &buffer)
        RenderContext.shared.render(image, to: try #require(buffer))
        adaptor.append(try #require(buffer), withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 10))
    }
    input.markAsFinished()
    while let sample = samples.copyNextSampleBuffer() {
        while !voice.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
        voice.append(sample)
    }
    voice.markAsFinished()
    await writer.finishWriting()
    try #require(writer.status == .completed, "\(String(describing: writer.error))")
    #expect(try await AVURLAsset(url: file).load(.duration).seconds > 2.9)
    var edits = Edits(keep: [TimeRange(start: 0, end: 3)], zoom: [])
    edits.frame.background = .video(file)
    edits.frame.spacing = Sides(all: 0.5)
    edits.frame.blur = 0
    edits.cursor.visible = false
    let edited = try await EditedVideo.make(project: project, info: info, events: [], edits: edits)
    let generator = AVAssetImageGenerator(asset: edited.composition)
    generator.videoComposition = edited.videoComposition
    (generator.requestedTimeToleranceBefore, generator.requestedTimeToleranceAfter) = (.zero, .zero)
    for t in [0.5, 1.5, 2.5] {
        let frame = CIImage(cgImage: try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image)
        let top = rgba(frame, 4, frame.extent.height - 4), bottom = rgba(frame, 4, 4)
        #expect(top[0] > 150 && top[2] < 90, "em \(t) s o alto devia ser vermelho: \(top)")
        #expect(bottom[2] > 150 && bottom[0] < 90, "em \(t) s embaixo devia ser azul: \(bottom)")
    }
}
