import Foundation

/// Legenda em arquivo .srt, para levar a legenda a outro player. A fonte da verdade continua sendo `captions.tracks`
/// no edits.json; o .srt é só saída, nos tempos do vídeo editado.
enum SRT {
    struct Cue: Equatable, Sendable {
        var start: Double
        var end: Double
        var text: String
    }

    static func format(_ cues: [Cue]) -> String {
        cues.enumerated().map { i, cue in "\(i + 1)\n\(time(cue.start)) --> \(time(cue.end))\n\(cue.text)\n" }.joined(separator: "\n")
    }

    private static func time(_ t: Double) -> String {
        let ms = Int((max(0, t) * 1000).rounded())
        return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
    }
}

extension Edits {
    /// As frases de `language` como deixas do .srt, nos tempos do vídeo editado: uma por pedaço que aparece (um trecho
    /// duplicado mostra a frase duas vezes; a frase cortada some), em ordem. Vazio sem legenda nesse idioma.
    func srtCues(language: String, range: TimeRange? = nil) -> [SRT.Cue] {
        (captions?.tracks[language] ?? []).filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.flatMap { line in
            editedCaptions(line).compactMap { piece -> SRT.Cue? in
                let origin = range?.start ?? 0
                let start = max(piece.start, origin), end = min(piece.end, range?.end ?? piece.end)
                return start < end ? SRT.Cue(start: start - origin, end: end - origin, text: piece.text) : nil
            }
        }
        .sorted { $0.start < $1.start }
    }
}
