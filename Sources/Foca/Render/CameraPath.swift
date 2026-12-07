import CoreGraphics
import Foundation

/// O caminho da câmera (zoom) como função do tempo da gravação. Uma mola por canal (escala em log,
/// âncora x, âncora y) persegue o alvo dado pelos `ZoomSegment`; simulada uma vez em passo fixo.
struct CameraPath: Sendable {
    // Mola do Screen Studio (rigidez 125, massa 1,5) com o amortecimento subido ao crítico, como
    // eles fazem quando a mola passaria do ponto: chega em ~0,6 s sem balançar.
    static let stiffness = 125.0
    static let mass = 1.5
    static let damping = 2 * (stiffness * mass).squareRoot()
    /// Área segura ao seguir o cursor: o cursor pode andar pela metade central da área visível.
    static let safeArea = 0.5
    /// Só zooms encostados (o ímã da faixa e o zoom automático encostam as pontas) ficam ampliados de um para o outro.
    static let bridge = 0.05
    /// Segundos da saída até a tela cheia: o zoom seguinte, separado, só entra em reta se a câmera já voltou toda.
    static let settle = 1.2

    let samples: [SIMD4<Float>]  // escala, âncora x, âncora y, livre; `Simulation.rate` por segundo
    private let middle: SIMD2<Double>
    private let reach: SIMD2<Double>

    /// Quanto do afastamento da âncora ao meio o centro já percorre nesta escala: 0 enquanto a área vista não cabe na tela.
    private static func share(_ scale: Double, reach: SIMD2<Double>) -> SIMD2<Double> { pointwiseMax(.zero, 1 - 1 / (scale * reach)) }

    /// O foco mais próximo de `focus` que mantém a área ampliada dentro da tela gravada que aparece (sem o `crop`).
    static func limit(_ focus: SIMD2<Double>, scale: Double, viewRatio: SIMD2<Double>, crop: Sides = Sides()) -> SIMD2<Double> {
        let half = viewRatio / (2 * scale)
        let low = SIMD2(crop.left, crop.top), high = SIMD2(1 - crop.right, 1 - crop.bottom)
        func axis(_ f: Double, _ half: Double, _ low: Double, _ high: Double) -> Double {
            half < (high - low) / 2 ? min(max(f, low + half), high - half) : (low + high) / 2
        }
        return SIMD2(axis(focus.x, half.x, low.x, high.x), axis(focus.y, half.y, low.y, high.y))
    }

