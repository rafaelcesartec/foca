import Foundation

/// Os efeitos de clique (`CursorStyle.ClickStyle`) como função do progresso 0...1 desde o clique. Medidas em pixels de
/// referência (lado menor do vídeo = 1080): quem desenha multiplica por `RenderLayout.unit` e pelo zoom.
enum ClickEffect {
    enum Mark: Equatable {
        case ring(radius: Double, width: Double)
        case disk(radius: Double)
        case spoke(angle: Double, from: Double, to: Double, width: Double)  // traço em raio, de `from` a `to` do centro
    }

    /// Quanto o efeito dura, em segundos.
    static func duration(_ style: CursorStyle.ClickStyle) -> Double {
        switch style {
        case .ripple: 0.7
        case .dot: CursorTrack.ripple
        case .burst: 0.5
        }
    }

    /// As peças a desenhar nesse instante, com a opacidade de cada uma (0...1); vazio fora de 0..<1.
    static func marks(_ style: CursorStyle.ClickStyle, progress p: Double) -> [(mark: Mark, alpha: Double)] {
        guard p >= 0, p < 1 else { return [] }
        let open = 1 - pow(1 - p, 3)  // abre rápido e assenta
        // Todos crescem de dentro para fora; muda só o desenho.
        switch style {
        case .ripple:  // uma onda: o anel abre e o meio fica oco; o clique duplo dá duas, uma por clique
            return [(.ring(radius: 8 + 44 * open, width: 3), smoothstep(p / 0.1) * (1 - smoothstep(p)))]
        case .dot:  // o pulso de antes: cresce rápido, aparece e some suave
            return [(.disk(radius: 4 + 54 * open), 0.6 * smoothstep(p / 0.15) * (1 - smoothstep((p - 0.15) / 0.75)))]
        case .burst:  // faísca: oito traços disparam do centro; a ponta de dentro alcança a de fora e eles somem lá longe
            let tail = max(0, p - 0.18) / 0.82
            let outer = 6 + 52 * open, inner = 6 + 52 * (1 - pow(1 - tail, 3))
            let alpha = smoothstep(p / 0.05) * (1 - smoothstep((p - 0.55) / 0.45))
            return (0..<8).map { (.spoke(angle: Double($0) * .pi / 4, from: inner, to: outer, width: 4 - 2 * p), alpha) }
        }
    }
}
