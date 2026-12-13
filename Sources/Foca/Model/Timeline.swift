import Foundation

/// Converte entre o tempo do vídeo editado (depois dos cortes) e o tempo da gravação original.
struct Timeline: Equatable, Sendable {
    let keep: [TimeRange]  // na ordem do vídeo; um trecho pode vir antes de outro anterior na gravação, ou repetir

    init(keep: [TimeRange]) {
        var merged: [TimeRange] = []
        for range in keep where range.end > range.start {
            // Só junta o que segue direto na gravação, na mesma velocidade (as duas partes de um "Dividir").
            if let last = merged.last, abs(range.start - last.end) < 1e-9, range.speed == last.speed {
                merged[merged.count - 1].end = range.end
            } else {
                merged.append(range)
            }
        }
        self.keep = merged
    }

    /// Duração do vídeo editado.
    var duration: Double { keep.reduce(0) { $0 + $1.editedDuration } }

    /// Tempo da gravação que aparece no instante `t` do vídeo editado (limitado ao vídeo).
    func sourceTime(_ t: Double) -> Double {
        guard let (range, offset) = clip(atEdited: t) else { return keep.last?.end ?? 0 }
        return range.start + offset * range.speed
    }

    /// Velocidade do trecho que toca no instante `t` do vídeo editado; além do fim, a do último.
    func speed(atEdited t: Double) -> Double { (clip(atEdited: t)?.range ?? keep.last)?.speed ?? 1 }

    /// O trecho que toca no instante `t` e quantos segundos editados já passaram dentro dele.
    private func clip(atEdited t: Double) -> (range: TimeRange, offset: Double)? {
        var remaining = max(0, t)
        for range in keep {
            if remaining < range.editedDuration { return (range, remaining) }
            remaining -= range.editedDuration
        }
        return nil
    }

    /// Tempo da gravação logo antes de `t`: numa emenda, o fim do trecho de antes (para a ponta final de um bloco).
    func sourceEnd(_ t: Double) -> Double { sourceTime(t - 1e-6) + 1e-6 }

    /// Instante do vídeo editado em que aparece o tempo `t` da gravação pela primeira vez; nil se foi cortado.
    func editedTime(_ t: Double) -> Double? { editedTimes(t).first }

    /// Como `editedTime`, mas um tempo cortado dá a emenda onde ele estaria: o começo do primeiro trecho que vem depois
    /// dele na gravação (sem nenhum, o fim do vídeo).
    func editedTimeOrSplice(_ t: Double) -> Double {
        if let edited = editedTime(t) { return edited }
        var before = 0.0, next: (start: Double, at: Double)?
        for range in keep {
            if range.start > t, range.start < next?.start ?? .infinity { next = (range.start, before) }
            before += range.editedDuration
        }
        return next?.at ?? before
    }

    /// Todos os instantes do vídeo editado em que aparece o tempo `t` da gravação (um trecho duplicado aparece duas vezes).
    func editedTimes(_ t: Double) -> [Double] {
        var before = 0.0, times: [Double] = []
        for range in keep {
            if range.contains(t) { times.append(before + (t - range.start) / range.speed) }
            before += range.editedDuration
        }
        return times
    }

    /// As emendas: instante do vídeo editado em que um trecho encosta no seguinte, com o tempo da gravação em que o de
    /// antes termina (`end`) e o de depois começa (`start`), as velocidades dos dois e a transição (`transition`, por
    /// `duration` segundos) que o trecho de depois guarda. O começo e o fim do vídeo não são emendas, nem a troca de
    /// velocidade onde a gravação continua (sem salto, como a reaceleração dentro de um clipe).
    var seams: [(at: Double, end: Double, start: Double, speedBefore: Double, speedAfter: Double,
                 transition: TimeRange.Transition, duration: Double)] {
        var at = 0.0
        return zip(keep, keep.dropFirst()).compactMap { before, after in
            at += before.editedDuration
            return after.jumps(from: before)
                ? (at, before.end, after.start, before.speed, after.speed, after.transition, after.transitionDuration) : nil
        }
    }

