import Foundation

/// O que falta para refazer `recording.json` e `events.json` se o app cair no meio da gravação: escrito no começo
/// (`recording.partial.json`) e reescrito quando muda. Os eventos ficam ao lado, em `events.partial.jsonl`.
/// Os tempos são do relógio do host, o mesmo do PTS dos quadros.
struct PartialRecording: Codable, Equatable, Sendable {
    var createdAt: Date
    var kind: RecordingInfo.Kind
    var pixelsPerPoint: Double
    var hasDesktop: Bool
    var displaySize: CGSize?
    var cursors: [CursorImage] = []
    /// O primeiro quadro da tela; até ele chegar, o instante em que a captura começou.
    var start: Double
    var pauses: [Range<Double>] = []  // as já terminadas
    var openPause: Double?            // o começo da pausa em andamento
    var pausedViaMouse: [Bool] = []   // por pausa, na ordem: começou pelo menu da foca
    var resumedViaMouse: [Bool] = []
    var marks: [RecordingMark]?
    var maximumQuality: Bool?

    func markTime(at now: Double) -> Double {
        max(0, now - start - pauses.reduce(0) { $0 + ($1.upperBound - $1.lowerBound) })
    }

    /// Todas as pausas para alinhar os eventos; a que ficou aberta vale até o fim.
    var allPauses: [Range<Double>] { pauses + (openPause.map { [$0..<Double.infinity] } ?? []) }
}
