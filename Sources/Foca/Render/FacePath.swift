import Foundation

/// O centro do rosto suavizado ao longo do tempo da gravação, para o corte da câmera ir atrás dele sem tremer: uma
/// mola lenta, e só anda quando o rosto sai de uma folga em volta de onde o corte está. Calculado uma vez.
struct FacePath: Sendable {
    static let stiffness = 30.0
    static let mass = 1.0
    static let damping = 2 * (stiffness * mass).squareRoot()  // crítico: chega sem passar do ponto
    /// O rosto mexe dentro disso (fração do quadro da câmera) e o corte fica parado: ninguém fica imóvel.
    static let deadZone = 0.04

    let samples: [SIMD4<Float>]  // x, y; `Simulation.rate` por segundo

    /// nil sem nenhum rosto achado: a câmera fica centrada.
    init?(_ track: FaceTrack, duration: Double) {
        guard let first = track.points.first else { return nil }
        let dt = Simulation.step
        let every = Int((1 / dt / Simulation.rate).rounded())
        let count = Int((max(duration, 0) / dt).rounded(.up)) + 2
        var position = SIMD2(first.x, first.y), velocity = SIMD2<Double>.zero, target = position
        var index = 0
        var samples: [SIMD4<Float>] = []
        samples.reserveCapacity(count / every + 1)
        for i in 0..<count {
            let t = Double(i) * dt
            while index < track.points.count, track.points[index].t <= t {
                let p = SIMD2(track.points[index].x, track.points[index].y)
                // Fora da folga, o alvo vai para onde o rosto está; dentro dela, fica (sem rosto, segura o último).
                if abs(p.x - target.x) > Self.deadZone || abs(p.y - target.y) > Self.deadZone { target = p }
                index += 1
            }
            velocity += (Self.stiffness * (target - position) - Self.damping * velocity) / Self.mass * dt
            position += velocity * dt
            if i % every == 0 { samples.append(SIMD4(Float(position.x), Float(position.y), 0, 0)) }
        }
        self.samples = samples
    }

    /// O centro do rosto em `t` (0...1 no quadro da câmera, origem em cima).
    func center(at t: Double) -> CGPoint {
        let s = interpolate(samples, at: t)
        return CGPoint(x: Double(s.x), y: Double(s.y))
    }
}