    /// `viewRatio`: tamanho da saída em frações da tela gravada (`RenderLayout.viewRatio`), para o
    /// alvo nunca pedir uma área fora da tela gravada.
    /// `crop`: o recorte da tela; o foco e a área vista ficam dentro do que sobra dela.
    init(zoom: [ZoomSegment], cursor: CursorTrack?, duration: Double, viewRatio: SIMD2<Double> = SIMD2(1, 1), crop: Sides = Sides()) {
        let segments = zoom.filter { $0.end > $0.start }.sorted { $0.start < $1.start }
        // Até quando cada zoom fica ampliado: a saída leva `ramp` e termina no `end` do trecho; se o próximo encosta, a
        // câmera fica ampliada e desliza direto para ele; se está perto sem encostar, a saída começa antes, para voltar à
        // tela cheia até ele começar.
        let holdEnd = segments.indices.map { i -> Double in
            let segment = segments[i]
            var hold = segment.end - ZoomTuning.ramp
            if i + 1 < segments.count {
                let next = segments[i + 1].start
                if next - segment.end < Self.bridge { return max(segment.start, next) }
                hold = min(hold, next - Self.settle)
            }
            return max((segment.start + segment.end) / 2, hold)
        }
        let dt = Simulation.step
        let count = Int((max(duration, 0) / dt).rounded(.up)) + 2
        let every = Int((1 / dt / Simulation.rate).rounded())
        // Sem zoom, a área visível já pode ser menor que a tela (a tela preenchendo a área do 9:16): aí a
        // câmera vai para onde o mouse está, o tempo todo (mouse na direita, mostra a direita; no meio, o meio), e
        // começa onde ele está.
        let cropped = viewRatio.x / (1 - crop.left - crop.right) < 0.999 || viewRatio.y / (1 - crop.top - crop.bottom) < 0.999
        let middle = SIMD2((1 + crop.left - crop.right) / 2, (1 + crop.top - crop.bottom) / 2)
        var focus = segments.first.map { Self.limit(SIMD2($0.x, $0.y), scale: max(1, $0.scale), viewRatio: viewRatio, crop: crop) }
            ?? cursor.map { let c = $0.state(at: 0); return Self.limit(SIMD2(c.x, c.y), scale: 1, viewRatio: viewRatio, crop: crop) } ?? middle
        // A mola persegue um ponto fixo da tela (âncora), não o centro: o centro sai dela pela escala, numa reta do meio até
        // o foco, e a área vista nunca bate no limite da borda (que a prendia ao canto no meio da animação e depois soltava).
        // `reach`: em cada eixo, 1/escala em que a área vista passa a caber na tela. Com a mesma sobra nos dois eixos (a
        // saída na proporção da tela) o caminho é reto; com sobras diferentes, um eixo começa a andar depois do outro.
        let reach = SIMD2(1 - crop.left - crop.right, 1 - crop.top - crop.bottom) / viewRatio
        func share(_ scale: Double) -> SIMD2<Double> { Self.share(scale, reach: reach) }
        func anchoring(_ focus: SIMD2<Double>, scale: Double, keeping anchor: SIMD2<Double>) -> SIMD2<Double> {
            let k = share(scale)  // em 1x sem recorte a âncora não aparece: fica a que estava
            return SIMD2(k.x > 1e-6 ? middle.x + (focus.x - middle.x) / k.x : anchor.x,
                         k.y > 1e-6 ? middle.y + (focus.y - middle.y) / k.y : anchor.y)
        }
        var anchor = anchoring(focus, scale: max(1, segments.first?.scale ?? 1), keeping: middle)
        var position = SIMD3(0, anchor.x, anchor.y), velocity = SIMD3<Double>.zero  // log2(escala), âncora x, y
        var current = -1
        var follow = focus
        var samples: [SIMD4<Float>] = []
        samples.reserveCapacity(count / every + 1)
        var index = 0
        for i in 0..<count {
            let t = Double(i) * dt
            while index < segments.count, t >= holdEnd[index] { index += 1 }
            var scale = 1.0
            if index < segments.count, t >= segments[index].start {
                let segment = segments[index]
                scale = max(1, segment.scale)
                if index != current {
                    current = index
                    follow = SIMD2(segment.x, segment.y)
                }
                if let pan = segment.pans.last(where: { $0.t <= t }) {
                    focus = SIMD2(pan.x, pan.y)
                } else if segment.pans.isEmpty, !segment.pinned, t >= segment.start + ZoomTuning.ramp, let cursor {
                    // Segue o cursor que sai da área segura, deslocando o mínimo para trazê-lo de volta.
                    let c = cursor.state(at: t)
                    if c.opacity > 0.5 {
                        let safe = viewRatio / (2 * scale) * Self.safeArea
                        follow.x = min(max(follow.x, c.x - safe.x), c.x + safe.x)
                        follow.y = min(max(follow.y, c.y - safe.y), c.y + safe.y)
                    }
                    focus = follow
                } else {
                    focus = SIMD2(segment.x, segment.y)
                }
                focus = Self.limit(focus, scale: scale, viewRatio: viewRatio, crop: crop)
            } else if cropped, let cursor {
                let c = cursor.state(at: t)
                if c.opacity > 0.5 { follow = SIMD2(c.x, c.y) }
                focus = Self.limit(follow, scale: 1, viewRatio: viewRatio, crop: crop)
            }
            // Fora de um zoom a âncora fica onde estava: a saída volta pela mesma reta da entrada.
            anchor = anchoring(focus, scale: scale, keeping: anchor)
            // Âncora que não aparece (tela cheia) vai direto à nova: o zoom seguinte não parte do foco do anterior.
            let shown = share(exp2(position.x))
            if shown.x < 1e-3 { position.y = anchor.x; velocity.y = 0 }  // até 1e-3 o salto fica abaixo de um pixel e meio
            if shown.y < 1e-3 { position.z = anchor.y; velocity.z = 0 }
            let target = SIMD3(log2(scale), anchor.x, anchor.y)
            velocity += (Self.stiffness * (target - position) - Self.damping * velocity) / Self.mass * dt
            position += velocity * dt
            if i % every == 0 {
                samples.append(SIMD4(Float(exp2(position.x)), Float(position.y), Float(position.z), 0))
            }
        }
        self.samples = samples
        self.middle = middle
        self.reach = reach
    }

