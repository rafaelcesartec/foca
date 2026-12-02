import Foundation

/// Um pedaço do texto do vídeo editado, na folha "Cortar pelo texto": uma palavra, uma frase sem o tempo das palavras
/// (escrita à mão ou traduzida) ou uma pausa longa entre duas falas.
struct TranscriptPiece: Equatable, Sendable {
    var text: String?   // nil numa pausa
    var start: Double   // tempo da gravação
    var end: Double
    var at: Double      // onde começa no vídeo editado
    var clip: Int       // o trecho da `Timeline` em que cai
    var line: Int?      // a frase do idioma mostrado; nil numa pausa

    var isPause: Bool { text == nil }
}

extension Edits {
    /// Pausa a partir da qual o texto mostra uma marca "· 1,8 s ·" que se escolhe e se apaga como uma palavra.
    static let longPause = 1.0
    /// O que fica de cada lado de uma pausa apagada, para as palavras não colarem (a mesma folga do corte de silêncios).
    static let pauseBreath = 0.2

    /// O texto do vídeo editado, na ordem em que toca: as palavras que começam num trecho mantido (a regra de
    /// `Caption.kept(in:)`), as frases sem tempo das palavras que ainda aparecem e as pausas longas entre elas.
    func transcript() -> [TranscriptPiece] {
        guard let captions, let lines = captions.tracks[captions.language] else { return [] }
        var pieces: [TranscriptPiece] = []
        var placed = Set<Int>()  // frase sem tempos das palavras: entra uma vez, no primeiro trecho em que aparece
        var at = 0.0
        for (c, clip) in Timeline(keep: keep).keep.enumerated() {
            defer { at += clip.editedDuration }
            func edited(_ t: Double) -> Double { at + (max(t, clip.start) - clip.start) / clip.speed }
            var inClip: [TranscriptPiece] = []
            for (l, line) in lines.enumerated() {
                if let words = line.words, words.map(\.text).joined(separator: " ") == line.text {
                    for w in words where clip.contains(w.start) {
                        inClip.append(TranscriptPiece(text: w.text, start: w.start, end: w.end, at: edited(w.start), clip: c, line: l))
                    }
                } else if !placed.contains(l), line.start < clip.end, clip.start < line.end, !line.text.isEmpty {
                    placed.insert(l)
                    inClip.append(TranscriptPiece(text: line.text, start: line.start, end: line.end, at: edited(line.start), clip: c, line: l))
                }
            }
            inClip.sort { $0.at < $1.at }
            var heard = -Double.infinity  // o fim mais tarde até aqui: as duas fontes podem falar ao mesmo tempo
            for piece in inClip {
                if heard.isFinite, piece.start - heard >= Self.longPause {
                    pieces.append(TranscriptPiece(text: nil, start: heard, end: piece.start, at: edited(heard), clip: c, line: nil))
                }
                pieces.append(piece)
                heard = max(heard, piece.end)
            }
        }
        return pieces
    }

    /// Os pedaços da gravação que apagar `chosen` tira, para `cut`. Cada palavra vai do começo dela até o começo da
    /// seguinte da mesma frase (não sobra meia sílaba nem silêncio dobrado); a última de uma frase, até o fim dela; e
    /// entre duas escolhidas, até a seguinte. Nunca passa do trecho em que está, nem pega uma palavra não escolhida.
    /// Uma pausa apagada sozinha deixa `pauseBreath` de cada lado.
    // shortcut: `cut` tira o tempo da gravação em todo trecho (as duas cópias de um duplicado) e some com a sobra menor que
    // `minClip` (uma palavra curta entre dois cortes); se incomodar, cortar pelo tempo editado como `deleteEdited`.
    func transcriptCuts(_ pieces: [TranscriptPiece], chosen: ClosedRange<Int>) -> [TimeRange] {
        let clips = Timeline(keep: keep).keep
        return chosen.compactMap { i -> TimeRange? in
            guard pieces.indices.contains(i), clips.indices.contains(pieces[i].clip) else { return nil }
            let piece = pieces[i], clip = clips[piece.clip]
            func neighbor(_ j: Int) -> TranscriptPiece? { pieces.indices.contains(j) && pieces[j].clip == piece.clip ? pieces[j] : nil }
            let next = neighbor(i + 1), nextChosen = next != nil && chosen.contains(i + 1)
            var start = piece.start, end = piece.end
            if let next {
                end = nextChosen ? max(end, next.start)
                    : next.line == piece.line && piece.line != nil ? next.start
                    : min(end, next.start)
            }
            if piece.isPause {
                if neighbor(i - 1) == nil || !chosen.contains(i - 1) { start += Self.pauseBreath }
                if !nextChosen { end -= Self.pauseBreath }
            }
            start = max(start, clip.start)
            end = min(end, clip.end)
            return end > start ? TimeRange(start: start, end: end) : nil
        }
    }
}
