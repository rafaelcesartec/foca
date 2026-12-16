import Foundation

/// Simulação física num passo fixo: o resultado depende só dos dados, nunca da taxa de frames.
enum Simulation {
    static let step = 1.0 / 240
    /// Amostras guardadas por segundo; o meio é interpolado.
    static let rate = 120.0
}

/// O cursor redesenhado como função do tempo da gravação: posição suavizada, visibilidade e cliques.
/// Calculado uma vez por edição; o compositor só amostra.
struct CursorTrack: Sendable {
    struct Click: Equatable, Sendable {
        var down: Double
        var up: Double
        var x: Double
        var y: Double
    }

    static let hideAfter = 2.0      // segundos parado até começar a sumir
    static let fadeOut = 0.3
    static let fadeIn = 0.15
    static let typingGap = 1.0      // segundos entre duas teclas para contarem como digitação seguida
    static let typingWake = 0.005   // o mouse andar mais que isso (fração da tela, ~10 px) traz o cursor de volta; menos é tremida
    static let idleTolerance = 2.0 / 1920  // movimento menor que isso (fração da largura) é tremor
    static let press = 0.23         // duração do "afundar" do clique
    static let ripple = 0.45        // duração do círculo do clique

    let samples: [SIMD4<Float>]     // x, y, opacidade, inclinação; `Simulation.rate` por segundo
    let clicks: [Click]
    let shapes: [(t: Double, id: String)]

    /// Sem nenhuma posição do mouse (gravação só da câmera): não há cursor para desenhar.
    let isEmpty: Bool

    init(events: [InputEvent], duration: Double, style: CursorStyle) {
        let positions = events.filter { [.move, .down, .up, .cursor].contains($0.kind) }.sorted { $0.t < $1.t }
        isEmpty = positions.isEmpty
        var clicks: [Click] = []
        // `positions` está em ordem de tempo: o `up` de cada clique só anda para a frente.
        let ups = positions.filter { $0.kind == .up }.map(\.t)
        var u = 0
        for event in positions where event.kind == .down {
            while u < ups.count, ups[u] < event.t { u += 1 }
            clicks.append(Click(down: event.t, up: u < ups.count ? ups[u] : event.t + 0.1, x: event.x, y: event.y))
        }
        self.clicks = clicks
        let typing = style.hideWhileTyping ? Self.hiddenWhileTyping(events) : []
        var t0 = 0  // o próximo trecho de `typing` que ainda não acabou
        shapes = events.compactMap { e in e.kind == .cursor ? e.cursor.map { (e.t, $0) } : nil }.sorted { $0.t < $1.t }

        // Mola criticamente amortecida: suavização 0 segue cru, 1 desliza bem (ω de 30 a 9 rad/s; os
        // presets do Screen Studio ficam entre 9 e 23).
        let smoothing = min(max(style.smoothing, 0), 1)
        let omega = 30 * pow(0.3, smoothing)
        let dt = Simulation.step
        let count = Int((max(duration, 0) / dt).rounded(.up)) + 2
        let every = Int((1 / dt / Simulation.rate).rounded())
        var raw = SIMD2(positions.first?.x ?? 0.5, positions.first?.y ?? 0.5)
        var p = raw, v = SIMD2<Double>.zero, previous = raw
        var anchor = raw, lastActive = 0.0, opacity = 1.0
        var tilt = 0.0, spin = 0.0
        var next = 0, afterClick = 0
        var samples: [SIMD4<Float>] = []
        samples.reserveCapacity(count / every + 1)
        for i in 0..<count {
            let t = Double(i) * dt
            while next < positions.count, positions[next].t <= t {
                let e = positions[next]
                raw = SIMD2(e.x, e.y)
                if e.kind == .down, e.independentPointer == true, e.isInside, smoothing >= 0.01 {
                    // Sem trajeto físico, a mola chegaria depois do clique. A ponta precisa estar no alvo ao apertar.
                    let start = min(samples.count, max(afterClick, samples.count - Int(Self.fadeIn * Simulation.rate)))
                    for index in start..<samples.count {
                        let f = Float(smoothstep(Double(index - start + 1) / Double(samples.count - start)))
                        let target = SIMD4(Float(e.x), Float(e.y), 1, samples[index].w)
                        samples[index] += (target - samples[index]) * f
                    }
                    p = raw
                    v = .zero
                    opacity = 1
                }
                if e.kind == .down || e.kind == .up {
                    lastActive = e.t
                    afterClick = samples.count + 1
                }
                next += 1
            }
            if abs(raw.x - anchor.x) > Self.idleTolerance || abs(raw.y - anchor.y) > Self.idleTolerance {
                anchor = raw
                lastActive = t
            }
            if smoothing < 0.01 {
                p = raw
            } else {
                v += (omega * omega * (raw - p) - 2 * omega * v) * dt
                p += v * dt
            }
            // A inclinação persegue a velocidade numa mola pouco amortecida: ao parar, balança um pouco e assenta.
            let speed = i == 0 ? 0 : (p.x - previous.x) / dt
            previous = p
            let lean = -Self.tiltMax * min(max(speed / Self.tiltFull, -1), 1)
            spin += (Self.tiltOmega * Self.tiltOmega * (lean - tilt) - 2 * Self.tiltDamping * Self.tiltOmega * spin) * dt
            tilt = min(max(tilt + spin * dt, -Self.tiltMax), Self.tiltMax)
            let idle = t - lastActive - Self.hideAfter
            var target = style.hideWhenIdle ? 1 - smoothstep(idle / Self.fadeOut) : 1
            while t0 < typing.count, typing[t0].upperBound <= t { t0 += 1 }
            if t0 < typing.count, typing[t0].lowerBound <= t {
                target = min(target, 1 - smoothstep((t - typing[t0].lowerBound) / Self.fadeOut))
            }
            if p.x < -0.02 || p.x > 1.02 || p.y < -0.02 || p.y > 1.02 { target = 0 }
            opacity = target < opacity ? target : min(target, opacity + dt / Self.fadeIn)
            if i % every == 0 { samples.append(SIMD4(Float(p.x), Float(p.y), Float(opacity), Float(tilt))) }
        }
        self.samples = samples
    }

