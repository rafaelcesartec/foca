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

extension [TimeRange] {
    mutating func moveEdge(_ i: Int, start: Bool, to t: Double, duration: Double) {
        guard indices.contains(i) else { return }
        let lo = self[safe: i - 1]?.end ?? 0
        let hi = self[safe: i + 1]?.start ?? duration
        if start { self[i].start = Swift.max(lo, Swift.min(t, self[i].end - 1.0 / 60)) }
        else { self[i].end = Swift.min(hi, Swift.max(t, self[i].start + 1.0 / 60)) }
    }
}

extension Edits {
    /// Se cada instante do vídeo editado ainda mostra o mesmo ponto da gravação: só assim o intervalo marcado continua
    /// valendo depois de uma edição. Dividir não muda isso (a `Timeline` junta as metades); aparar, apagar, mudar a ordem
    /// ou a velocidade mudam.
    func keepsTiming(of old: Edits) -> Bool {
        let a = Timeline(keep: keep).keep, b = Timeline(keep: old.keep).keep
        return a.count == b.count && zip(a, b).allSatisfy { abs($0.start - $1.start) < 1e-9 && abs($0.end - $1.end) < 1e-9 && $0.speed == $1.speed }
    }

    /// Divide os trechos nas duas pontas de `range` e devolve, em ordem, os que ficam dentro dele. Uma ponta a menos de
    /// `minClip` de uma emenda cai nela (o `split` não divide ali): o trecho entra ou sai inteiro, pelo meio dele.
    mutating func splitAround(_ range: TimeRange) -> [Int] {
        split(atEdited: range.start)
        split(atEdited: range.end)
        let starts = clipEditedStarts
        return keep.indices.filter { range.contains(starts[$0] + keep[$0].editedDuration / 2) }
    }

    /// Cada limite pertence ao tempo editado. Uma cópia ou um trecho acelerado só muda onde foi marcado.
    mutating func splitSelection(_ ranges: [TimeRange]) -> [Int] {
        let starts = clipEditedStarts
        var parts: [TimeRange] = [], inside: [Int] = []
        for (clip, start) in zip(keep, starts) {
            let end = start + clip.editedDuration
            let spans = ranges.filter { $0.start < end && $0.end > start }
            var cursor = clip.start
            func append(_ until: Double, selected: Bool) {
                guard until - cursor > 1e-9 else { return }
                var part = clip
                part.start = cursor
                part.end = until
                if cursor > clip.start { part.transition = .none }
                if selected { inside.append(parts.count) }
                parts.append(part)
                cursor = until
            }
            for span in spans {
                append(clip.start + (span.start - start) * clip.speed, selected: false)
                append(min(clip.end, clip.start + (span.end - start) * clip.speed), selected: true)
            }
            append(clip.end, selected: false)
        }
        keep = parts
        return inside
    }

    mutating func deleteEdited(_ range: TimeRange) throws {
        try retainSelection([range], keeping: false)
    }

    /// A prévia e o corte definitivo usam a mesma montagem, inclusive nos intervalos descontínuos.
    mutating func retainSelection(_ ranges: [TimeRange], keeping: Bool) throws {
        guard !ranges.isEmpty, ranges.allSatisfy({ $0.duration >= Self.minClip - 1e-9 }) else {
            throw FocaError.message(String(localized: "O intervalo é curto demais."))
        }
        var cut = self
        let inside = Set(cut.splitSelection(ranges))
        guard !inside.isEmpty else { throw FocaError.message(String(localized: "O intervalo é curto demais.")) }
        guard keeping || inside.count < cut.keep.count else {
            throw FocaError.message(String(localized: "Não dá para apagar o vídeo inteiro."))
        }
        cut.keepParts { i, part in inside.contains(i) == keeping ? [part] : [] }
        self = cut
    }

    mutating func setSource(_ source: Source, on: Bool, inEdited ranges: [TimeRange], hasCamera: Bool) {
        for i in splitSelection(ranges) { setSource(source, on, clip: i, hasCamera: hasCamera) }
    }

