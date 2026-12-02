import Foundation

// O intervalo marcado na linha do tempo: um pedaço do vídeo editado, de um ponto a outro, por cima dos trechos.
// As contas dele como funções puras; tempos editados, salvo quando o nome diz outra coisa.

extension TimeRange {
    /// O intervalo de `a` a `b`, em qualquer ordem, dentro do vídeo; nil se fica mais curto que um quadro a 60 fps.
    static func marked(from a: Double, to b: Double, duration: Double) -> TimeRange? {
        let lo = min(max(0, min(a, b)), duration), hi = min(max(0, max(a, b)), duration)
        return hi - lo >= 1.0 / 60 ? TimeRange(start: lo, end: hi) : nil
    }

    /// I: o começo vai para `t`; o fim fica se ainda vier depois, senão vai ao fim do vídeo.
    static func markingStart(_ range: TimeRange?, at t: Double, duration: Double) -> TimeRange? {
        marked(from: t, to: range.flatMap { $0.end > t ? $0.end : nil } ?? duration, duration: duration)
    }

    /// O: o fim vai para `t`; o começo fica se ainda vier antes, senão vai ao começo do vídeo.
    static func markingEnd(_ range: TimeRange?, at t: Double, duration: Double) -> TimeRange? {
        marked(from: range.flatMap { $0.start < t ? $0.start : nil } ?? 0, to: t, duration: duration)
    }
}

extension Edits {
    /// Se cada instante do vídeo editado ainda mostra o mesmo ponto da gravação: só assim o intervalo marcado continua
    /// valendo depois de uma edição. Dividir não muda isso (a `Timeline` junta as metades); aparar, apagar, mudar a ordem
    /// ou a velocidade mudam.
    func keepsTiming(of old: Edits) -> Bool {
        let a = Timeline(keep: keep).keep, b = Timeline(keep: old.keep).keep
        return a.count == b.count && zip(a, b).allSatisfy { $0.start == $1.start && $0.end == $1.end && $0.speed == $1.speed }
    }

    /// Divide os trechos nas duas pontas de `range` e devolve, em ordem, os que ficam dentro dele. Uma ponta a menos de
    /// `minClip` de uma emenda cai nela (o `split` não divide ali): o trecho entra ou sai inteiro, pelo meio dele.
    mutating func splitAround(_ range: TimeRange) -> [Int] {
        split(atEdited: range.start)
        split(atEdited: range.end)
        let starts = clipEditedStarts
        return keep.indices.filter { range.contains(starts[$0] + keep[$0].editedDuration / 2) }
    }

    /// Apaga o intervalo e fecha o buraco, trecho a trecho pelo índice (a cópia de um trecho duplicado fica): zooms e
    /// legendas somem com o que cobriam e os áudios trazidos andam junto, como num corte. Erro, sem mudar nada, se ele é
    /// curto demais ou levaria o vídeo inteiro.
    mutating func deleteEdited(_ range: TimeRange) throws {
        var cut = self
        let inside = cut.splitAround(range)
        guard !inside.isEmpty else { throw FocaError.message(String(localized: "O intervalo é curto demais.")) }
        guard inside.count < cut.keep.count else { throw FocaError.message(String(localized: "Não dá para apagar o vídeo inteiro.")) }
        cut.delete(Set(inside.map(EditorSelection.clip)))
        self = cut
    }

    /// Divide nas pontas do intervalo e põe `speed` nos trechos de dentro. Devolve onde eles ficaram no vídeo editado: a
    /// velocidade muda a duração. Erro, sem mudar nada, se nenhum trecho cabe nele.
    mutating func setSpeed(_ speed: Double, inEdited range: TimeRange) throws -> TimeRange {
        var cut = self
        let inside = cut.splitAround(range)
        guard let first = inside.first, let last = inside.last, TimeRange.speeds.contains(speed) else {
            throw FocaError.message(String(localized: "O intervalo é curto demais."))
        }
        let changed = inside.contains { cut.keep[$0].speed != speed }
        for i in inside { cut.setSpeed(i, speed) }
        let starts = cut.clipEditedStarts
        if changed { self = cut }  // a mesma velocidade: nada de dividir à toa
        return TimeRange(start: starts[first], end: starts[last] + cut.keep[last].editedDuration)
    }

    /// O pedaço da gravação que um zoom no intervalo cobre: um zoom é um bloco só da gravação, então vai do começo do
    /// intervalo até onde a gravação segue sem salto (um corte ou um trecho fora de ordem encerram o zoom). Nil se
    /// nenhum trecho cabe nele.
    func zoomBlock(forEdited range: TimeRange) -> TimeRange? {
        var cut = self
        let inside = cut.splitAround(range)
        guard let first = inside.first else { return nil }
        var block = TimeRange(start: cut.keep[first].start, end: cut.keep[first].end)
        for i in inside.dropFirst() {
            guard abs(cut.keep[i].start - block.end) < 1e-6 else { break }
            block.end = cut.keep[i].end
        }
        return block
    }

    /// Um zoom novo cobrindo `block` (tempo da gravação), focado onde o mouse estava: os zooms que ele pega recuam até as
    /// bordas dele, e o que sobra mais curto que `minZoom` sai. Devolve o índice do novo; nil, sem mexer em nada, se o
    /// bloco é curto demais para um zoom (entre dois zooms ou no fim da gravação).
    mutating func addZoom(covering block: TimeRange, events: [InputEvent], duration: Double) -> Int? {
        var new = self
        new.zoom = zoom.flatMap { z -> [ZoomSegment] in
            guard z.start < block.end, block.start < z.end else { return [z] }
            var before = z, after = z
            (before.end, after.start) = (block.start, block.end)
            return [before, after].filter { $0.end - $0.start >= Self.minZoom }
        }
        guard let i = new.addZoom(at: block.start, length: max(block.duration, Self.minZoom), events: events, duration: duration) else { return nil }
        self = new
        return i
    }
}
