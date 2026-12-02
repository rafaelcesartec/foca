import Observation

/// Instante do vídeo editado. Fica fora do `EditorModel` para que, a cada tick da reprodução, só o
/// cursor de reprodução e o relógio redesenhem, e não a linha do tempo inteira.
@MainActor @Observable
final class PlayheadClock {
    var time = 0.0 { didSet { let t = Int((max(0, time) * 10).rounded()); if tenths != t { tenths = t } } }
    private(set) var tenths = 0  // o relógio mostra décimos: quem só o lê redesenha 10 vezes por segundo, não 30
    var skim: Double?  // o instante sob o ponteiro na linha do tempo, com o vídeo parado
    var isPlaying = false
    var rate: Float = 0  // a velocidade do player (negativa para trás); 0 parado
}