    func pose(at t: Double) -> CameraPose {
        let s = interpolate(samples, at: t)
        let scale = max(1, Double(s.x))
        // O centro sai da âncora interpolada, não das amostras: entre duas amostras ele também fica na reta.
        let center = middle + (SIMD2(Double(s.y), Double(s.z)) - middle) * Self.share(scale, reach: reach)
        return CameraPose(scale: scale, x: center.x, y: center.y)
    }
}

/// Desvio da bolha da câmera como função do tempo da gravação (0 na posição original, 1 na borda oposta, ver
/// `RenderLayout.bubbleRect`), calculado uma vez para sair da frente do cursor no quadro final sem piscar.
struct BubblePath: Sendable {
    let spans: [TimeRange]  // de quando começa a sair até quando começa a voltar

    init(cursor: CursorTrack, camera: CameraPath, layout: RenderLayout, style: CameraStyle) {
        guard !cursor.isEmpty else { spans = []; return }
        let frame = CGRect(origin: .zero, size: layout.output)
        let pad = ZoomTuning.bubblePad * layout.unit
        let lead = ZoomTuning.bubbleLead, slide = ZoomTuning.bubbleSlide, hold = ZoomTuning.bubbleHold
        let dt = 1 / Simulation.rate
        let count = min(cursor.samples.count, camera.samples.count)
        var visits: [(from: Double, to: Double, open: Bool)] = []
        var enter: Double?
        for i in 0..<count {
            let c = cursor.samples[i]
            let inside: Bool
            if (-0.02...1.02).contains(Double(c.x)), (-0.02...1.02).contains(Double(c.y)) {
                let pose = camera.pose(at: Double(i) * dt)
                let point = layout.scenePoint(x: Double(c.x), y: Double(c.y)).applying(layout.camera(pose))
                let zone = layout.bubbleRect(style: style, zoom: pose.scale).insetBy(dx: -pad, dy: -pad).intersection(frame)
                inside = zone.contains(point)
            } else {
                inside = false
            }
            let t = Double(i) * dt
            if inside, enter == nil {
                enter = t
            } else if !inside, let from = enter {
                visits.append((from, t, false))
                enter = nil
            }
        }
        if let from = enter { visits.append((from, Double(count) * dt, true)) }
        // Só a visita que fica: o mouse que passa por cima a caminho de outro lugar, ou o zoom que o arrasta pela bolha, não a tiram.
        let raw = visits.filter { $0.to - $0.from >= ZoomTuning.bubbleDwell }.map { visit in
            let start = visit.from == 0 ? -slide : visit.from - lead
            return TimeRange(start: start, end: visit.open ? .infinity : max(start + slide, visit.to + hold))
        }
        var merged: [TimeRange] = []
        for span in raw {
            // Não começa a voltar se já precisaria sair de novo antes de pousar no canto original.
            if let last = merged.last, span.start <= last.end + slide {
                merged[merged.count - 1].end = max(last.end, span.end)
            } else {
                merged.append(span)
            }
        }
        spans = merged
    }

    init() { spans = [] }

    func dodge(at t: Double) -> Double {
        let slide = ZoomTuning.bubbleSlide
        guard let span = spans.first(where: { t < $0.end + slide }), t > span.start else { return 0 }
        if t < span.start + slide { return smoothstep((t - span.start) / slide) }
        if t <= span.end { return 1 }
        return 1 - smoothstep((t - span.end) / slide)
    }
}
