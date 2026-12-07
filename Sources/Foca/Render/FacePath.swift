import Foundation
import Synchronization

/// O corte da câmera atrás do rosto ao longo da gravação. O rosto balança à vontade numa folga em volta do meio do corte
/// sem mexê-lo; ao passar dela, o corte vai junto, sem ficar para trás (lê o rosto um pouco à frente: a gravação já
/// existe); e quando o rosto para depois de andar de verdade, o corte volta a centrá-lo. A folga é uma fração do pedaço
/// da câmera que aparece (`window`), então cada forma tem a sua; cada janela é calculada uma vez e guardada. Travado
/// (`locked`), o corte é o próprio rosto, só sem o tremido da detecção.
final class FacePath: Sendable {
    static let stiffness = 120.0
    static let damping = 2 * stiffness.squareRoot()  // crítico: chega sem passar do ponto
    /// O rosto anda até isso da metade da janela, a partir do meio do corte, sem mexê-lo.
    static let slack = 0.5
    static let lead = 0.25    // segundos à frente em que o corte lê o rosto: anda junto em vez de correr atrás
    static let settle = 0.6   // segundos sem puxar o corte para ele voltar a centrar o rosto
    static let gap = 0.5      // sem rosto por mais que isso, o corte segura o último lugar em vez de deslizar até o próximo
    /// Travado: a média do rosto em ±isso (segundos), centrada no instante, tira o tremido da detecção sem atrasar.
    static let lockSmoothing = 0.15

    private let points: [FaceTrack.Point]
    private let duration: Double
    private let paths = Mutex<[SIMD2<Int>: [SIMD4<Float>]]>([:])

    /// nil sem nenhum rosto achado: a câmera fica centrada.
    init?(_ track: FaceTrack, duration: Double) {
        guard !track.points.isEmpty else { return nil }
        points = track.points
        self.duration = duration
    }

    /// O pedaço da câmera inteira (fração de cada eixo) que `area` mostra quando a câmera recortada por `crop`, de tamanho
    /// `camera`, a preenche.
    static func window(showing area: CGSize, of camera: CGSize, crop: Sides) -> SIMD2<Double> {
        guard camera.width > 0, camera.height > 0 else { return SIMD2(1, 1) }
        let fill = max(area.width / camera.width, area.height / camera.height)
        return SIMD2(area.width / (camera.width * fill) * (1 - crop.left - crop.right),
                     area.height / (camera.height * fill) * (1 - crop.top - crop.bottom))
    }

    /// O meio do corte em `t` (0...1 no quadro da câmera, origem em cima) para uma janela `window` (`window(showing:)`).
    /// `locked`: o rosto sempre no meio, para onde for (`CameraStyle.centersFace`), no lugar da folga.
    func center(at t: Double, window: SIMD2<Double>, locked: Bool = false) -> CGPoint {
        // Centésimos: arrastar o recorte ou o tamanho não enche o guardado de janelas quase iguais. Travado, a janela não
        // importa: um caminho só.
        let key = locked ? SIMD2(-1, -1) : SIMD2(Int((window.x * 100).rounded()), Int((window.y * 100).rounded()))
        let samples = paths.withLock { $0[key] } ?? {
            let made = locked ? lockedPath() : path(window: SIMD2(Double(key.x), Double(key.y)) / 100)
            // Um vídeo usa duas ou três janelas; arrastar o tamanho ou o recorte passa por dezenas, que não ficam guardadas.
            paths.withLock { if $0.count >= 4 { $0.removeAll() }; $0[key] = made }
            return made
        }()
        let s = interpolate(samples, at: t)
        return CGPoint(x: Double(s.x), y: Double(s.y))
    }

    /// O rosto em cada amostra, com a média centrada de `lockSmoothing`: como a gravação já existe, ver um pouco à frente
    /// e um pouco atrás tira o tremido sem o corte ficar para trás.
    private func lockedPath() -> [SIMD4<Float>] {
        let dt = 1 / Simulation.rate
        let count = Int((max(duration, 0) * Simulation.rate).rounded(.up)) + 2
        var index = 0
        let raw = (0..<count).map { i -> SIMD2<Double> in
            let t = Double(i) * dt
            while index < points.count, points[index].t <= t { index += 1 }
            return faceNear(index, at: t)
        }
        var sums = [SIMD2<Double>.zero]  // somas acumuladas: cada média sai em tempo constante
        sums.reserveCapacity(count + 1)
        for p in raw { sums.append(sums[sums.count - 1] + p) }
        let half = Int((Self.lockSmoothing * Simulation.rate).rounded())
        return (0..<count).map { i in
            let from = max(i - half, 0), to = min(i + half, count - 1)
            let mean = (sums[to + 1] - sums[from]) / Double(to - from + 1)
            return SIMD4(Float(mean.x), Float(mean.y), 0, 0)
        }
    }

    private func path(window: SIMD2<Double>) -> [SIMD4<Float>] {
        let zone = Self.slack * window / 2
        let dt = Simulation.step
        let every = Int((1 / dt / Simulation.rate).rounded())
        let count = Int((max(duration, 0) / dt).rounded(.up)) + 2
        var cut = faceNear(points.firstIndex { $0.t > Self.lead } ?? points.count, at: Self.lead), position = cut, velocity = SIMD2<Double>.zero
        var pulled = SIMD2<Double>.zero, last = SIMD2(-Double.infinity, -Double.infinity)
        var samples: [SIMD4<Float>] = []
        samples.reserveCapacity(count / every + 1)
        var index = 0  // o primeiro ponto depois do instante lido, para não procurar do começo a cada passo
        for i in 0..<count {
            let t = Double(i) * dt
            while index < points.count, points[index].t <= t + Self.lead { index += 1 }
            let target = faceNear(index, at: t + Self.lead)
            for axis in 0..<2 {
                let off = target[axis] - cut[axis]
                if abs(off) > zone[axis] {
                    // Passou da folga: o corte anda o que passou, e o rosto fica na beira dela.
                    let moved = target[axis] - (off > 0 ? zone[axis] : -zone[axis])
                    pulled[axis] += abs(moved - cut[axis])
                    cut[axis] = moved
                    last[axis] = t
                } else if t - last[axis] > Self.settle {
                    // Parou depois de andar de verdade (mais que a folga): centra. Um empurrão pequeno no balanço fica onde está.
                    if pulled[axis] >= zone[axis] { cut[axis] = target[axis] }
                    pulled[axis] = 0
                }
            }
            velocity += (Self.stiffness * (cut - position) - Self.damping * velocity) * dt
            position += velocity * dt
            if i % every == 0 { samples.append(SIMD4(Float(position.x), Float(position.y), 0, 0)) }
        }
        return samples
    }

    /// O rosto em `t`, entre dois pontos achados (`next`: o primeiro depois de `t`); num buraco longo, segura o de antes.
    private func faceNear(_ next: Int, at t: Double) -> SIMD2<Double> {
        guard next < points.count else { return SIMD2(points[points.count - 1].x, points[points.count - 1].y) }
        let b = points[next]
        guard next > 0 else { return SIMD2(b.x, b.y) }
        let a = points[next - 1]
        let k = b.t - a.t > Self.gap ? 0 : (t - a.t) / (b.t - a.t)
        return SIMD2(a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k)
    }
}