    func hasBlur(inEdited ranges: [TimeRange]) -> Bool {
        zip(keep, clipEditedStarts).contains { clip, start in
            !clip.blurAreas.isEmpty && ranges.contains { $0.start < start + clip.editedDuration && start < $0.end }
        }
    }

    mutating func blur(_ area: Sides?, inEdited ranges: [TimeRange]) {
        guard area != nil || hasBlur(inEdited: ranges) else { return }
        for i in splitSelection(ranges) {
            if let area { keep[i].blurAreas.append(area) } else { keep[i].blurAreas = [] }
        }
    }

    var editedMarkers: [Double] { markerPositions([]).map(\.t) }

    func markerPositions(_ marks: [RecordingMark]) -> [(t: Double, original: Double, text: String?)] {
        let timeline = Timeline(keep: keep)
        // O nome dado no editor ganha do texto da gravação; vazio é "sem nome".
        let texts = Dictionary((markerNames + marks).map { ($0.t, $0.text) }, uniquingKeysWith: { first, _ in first })
        return markers.flatMap { original in
            let text = texts[original].flatMap { $0.isEmpty ? nil : $0 }
            return timeline.editedTimes(original).map { (t: $0, original: original, text: text) }
        }.sorted { $0.t < $1.t }
    }

    /// O fim do trecho é exclusivo. Devolve o instante editado onde o marcador entrou.
    @discardableResult
    mutating func addMarker(atEdited time: Double) -> Double? {
        let timeline = Timeline(keep: keep)
        let duration = timeline.duration
        guard duration > 0, time.isFinite, time >= 0, time <= duration else { return nil }
        let t = time == duration ? max(0, time - 1e-6) : time
        let original = timeline.sourceTime(t)
        guard !markers.contains(original) else { return nil }
        markers.append(original)
        return t
    }

    mutating func toggleMarker(atEdited time: Double, tolerance: Double) {
        guard time >= 0, time <= Timeline(keep: keep).duration else { return }
        if let original = markerPosition(near: time, tolerance: tolerance)?.original {
            markerNames.removeAll { $0.t == original }
            markers.removeAll { $0 == original }
        } else {
            addMarker(atEdited: time)
        }
    }

    /// Dá nome ao marcador que está em `time` (vídeo editado). Vazio tira o nome; igual ao texto da gravação não guarda nada.
    mutating func nameMarker(atEdited time: Double, _ text: String, marks: [RecordingMark]) {
        guard let original = markerPosition(near: time, tolerance: 1e-5)?.original else { return }
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        markerNames.removeAll { $0.t == original }
        if name != (marks.first { $0.t == original }?.text ?? "") { markerNames.append(RecordingMark(t: original, text: name)) }
    }

    /// O marcador mais perto de `time` (vídeo editado), a até `tolerance` segundos dele.
    /// Menu, M, ⇧M e a remoção passam por aqui: o exato ganha por ser o mais perto, nunca o primeiro da lista.
    func editedMarker(near time: Double, tolerance: Double) -> Double? { markerPosition(near: time, tolerance: tolerance)?.t }

    /// Como `editedMarker(near:)`, com o segundo da gravação do marcador achado.
    private func markerPosition(near time: Double, tolerance: Double) -> (t: Double, original: Double)? {
        guard time.isFinite else { return nil }
        return markerPositions([]).min { abs($0.t - time) < abs($1.t - time) }
            .flatMap { abs($0.t - time) <= tolerance ? (t: $0.t, original: $0.original) : nil }
    }

    /// O marcador seguinte (ou anterior) a `time` no vídeo editado.
    func editedMarker(from time: Double, forward: Bool) -> Double? {
        let times = editedMarkers
        // Folga de 1e-5, a mesma do "exato": marcadores a milésimos (trecho acelerado) não são pulados.
        return forward ? times.first { $0 > time + 1e-5 } : times.last { $0 < time - 1e-5 }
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