    /// A emenda mais próxima do instante `t` do vídeo editado; `offset` = t − emenda (negativo antes dela).
    func seam(near t: Double) -> (offset: Double, end: Double, start: Double, speedBefore: Double, speedAfter: Double,
                                  transition: TimeRange.Transition, duration: Double)? {
        seams.min { abs(t - $0.at) < abs(t - $1.at) }
            .map { (t - $0.at, $0.end, $0.start, $0.speedBefore, $0.speedAfter, $0.transition, $0.duration) }
    }

    /// Para um arquivo que começa `delay` segundos depois da gravação: que pedaço dele entra em cada trecho mantido
    /// e em que instante do vídeo editado. O que cairia antes do começo do arquivo fica vazio.
    func segments(delay: Double) -> [(file: TimeRange, at: Double)] {
        var at = 0.0
        return keep.compactMap { range in
            defer { at += range.editedDuration }
            let early = max(0, delay - range.start)
            guard early < range.duration else { return nil }
            return (TimeRange(start: range.start + early - delay, end: range.end - delay, speed: range.speed), at + early / range.speed)
        }
    }
}

// Também no Model: o Render precisa saber onde cada trecho e cada fonte desligada caem no vídeo editado.
extension Edits {
    /// Se o trecho `i` começa numa emenda: o primeiro não tem, e um que continua direto o de antes também não.
    func startsAtSeam(_ i: Int) -> Bool { keep.indices.contains(i) && i > 0 && keep[i].jumps(from: keep[i - 1]) }

    /// Onde cada trecho mantido começa no vídeo editado. `keep` pode ter trechos encostados depois de
    /// "Dividir"; a `Timeline` os junta, mas o editor os mostra separados.
    var clipEditedStarts: [Double] {
        var at = 0.0
        return keep.map { range in
            defer { at += range.editedDuration }
            return at
        }
    }

    /// Partes de um intervalo da gravação que aparecem no vídeo editado, em tempo editado. `joined`: junta as partes
    /// que se encostam no vídeo editado (bom para um bloco como o zoom); falso para quem desenha o conteúdo de cada
    /// parte, como a onda do som, porque duas partes encostadas podem vir de pontos distantes da gravação.
    func editedPieces(of segment: TimeRange, joined: Bool = true) -> [TimeRange] {
        var pieces: [TimeRange] = []
        for (range, offset) in zip(keep, clipEditedStarts) {
            let lo = max(segment.start, range.start), hi = min(segment.end, range.end)
            guard hi > lo else { continue }
            let piece = TimeRange(start: offset + (lo - range.start) / range.speed, end: offset + (hi - range.start) / range.speed)
            if joined, let last = pieces.last, abs(last.end - piece.start) < 1e-9 {
                pieces[pieces.count - 1].end = piece.end  // trechos encostados depois de "Dividir"
            } else {
                pieces.append(piece)
            }
        }
        return pieces
    }

    /// A câmera automática troca a tela pela câmera depois de tanto tempo sem nada acontecer na tela.
    static let autoCameraAfter = 15.0
    /// Ela entra meio segundo depois de a tela parar e a tela volta meio segundo antes de a pessoa mexer.
    static let autoCameraPadding = 0.5
    /// Mexida mais curta que isto, sem clique, tecla nem som (o pé que bate na mesa e trisca o mouse), não tira a câmera.
    static let autoCameraBump = 1.0

    /// Se a fonte está ligada na faixa inteira (abas Apresentador e Som do inspetor). Sem câmera gravada, a tela é o vídeo.
    func onInTrack(_ source: Source, hasCamera: Bool) -> Bool {
        switch source {
        case .screen: !hasCamera || shown.contains(.screen)
        case .camera: hasCamera && shown.contains(.camera)
        case .system, .microphone: shown.contains(source)
        }
    }

