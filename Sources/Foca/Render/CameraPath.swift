import CoreGraphics
import Foundation

/// O caminho da câmera (zoom) como função do tempo da gravação. Uma mola por canal (escala em log,
/// foco x, foco y) persegue o alvo dado pelos `ZoomSegment`; simulada uma vez em passo fixo.
struct CameraPath: Sendable {
    // Mola do Screen Studio (rigidez 125, massa 1,5) com o amortecimento subido ao crítico, como
    // eles fazem quando a mola passaria do ponto: chega em ~0,6 s sem balançar.
    static let stiffness = 125.0
    static let mass = 1.5
    static let damping = 2 * (stiffness * mass).squareRoot()
    /// Área segura ao seguir o cursor: o cursor pode andar pela metade central da área visível.
    static let safeArea = 0.5
    /// Zooms separados por menos que isso não saem do zoom entre um e outro.
    static let bridge = 1.0

    let samples: [SIMD4<Float>]  // escala, x, y, livre; `Simulation.rate` por segundo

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
        // Até quando cada zoom fica ampliado: a saída leva `ramp` e termina no `end` do trecho;
        // se o próximo começa logo, a câmera fica ampliada e desliza direto para ele.
        let holdEnd = segments.indices.map { i -> Double in
            let segment = segments[i]
            if i + 1 < segments.count, segments[i + 1].start - segment.end < Self.bridge {
                return max(segment.start, segments[i + 1].start)
            }
            return max((segment.start + segment.end) / 2, segment.end - ZoomTuning.ramp)
        }
        let dt = Simulation.step
        let count = Int((max(duration, 0) / dt).rounded(.up)) + 2
        let every = Int((1 / dt / Simulation.rate).rounded())
        // Sem zoom, a área visível já pode ser menor que a tela (a tela preenchendo a área do 9:16): aí a
        // câmera vai para onde o mouse está, o tempo todo (mouse na direita, mostra a direita; no meio, o meio), e
        // começa onde ele está.
        let cropped = viewRatio.x / (1 - crop.left - crop.right) < 0.999 || viewRatio.y / (1 - crop.top - crop.bottom) < 0.999
        let middle = SIMD2((1 + crop.left - crop.right) / 2, (1 + crop.top - crop.bottom) / 2)
        var focus = segments.first.map { SIMD2($0.x, $0.y) }
            ?? cursor.map { let c = $0.state(at: 0); return Self.limit(SIMD2(c.x, c.y), scale: 1, viewRatio: viewRatio, crop: crop) } ?? middle
        var position = SIMD3(0, focus.x, focus.y), velocity = SIMD3<Double>.zero  // log2(escala), x, y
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
            // Fora de um zoom o foco fica onde estava: a saída amplia de volta pelo mesmo ponto.
            let target = SIMD3(log2(scale), focus.x, focus.y)
            velocity += (Self.stiffness * (target - position) - Self.damping * velocity) / Self.mass * dt
            position += velocity * dt
            if i % every == 0 {
                samples.append(SIMD4(Float(exp2(position.x)), Float(position.y), Float(position.z), 0))
            }
        }
        self.samples = samples
    }

    func pose(at t: Double) -> CameraPose {
        let s = interpolate(samples, at: t)
        return CameraPose(scale: max(1, Double(s.x)), x: Double(s.y), y: Double(s.z))
    }
}

/// Desvio da bolha da câmera como função do tempo da gravação (0 no canto original, 1 no outro canto
/// do mesmo lado), calculado uma vez para sair da frente do cursor no quadro final sem piscar.
struct BubblePath: Sendable {
    let spans: [TimeRange]  // de quando começa a sair até quando começa a voltar

    init(cursor: CursorTrack, camera: CameraPath, layout: RenderLayout, style: CameraStyle) {
        guard !cursor.isEmpty else { spans = []; return }
        let frame = CGRect(origin: .zero, size: layout.output)
        let pad = ZoomTuning.bubblePad * layout.unit
        let lead = ZoomTuning.bubbleLead, slide = ZoomTuning.bubbleSlide, hold = ZoomTuning.bubbleHold
        let dt = 1 / Simulation.rate
        let count = min(cursor.samples.count, camera.samples.count)
        var raw: [TimeRange] = []
        var enter: Double?
        for i in 0..<count {
            let c = cursor.samples[i], s = camera.samples[i]
            let inside: Bool
            if (-0.02...1.02).contains(Double(c.x)), (-0.02...1.02).contains(Double(c.y)) {
                let pose = CameraPose(scale: max(1, Double(s.x)), x: Double(s.y), y: Double(s.z))
                let point = layout.scenePoint(x: Double(c.x), y: Double(c.y)).applying(layout.camera(pose))
                let zone = layout.bubbleRect(style: style, zoom: pose.scale).insetBy(dx: -pad, dy: -pad).intersection(frame)
                inside = zone.contains(point)
            } else {
                inside = false
            }
            let t = Double(i) * dt
            if inside, enter == nil {
                enter = i == 0 ? -slide : t - lead
            } else if !inside, let start = enter {
                raw.append(TimeRange(start: start, end: max(start + slide, t + hold)))
                enter = nil
            }
        }
        if let start = enter { raw.append(TimeRange(start: start, end: .infinity)) }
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