    /// Os únicos campos do estilo que o `init` lê; tamanho, formato e efeitos só mudam o desenho.
    /// Quem acrescentar leitura de outro campo de `CursorStyle` no `init` tem que pô-lo aqui.
    static func sameTrack(_ a: CursorStyle, _ b: CursorStyle) -> Bool {
        a.smoothing == b.smoothing && a.hideWhenIdle == b.hideWhenIdle && a.hideWhileTyping == b.hideWhileTyping
    }

    /// Os trechos em que digitar esconde o cursor: começam na segunda tecla de digitação (a menos de `typingGap`
    /// da anterior) e acabam num clique ou quando o mouse anda mais que `typingWake` desde que o cursor sumiu.
    static func hiddenWhileTyping(_ events: [InputEvent]) -> [Range<Double>] {
        var spans: [Range<Double>] = []
        var lastKey: Double?, start: Double?
        var position: SIMD2<Double>?, anchor: SIMD2<Double>?
        for e in events.sorted(by: { $0.t < $1.t }) {
            if e.isTyping {
                if start == nil, let last = lastKey, e.t - last < typingGap { (start, anchor) = (e.t, position) }
                lastKey = e.t
            } else if e.kind == .move || e.kind == .down {
                let p = SIMD2(e.x, e.y)
                if let s = start {
                    let a = anchor ?? p
                    anchor = a
                    if e.kind == .down || abs(p.x - a.x) > typingWake || abs(p.y - a.y) > typingWake {
                        spans.append(s..<e.t)
                        (start, lastKey) = (nil, nil)  // depois de voltar, são precisas duas teclas novas
                    }
                }
                position = p
            }
        }
        if let start { spans.append(start..<Double.infinity) }
        return spans
    }

    /// Posição suavizada (0...1, origem em cima) e opacidade no tempo `t` da gravação.
    func state(at t: Double) -> (x: Double, y: Double, opacity: Double) {
        let s = interpolate(samples, at: t)
        return (Double(s.x), Double(s.y), Double(s.z))
    }

    /// Escala do cursor ao clicar: afunda, fica afundado enquanto o botão está preso e volta ao soltar.
    func pressScale(at t: Double) -> Double {
        guard let click = clicks.last(where: { $0.down <= t }) else { return 1 }
        let held = min((min(t, click.up) - click.down) / Self.press, 0.5)
        let p = t < click.up ? held : held + (t - click.up) / Self.press
        guard p < 1 else { return 1 }
        return max(0.72, 1 - sin(p * .pi) * 0.08 * 2.5)
    }

    /// A inclinação do cursor em `t`, em radianos no sentido do Core Image (positivo = anti-horário): andando para a direita, a
    /// ponta vai na frente e o corpo fica para trás (horário); cresce com a velocidade até `tiltMax`, a `tiltFull` larguras da
    /// tela por segundo, e ao parar volta a zero com um balanço curto. Sai do caminho já suavizado, então não treme.
    func tilt(at t: Double) -> Double { Double(interpolate(samples, at: t).w) }

    static let tiltMax = 15 * Double.pi / 180
    static let tiltFull = 0.4
    static let tiltOmega = 14.0   // rad/s: assenta em ~0,4 s
    static let tiltDamping = 0.5  // abaixo de 1 passa um pouco do ponto: o balanço

    /// Os cliques cujo efeito, de `duration` segundos, ainda aparece, do mais velho ao mais novo, com o progresso 0...1:
    /// num clique duplo o efeito do primeiro continua enquanto o do segundo começa.
    func ripples(at t: Double, duration: Double = Self.ripple) -> [(click: Click, progress: Double)] {
        var active: [(click: Click, progress: Double)] = []
        for click in clicks.reversed() where click.down <= t {  // `clicks` está em ordem de tempo
            guard t < click.down + duration else { break }
            active.insert((click, (t - click.down) / duration), at: 0)
        }
        return active
    }

    /// Id do formato do cursor (ver `RecordingInfo.cursors`); nil antes do primeiro evento de formato.
    func shape(at t: Double) -> String? {
        shapes.last { $0.t <= t }?.id
    }
}

func smoothstep(_ x: Double) -> Double {
    let x = min(max(x, 0), 1)
    return x * x * (3 - 2 * x)
}

/// Amostra `samples` (a `Simulation.rate` por segundo, desde 0) no tempo `t`, interpolando.
func interpolate(_ samples: [SIMD4<Float>], at t: Double) -> SIMD4<Float> {
    guard let last = samples.last else { return .zero }
    let position = max(0, t) * Simulation.rate
    let i = Int(position)
    guard i + 1 < samples.count else { return last }
    let f = Float(position - Double(i))
    return samples[i] + (samples[i + 1] - samples[i]) * f
}