    /// Se a câmera aparece na faixa inteira pela regra do Apresentador: ligada no vídeo todo e, com a tela também ligada
    /// ali, numa aparência que a mostra (Ocultar e Orbe a tiram). Com a tela desligada na faixa ela fica, para o vídeo não esvaziar.
    func cameraInTrack(hasCamera: Bool) -> Bool {
        onInTrack(.camera, hasCamera: hasCamera) && (camera.look.showsCamera || !onInTrack(.screen, hasCamera: hasCamera))
    }

    /// Se a câmera automática troca a tela pela câmera neste trecho: a regra ligada, a tela parada ali (`TimeRange.still`),
    /// tela e câmera ligadas na faixa e uma aparência que mostra a câmera. A escolha do trecho (`sources`) ganha dela.
    func autoCameraActs(on clip: TimeRange, hasCamera: Bool) -> Bool {
        autoCamera && clip.still && camera.look.showsCamera && onInTrack(.screen, hasCamera: hasCamera) && onInTrack(.camera, hasCamera: hasCamera)
    }

    /// Se a fonte aparece (ou se ouve) no instante `t` do vídeo editado. Vale, do mais forte para o mais fraco: o que o
    /// trecho escolheu, a faixa com a fonte desligada, a regra do Apresentador (Ocultar e Orbe tiram a câmera), a câmera
    /// automática (nos trechos de tela parada, só com tela e câmera ligadas na faixa) e a faixa. Tela e câmera nunca somem juntas: sobra a tela.
    /// `starts`: `clipEditedStarts` já calculado, para quem pergunta muitas vezes seguidas (`offPieces`).
    func isOn(_ source: Source, atEdited t: Double, hasCamera: Bool, starts: [Double]? = nil) -> Bool {
        guard let i = Self.clipIndex(atEdited: t, starts: starts ?? clipEditedStarts) else { return onInTrack(source, hasCamera: hasCamera) }
        let clip = keep[i]
        func resolved(_ source: Source) -> Bool {
            if let chosen = clip.sources[source] { return chosen }
            if source == .screen || source == .camera, autoCameraActs(on: clip, hasCamera: hasCamera) { return source == .camera }
            return source == .camera ? cameraInTrack(hasCamera: hasCamera) : onInTrack(source, hasCamera: hasCamera)
        }
        guard hasCamera else { return source == .screen || source != .camera && resolved(source) }  // sem câmera, a tela é o vídeo
        switch source {
        case .screen: return resolved(.screen) || !resolved(.camera)
        case .camera: return resolved(.camera)
        case .system, .microphone: return resolved(source)
        }
    }

    /// O volume do som da tela ou da voz na faixa inteira (abas Apresentador e Som do inspetor).
    func trackVolume(_ source: Source) -> Double { source == .system ? audio.systemVolume : audio.microphoneVolume }

    /// O volume do som da tela ou da voz no trecho `i`: o dele, ou o da faixa.
    func volume(_ source: Source, clip i: Int) -> Double {
        keep.indices.contains(i) ? keep[i].volumes[source] ?? trackVolume(source) : trackVolume(source)
    }

    /// O quanto se ouve do som da tela ou da voz no trecho `i`: o volume dele, ou 0 com a fonte desligada no trecho ou na faixa.
    func audible(_ source: Source, clip i: Int, hasCamera: Bool) -> Double {
        guard keep.indices.contains(i) else { return 0 }
        return keep[i].sources[source] ?? onInTrack(source, hasCamera: hasCamera) ? volume(source, clip: i) : 0
    }

    /// Onde o volume da fonte muda no vídeo editado (tempo editado) e para quanto: um por trecho, do primeiro ao último.
    func volumeSteps(_ source: Source) -> [(start: Double, volume: Double)] {
        zip(clipEditedStarts, keep.indices).map { ($0, volume(source, clip: $1)) }
    }

    /// Onde a fonte está desligada no vídeo editado, em tempo editado, pela regra de `isOn`: muda só de um trecho para outro.
    func offPieces(_ source: Source, hasCamera: Bool) -> [TimeRange] {
        let starts = clipEditedStarts
        var pieces: [TimeRange] = []
        for (lo, hi) in zip(starts, starts.dropFirst() + [Timeline(keep: keep).duration]) where hi - lo > 1e-9 {
            // As posições dos trechos uma vez só: recalcular a cada pedaço fazia a conta crescer com o quadrado dos trechos.
            guard !isOn(source, atEdited: (lo + hi) / 2, hasCamera: hasCamera, starts: starts) else { continue }
            if let last = pieces.last, abs(last.end - lo) < 1e-9 { pieces[pieces.count - 1].end = hi } else {
                pieces.append(TimeRange(start: lo, end: hi))
            }
        }
        return pieces
    }

    /// Os trechos parados `ranges` (tempos da gravação) que ainda duram o mínimo no vídeo editado: os cortes comem parte
    /// deles, e um que sobra curto faria a câmera piscar. Conta o mínimo sem a folga das duas pontas.
    func longEnough(_ ranges: [TimeRange]) -> [TimeRange] {
        ranges.filter { range in
            editedPieces(of: range).reduce(0) { $0 + $1.duration } >= Self.autoCameraAfter - 2 * Self.autoCameraPadding - 1e-6
        }
    }

    /// A câmera automática vira trechos de verdade: divide os trechos nas bordas de cada tela parada (`ranges`, tempos da
    /// gravação, de `still.json`) que dura o mínimo e marca os de dentro (`TimeRange.still`), como se a pessoa tivesse
    /// cortado ali. Só com a regra ligada e uma vez: com algum trecho já marcado, valem os trechos, que a pessoa pode ter mexido.
    mutating func markStill(_ ranges: [TimeRange]) {
        guard autoCamera, !keep.contains(where: \.still) else { return }
        let long = longEnough(ranges)
        keep = keep.splitting(at: long.flatMap { [$0.start, $0.end] })
        // A mesma folga de `splitting`: uma borda a menos de 1 ms da ponta do trecho não o divide, e ele entra inteiro.
        for i in keep.indices where long.contains(where: { $0.start <= keep[i].start + 1e-3 && keep[i].end <= $0.end + 1e-3 }) {
            keep[i].still = true
        }
    }

    /// O trecho que está no instante `t` do vídeo editado.
    func clipIndex(atEdited t: Double) -> Int? { Self.clipIndex(atEdited: t, starts: clipEditedStarts) }

    /// O último trecho que começa até `t`, por busca binária nos começos (crescentes).
    static func clipIndex(atEdited t: Double, starts: [Double]) -> Int? {
        var lo = 0, hi = starts.count  // o primeiro começo depois de `t` fica em [lo, hi]
        while lo < hi {
            let mid = (lo + hi) / 2
            if starts[mid] <= t { lo = mid + 1 } else { hi = mid }
        }
        return lo > 0 ? lo - 1 : nil
    }
}

extension [TimeRange] {
    /// A lista com `range` incluído, ordenada e sem sobreposições.
    func adding(_ range: TimeRange) -> [TimeRange] {
        var merged: [TimeRange] = []
        for r in (self + [range]).filter({ $0.end > $0.start }).sorted(by: { $0.start < $1.start }) {
            if let last = merged.last, r.start <= last.end { merged[merged.count - 1].end = Swift.max(last.end, r.end) } else { merged.append(r) }
        }
        return merged
    }

    /// A lista sem o que cai em `range`.
    func removing(_ range: TimeRange) -> [TimeRange] {
        flatMap { r -> [TimeRange] in
            guard range.start < r.end, r.start < range.end else { return [r] }
            return [TimeRange(start: r.start, end: range.start), TimeRange(start: range.end, end: r.end)].filter { $0.end > $0.start }
        }
    }
}
