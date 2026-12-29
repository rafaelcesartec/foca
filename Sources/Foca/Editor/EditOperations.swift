import Foundation

// Operações do editor como funções puras sobre `Edits`: as views só as chamam, e os testes as cobrem.
// Tempos em segundos da gravação original, salvo quando o nome diz "edited".

extension Edits {
    static let minClip = 0.1  // trecho mais curto que um corte ou aparo pode deixar
    static let minZoom = 0.5
    static let newZoomLength = ZoomTuning.hold + 2 * ZoomTuning.ramp
    static let zoomScales = ZoomTuning.scales  // a ampliação que o editor deixa escolher

    // MARK: Trechos (clips)

    private func cutPoint(atEdited t: Double) -> (Int, Double)? {
        let starts = clipEditedStarts
        guard let i = Self.clipIndex(atEdited: t, starts: starts) else { return nil }
        let s = keep[i].start + (t - starts[i]) * keep[i].speed
        guard s - keep[i].start >= Self.minClip, keep[i].end - s >= Self.minClip else { return nil }
        return (i, s)
    }

    func trimmedRange(atEdited t: Double, keepAfter: Bool) -> TimeRange? {
        guard let (i, _) = cutPoint(atEdited: t) else { return nil }
        let start = clipEditedStarts[i]
        return keepAfter ? TimeRange(start: start, end: t) : TimeRange(start: t, end: start + keep[i].editedDuration)
    }

    /// Divide o trecho que está no instante `t` do vídeo editado (tempo editado: um trecho duplicado tem o mesmo
    /// tempo da gravação nas duas cópias). Falso se `t` fica rente a uma ponta ou fora do vídeo.
    @discardableResult
    mutating func split(atEdited t: Double) -> Bool {
        guard let (i, s) = cutPoint(atEdited: t) else { return false }
        var right = keep[i]  // a metade da direita herda a velocidade
        right.start = s
        right.transition = .none  // a emenda de antes é a do começo da esquerda; esta, que encosta, não tem efeito
        keep.insert(right, at: i + 1)
        keep[i].end = s
        return true
    }

    /// Apaga o pedaço do trecho sob `t` (tempo editado) antes dele (`keepAfter`) ou depois. Falso rente a uma ponta.
    @discardableResult
    mutating func trimToPlayhead(atEdited t: Double, keepAfter: Bool) -> Bool {
        guard let (i, s) = cutPoint(atEdited: t) else { return false }
        return keepParts { n, r in
            n == i ? [keepAfter ? TimeRange(start: s, end: r.end) : TimeRange(start: r.start, end: s)] : [r]
        }
    }

    /// Põe uma cópia do trecho `i` logo depois dele; o que vem depois anda junto. Devolve o índice da cópia.
    @discardableResult
    mutating func duplicateClip(_ i: Int) -> Int? {
        guard keep.indices.contains(i) else { return nil }
        let end = clipEditedStarts[i] + keep[i].editedDuration
        var copy = keep[i]
        copy.transition = .none  // a emenda entre o original e a cópia é nova
        keep.insert(copy, at: i + 1)
        rippleMedia(at: end, by: keep[i].editedDuration)
        return i + 1
    }

    /// Leva o trecho `i` para a junção `j` (0 = antes do primeiro, `keep.count` = depois do último). Os áudios
    /// trazidos ficam onde estão. Devolve o índice novo do trecho.
    @discardableResult
    mutating func moveClip(_ i: Int, to j: Int) -> Int {
        guard keep.indices.contains(i), (0...keep.count).contains(j) else { return i }
        let to = j > i ? j - 1 : j
        keep.insert(keep.remove(at: i), at: to)
        return to
    }

    /// Põe os trechos na ordem `order` (os índices de agora, cada um uma vez). Diferente de `moveClip`, os áudios
    /// trazidos vão junto com o trecho em que começam, no mesmo ponto dele. Falso se `order` não é uma ordem dos trechos.
    @discardableResult
    mutating func reorderClips(_ order: [Int]) -> Bool {
        guard order.sorted() == Array(keep.indices) else { return false }
        let oldStarts = clipEditedStarts
        let owners = sounds.map { clipIndex(atEdited: $0.start) }
        keep = order.map { keep[$0] }
        let newStarts = clipEditedStarts
        let position = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        for (i, owner) in owners.enumerated() {
            guard let owner, let p = position[owner] else { continue }
            sounds[i].start += newStarts[p] - oldStarts[owner]
        }
        settleMedia()
        return true
    }

    /// A junção entre trechos mais perto de `t` (tempo editado), no sentido de `moveClip`.
    func clipJunction(nearest t: Double) -> Int {
        let junctions = clipEditedStarts + [Timeline(keep: keep).duration]
        return junctions.indices.min { abs(junctions[$0] - t) < abs(junctions[$1] - t) } ?? 0
    }

    /// Apaga de uma vez os itens selecionados (trechos, zooms, frases, áudios). Sempre sobra pelo
    /// menos um trecho: se todos estão na lista, os trechos ficam.
    mutating func delete(_ items: Set<EditorSelection>) {
        let clips = Set(items.compactMap { if case .clip(let i) = $0 { i } else { nil } })
        if !clips.isEmpty { keepParts { n, range in clips.contains(n) ? [] : [range] } }
        // Do maior índice para o menor: apagar um item não muda o índice dos que vêm antes dele.
        for item in items.sorted(by: { ($0.index ?? 0) > ($1.index ?? 0) }) {
            switch item {
            case .clip: break  // trechos já saíram
            case .zoom(let i): deleteZoom(i)
            case .caption(let i): deleteCaption(i)
            case .media(let kind, let i): deleteMedia(kind, i)
            }
        }
    }

    /// Uma cópia só com os trechos `clips` (índices de `keep`), na ordem em que tocam: apaga os outros como o ⌫ do editor,
    /// então música, zooms e legendas acompanham. Vazio ou com um índice que não existe: devolve `self`.
    func excerpt(clips: Set<Int>) -> Edits {
        guard !clips.isEmpty, clips.allSatisfy(keep.indices.contains) else { return self }
        var copy = self
        copy.delete(Set(keep.indices.filter { !clips.contains($0) }.map(EditorSelection.clip)))
        if hasPresenter {
            copy.sounds.removeAll { $0.presenter != nil }
            var to = 0.0
            for (i, at) in clipEditedStarts.enumerated() where clips.contains(i) {
                let duration = keep[i].editedDuration
                for var clip in sounds where clip.presenter != nil {
                    let lo = max(at, clip.start), hi = min(at + duration, clip.span.end)
                    guard hi > lo + 1e-8 else { continue }
                    if lo > clip.start { clip.fadeIn = 0 }
                    if hi < clip.span.end { clip.fadeOut = 0 }
                    clip.offset += lo - clip.start
                    clip.start = to + (lo - at)
                    clip.length = hi - lo
                    copy.sounds.append(clip)
                }
                to += duration
            }
        }
        return copy
    }

    /// Uma cópia só com o pedaço de `start` a `end` (tempo do vídeo editado): divide nas duas pontas e fica com os trechos de
    /// dentro (`splitAround`).
    func excerpt(fromEdited start: Double, to end: Double) throws -> Edits {
        let total = Timeline(keep: keep).duration
        guard start >= 0, start < end, end <= total + 1e-6 else {
            throw FocaError.message(String(localized: "O começo e o fim ficam dentro do vídeo editado (de 0 a \(String(format: "%.1f", total)) s), com o começo antes do fim."))
        }
        var cut = self
        let inside = Set(cut.splitAround(TimeRange(start: start, end: end)))
        guard !inside.isEmpty else { throw FocaError.message(String(localized: "Nenhum trecho do vídeo cai entre \(start) e \(end) s.")) }
        return cut.excerpt(clips: inside)
    }

    /// O mesmo item depois de uma mudança de `old` para estas edições; nil se ele não existe mais. A seleção segue o
    /// item pelo valor, e não pelo índice: dividir, reordenar, desfazer e a escrita do agente mudam os índices.
    func following(_ item: EditorSelection, from old: Edits) -> EditorSelection? {
        switch item {
        case .clip(let i): return followClip(i, from: old).map(EditorSelection.clip)
        case .zoom(let i): return Self.follow(i, old.zoom, zoom).map(EditorSelection.zoom)
        case .media(let kind, let i):
            return Self.follow(i, old[keyPath: kind.clips], self[keyPath: kind.clips]).map { EditorSelection.media(kind, $0) }
        case .caption(let i):
            let lines = { (e: Edits) in e.captions.flatMap { $0.tracks[$0.language] } ?? [] }
            return Self.follow(i, lines(old), lines(self)).map(EditorSelection.caption)
        }
    }

    /// Como `follow` para um trecho; ao dividir, a metade da esquerda (que manteve o começo) continua sendo o trecho.
    private func followClip(_ i: Int, from old: Edits) -> Int? {
        if let j = Self.follow(i, old.keep, keep) { return j }
        let split = old.keep.indices.contains(i) && keep.indices.contains(i) && keep[i].start == old.keep[i].start && keep[i].end < old.keep[i].end
        return split ? i : nil
    }

    /// Onde o item `i` de `old` está em `new`: no mesmo lugar, onde ele foi parar, ou no mesmo lugar se foi ele que mudou
    /// (aparo, escala, texto). Itens iguais seguem a primeira cópia quando o próprio índice mudou.
    private static func follow<T: Equatable>(_ i: Int, _ old: [T], _ new: [T]) -> Int? {
        guard old.indices.contains(i) else { return nil }
        if new.indices.contains(i), new[i] == old[i] { return i }
        if let j = new.firstIndex(of: old[i]) { return j }
        return old.count == new.count && new.indices.contains(i) ? i : nil
    }

    /// Troca cada trecho pelas partes dele que ficam (`kept`, em ordem, dentro do trecho) e puxa para trás os áudios
    /// trazidos que vinham depois de cada parte tirada, para continuarem sobre o mesmo conteúdo. Não muda nada
    /// e devolve falso se não sobraria trecho nenhum.
    @discardableResult
    mutating func keepParts(_ kept: (Int, TimeRange) -> [TimeRange]) -> Bool {
        var result: [TimeRange] = [], removed: [TimeRange] = []  // removed: em tempo editado, antes da mudança
        var at = 0.0
        var gone = false  // o trecho de antes sumiu inteiro: a emenda que sobra é nova, em corte seco
        for (n, range) in keep.enumerated() {
            var cursor = range.start
            let pieces = kept(n, range)
            for (p, var piece) in pieces.enumerated() {
                // Quem corta cria `TimeRange(start:end:)` novo; a velocidade volta aqui, uma vez, para todos. A emenda
                // do começo do trecho fica com a primeira parte; as que um corte abre no meio nascem em corte seco.
                if piece.start > cursor { removed.append(TimeRange(start: at + (cursor - range.start) / range.speed, end: at + (piece.start - range.start) / range.speed)) }
                (piece.speed, piece.ownSpeed) = (range.speed, range.ownSpeed)
                piece.blurAreas = range.blurAreas
                (piece.sources, piece.volumes, piece.still) = (range.sources, range.volumes, range.still)
                if p == 0, !gone { (piece.transition, piece.transitionDuration) = (range.transition, range.transitionDuration) }
                result.append(piece)
                cursor = piece.end
            }
            gone = pieces.isEmpty
            if range.end > cursor { removed.append(TimeRange(start: at + (cursor - range.start) / range.speed, end: at + range.editedDuration)) }
            at += range.editedDuration
        }
        guard !result.isEmpty else { return false }
        keep = result
        // Do fim para o começo: tirar um pedaço não muda onde ficam os de antes dele.
        for gap in removed.reversed() { rippleMedia(at: gap.start, by: -gap.duration) }
        settleMedia()
        return true
    }

    /// O vídeo editado ganhou (`delta` > 0) ou perdeu (`delta` < 0, o pedaço `t ..< t - delta`) tempo em `t`: os
    /// áudios trazidos que começam dali em diante andam junto; o que começava no pedaço tirado vai para `t`.
    mutating func rippleMedia(at t: Double, by delta: Double) {
        for i in sounds.indices where sounds[i].start >= t - 1e-9 { sounds[i].start = max(t, sounds[i].start + delta) }
    }

    /// Apara o trecho `i` pelo começo e/ou pelo fim (tempo da gravação). Pode crescer de volta sobre o que foi cortado,
    /// até as pontas da gravação (`duration`), e fica com no mínimo `minClip`. O que vem depois no vídeo anda junto,
    /// inclusive os áudios trazidos.
    mutating func trimClip(_ i: Int, start: Double? = nil, end: Double? = nil, duration: Double) {
        guard keep.indices.contains(i) else { return }
        if let start, let end {  // as duas pontas (pelo comando): primeiro a que cresce, para uma não travar na outra
            for edge in end > keep[i].end ? [false, true] : [true, false] {
                trimClip(i, start: edge ? start : nil, end: edge ? nil : end, duration: duration)
            }
            return
        }
        let old = keep[i], at = clipEditedStarts[i]
        if let start { keep[i].start = min(max(0, start), old.end - Self.minClip) }
        if let end { keep[i].end = max(min(duration, end), keep[i].start + Self.minClip) }
        let speed = keep[i].speed
        rippleMedia(at: at, by: (old.start - keep[i].start) / speed)
        rippleMedia(at: at + (min(old.end, keep[i].end) - keep[i].start) / speed, by: (keep[i].end - old.end) / speed)
        settleMedia()
    }

    /// O pedaço da gravação que a emenda antes do trecho `i` esconde: do fim do trecho de antes ao começo dele. Nil sem
    /// nada a devolver ali: sem emenda, com o trecho voltando na gravação (fora de ordem) ou com o pedaço à mostra noutro trecho.
    func cutAtSeam(_ i: Int) -> TimeRange? {
        guard i > 0, keep.indices.contains(i), keep[i].start > keep[i - 1].end else { return nil }
        let gap = TimeRange(start: keep[i - 1].end, end: keep[i].start)
        return keep.contains { $0.start < gap.end && gap.start < $0.end } ? nil : gap
    }

    /// Devolve ao vídeo o pedaço que a emenda antes do trecho `i` esconde (`cutAtSeam`): o trecho de antes cresce até o
    /// começo deste, com os áudios trazidos andando junto, e os dois viram um só quando têm as mesmas escolhas.
    @discardableResult
    mutating func restoreCut(atSeam i: Int) -> Bool {
        guard let gap = cutAtSeam(i) else { return false }
        trimClip(i - 1, end: gap.end, duration: gap.end)
        let a = keep[i - 1], b = keep[i]
        if a.blurAreas == b.blurAreas, (a.speed, a.ownSpeed, a.sources, a.volumes, a.still) == (b.speed, b.ownSpeed, b.sources, b.volumes, b.still) {
            keep[i - 1].end = b.end
            keep.remove(at: i)
        }
        return true
    }

    /// Muda a velocidade do trecho `i`. O que vem depois no vídeo anda junto, inclusive os áudios trazidos.
    mutating func setSpeed(_ i: Int, _ speed: Double) {
        guard keep.indices.contains(i), TimeRange.speeds.contains(speed) else { return }
        retime(i, speed)
        keep[i].ownSpeed = true
    }

    /// A velocidade da faixa: muda todo trecho que não teve a dele mudada à mão.
    mutating func setSpeed(_ speed: Double) {
        guard TimeRange.speeds.contains(speed) else { return }
        self.speed = speed
        for i in keep.indices where !keep[i].ownSpeed { retime(i, speed) }
    }

    /// Todos os trechos voltam à velocidade da faixa, inclusive os mudados à mão.
    mutating func applySpeed() {
        for i in keep.indices {
            retime(i, speed)
            keep[i].ownSpeed = false
        }
    }

    /// Os trechos com velocidade própria diferente da faixa.
    var speedExceptionClips: [Int] { keep.indices.filter { keep[$0].ownSpeed && keep[$0].speed != speed } }
    var speedExceptions: Int { speedExceptionClips.count }

    fileprivate mutating func retime(_ i: Int, _ speed: Double) {
        let at = clipEditedStarts[i], old = keep[i].editedDuration
        keep[i].speed = speed
        let new = keep[i].editedDuration
        // Quem começa dentro do trecho fica sobre o mesmo ponto do conteúdo; quem começa depois anda o quanto o trecho mudou.
        for j in sounds.indices where sounds[j].start >= at - 1e-9 {
            let start = sounds[j].start
            sounds[j].start = start < at + old ? at + (start - at) * new / old : start + (new - old)
        }
        settleMedia()
    }

    // MARK: Transição nas emendas

    /// Muda a transição da emenda onde o trecho `i` começa (o primeiro trecho e os que encostam no de antes não têm emenda).
    /// A duração fica entre 0,2 s e `longestTransition`.
    mutating func setTransition(_ i: Int, _ transition: TimeRange.Transition? = nil, duration: Double? = nil) {
        guard startsAtSeam(i) else { return }
        if let transition { keep[i].transition = transition }
        if let duration { keep[i].transitionDuration = min(max(duration, 0.2), TimeRange.longestTransition) }
    }

    /// Copia o tipo e a duração da emenda do trecho `i` para todas as emendas do vídeo.
    mutating func useTransitionEverywhere(from i: Int) {
        guard startsAtSeam(i) else { return }
        for j in keep.indices where startsAtSeam(j) { (keep[j].transition, keep[j].transitionDuration) = (keep[i].transition, keep[i].transitionDuration) }
    }

    // MARK: Zoom

    /// Partes visíveis do zoom `i` no vídeo editado: o que caiu em cortes some.
    func zoomEditedPieces(_ i: Int) -> [TimeRange] {
        guard let z = zoom[safe: i] else { return [] }  // apagado no meio do arrasto
        return editedPieces(of: TimeRange(start: z.start, end: z.end))
    }

    /// Espaço livre em volta do zoom `i`, entre os vizinhos.
    private func zoomBounds(_ i: Int, duration: Double) -> (lo: Double, hi: Double) {
        (i > 0 ? zoom[i - 1].end : 0, i + 1 < zoom.count ? zoom[i + 1].start : duration)
    }

    /// Muda um zoom; qualquer mudança da pessoa o protege do zoom automático.
    mutating func updateZoom(_ i: Int, _ change: (inout ZoomSegment) -> Void) {
        guard zoom.indices.contains(i) else { return }
        change(&zoom[i])
        zoom[i].manual = true
    }

    /// Arrasta o zoom inteiro para começar em `start`, sem invadir os vizinhos.
    mutating func moveZoom(_ i: Int, toStart start: Double, duration: Double) {
        guard zoom.indices.contains(i) else { return }
        let bounds = zoomBounds(i, duration: duration)
        let length = zoom[i].end - zoom[i].start
        let delta = max(bounds.lo, min(start, bounds.hi - length)) - zoom[i].start
        updateZoom(i) { segment in
            segment.start += delta
            segment.end += delta
            for p in segment.pans.indices { segment.pans[p].t += delta }
        }
    }

    /// O começo (tempo da gravação) de `range` para o pedaço visível dele começar em `edited` (tempo editado).
    func sourceStart(of range: TimeRange, movedTo edited: Double) -> Double {
        let timeline = Timeline(keep: keep)
        let trimmed = editedPieces(of: range).first.map { timeline.sourceTime($0.start) - range.start } ?? 0
        // Sem o limite, passar do fim aparado cairia dentro de um corte e o item sumiria.
        // shortcut: item que atravessa trechos de velocidades diferentes usa a do trecho de destino; somar trecho a trecho se um zoom ou frase longa parar antes do fim.
        let speed = clipIndex(atEdited: edited).map { keep[$0].speed } ?? 1
        let edited = min(edited, max(0, timeline.duration - (range.end - range.start - trimmed) / speed))
        return timeline.sourceTime(edited) - trimmed
    }

    /// Muda o início e/ou o fim do zoom `i`, com no mínimo `minZoom` e sem invadir os vizinhos.
    mutating func resizeZoom(_ i: Int, start: Double? = nil, end: Double? = nil, duration: Double) {
        guard zoom.indices.contains(i) else { return }
        if let start, let end {  // as duas pontas: primeiro a que cresce, para uma não travar na outra
            for edge in end > zoom[i].end ? [false, true] : [true, false] {
                resizeZoom(i, start: edge ? start : nil, end: edge ? nil : end, duration: duration)
            }
            return
        }
        let bounds = zoomBounds(i, duration: duration)
        updateZoom(i) { segment in
            if let start { segment.start = max(bounds.lo, min(start, segment.end - Self.minZoom)) }
            if let end { segment.end = min(bounds.hi, max(end, segment.start + Self.minZoom)) }
        }
    }

    mutating func deleteZoom(_ i: Int) {
        guard zoom.indices.contains(i) else { return }
        zoom.remove(at: i)
    }

    /// Onde entra um bloco novo (zoom, frase) clicado em `t`: do clique até `length`, ou até o próximo bloco (ou `limit`)
    /// quando o espaço é menor. Com menos de `minimum` até o próximo, recua só o que falta para caber o mínimo. Nil se `t`
    /// cai num bloco ou se o vão inteiro é menor que `minimum`. Tudo na mesma escala de tempo.
    static func newBlock(at t: Double, occupied: [TimeRange], length: Double, minimum: Double, limit: Double) -> TimeRange? {
        guard !occupied.contains(where: { $0.start <= t && t < $0.end }) else { return nil }
        let lo = occupied.filter { $0.end <= t }.map(\.end).max() ?? 0
        let hi = min(occupied.filter { $0.start > t }.map(\.start).min() ?? limit, limit)
        guard hi - lo >= minimum - 1e-9 else { return nil }
        let start = max(lo, min(t, hi - minimum))
        return TimeRange(start: start, end: min(start + length, hi))
    }

    /// Cria um zoom em `t` focado onde o mouse estava naquele instante (ou no centro), de `length` segundos (ou até o
    /// próximo zoom). Devolve o índice novo, ou nil se `t` já está num zoom ou não há espaço livre de `minZoom`.
    mutating func addZoom(at t: Double, length: Double = newZoomLength, events: [InputEvent], duration: Double) -> Int? {
        guard let block = Self.newBlock(at: t, occupied: zoom.map { TimeRange(start: $0.start, end: $0.end) },
                                        length: length, minimum: Self.minZoom, limit: duration) else { return nil }
        let i = zoom.firstIndex { $0.start > block.start } ?? zoom.count
        let focus = events.last { $0.t <= t && [.move, .down, .up].contains($0.kind)
            && (0...1).contains($0.x) && (0...1).contains($0.y) }
        zoom.insert(ZoomSegment(start: block.start, end: block.end,
                                x: focus?.x ?? 0.5, y: focus?.y ?? 0.5, manual: true), at: i)
        return i
    }

    /// Gera de novo os zooms automáticos (na ampliação da faixa) e mantém os da pessoa, descartando os automáticos que
    /// os sobrepõem: para quando os zooms se perderam.
    mutating func regenerateZoom(events: [InputEvent]) {
        let manual = zoom.filter(\.manual)
        let auto = planZoom(events, scale: zoomScale).filter { a in !manual.contains { $0.start < a.end && a.start < $0.end } }
        zoom = (manual + auto).sorted { $0.start < $1.start }
    }

    /// A ampliação da faixa: muda todo zoom que não teve a dele mudada à mão.
    mutating func setZoomScale(_ scale: Double) {
        zoomScale = min(max(scale, Self.zoomScales.lowerBound), Self.zoomScales.upperBound)
        for i in zoom.indices where !zoom[i].ownScale { zoom[i].scale = zoom[i].scale(onTrack: zoomScale) }
    }

    /// Todos os zooms voltam à ampliação da faixa, inclusive os ajustados à mão.
    mutating func applyZoomScale() {
        for i in zoom.indices { (zoom[i].scale, zoom[i].ownScale) = (zoom[i].scale(onTrack: zoomScale), false) }
    }

    /// O zoom `i` volta a seguir a ampliação de todos (a da aba Zoom).
    mutating func followZoomScale(zoom i: Int) {
        let track = zoomScale
        updateZoom(i) { ($0.scale, $0.ownScale) = ($0.scale(onTrack: track), false) }
    }

    /// O foco do zoom `i` volta a seguir o mouse.
    // shortcut: as panorâmicas do texto que o foco fixo apagou não voltam; refazer só as deste zoom com `planZoom` se fizer falta.
    mutating func followMouse(zoom i: Int) {
        updateZoom(i) { $0.pinned = false }
    }

    /// A ampliação só do zoom `i`: a da faixa deixa de mudá-lo.
    mutating func setZoomScale(_ scale: Double, zoom i: Int) {
        updateZoom(i) {
            $0.scale = min(max(scale, Self.zoomScales.lowerBound), Self.zoomScales.upperBound)
            $0.ownScale = true
        }
    }
}

extension Edits {
    /// Vincular o espaçamento põe nos quatro lados a média dos quatro, arredondada a 1% (e no máximo 100%, o que um slider só
    /// alcança); desvincular mantém os quatro valores.
    mutating func linkSpacing(_ on: Bool) {
        frame.spacingLinked = on
        if on { frame.spacing = Sides(all: min((frame.spacing.average * 100).rounded() / 100, 1)) }
    }

    /// O "Fundo" da Cena: desligado, o espaçamento vai a 0 e a proporção volta ao Original (menos num 9:16 que preenche, que
    /// já pode ficar sem fundo), guardando os de antes; ligado, eles voltam (sem o que guardar, o espaçamento padrão).
    /// Já ligado ou já desligado, não faz nada.
    mutating func showBackground(_ shown: Bool) {
        guard shown != frame.hasBackground else { return }
        if !shown {
            frame.backgroundLayout = .init(aspect: frame.aspect, spacing: frame.spacing, linked: frame.spacingLinked)
            if frame.aspect != .vertical || !frame.fillsScreen { setAspect(.auto) }
            frame.spacing = Sides()
        } else {
            let before = frame.backgroundLayout
            frame.backgroundLayout = nil
            setAspect(before?.aspect ?? frame.aspect)
            frame.spacing = before?.spacing ?? FrameStyle().spacing
            frame.spacingLinked = before?.linked ?? true
        }
    }

    /// A proporção do vídeo, a única escolha de formato. 9:16 é o vertical: no Dividido, você num bloco e a tela no resto;
    /// no Flutuante e nas outras proporções, você numa bolha. O que aparece em cada trecho (só a tela, só você)
    /// vem dos botões do trecho. Cortes, legendas e zooms ajustados à mão ficam.
    mutating func setAspect(_ aspect: FrameStyle.Aspect) {
        frame.aspect = aspect
        if aspect == .vertical { captions?.karaoke = true }  // no celular se acompanha a palavra falada
        // Os que seguem a faixa voltam à ampliação dela (versões de antes ampliavam mais no vertical); os ajustados ficam.
        for i in zoom.indices where !zoom[i].ownScale { zoom[i].scale = zoom[i].scale(onTrack: zoomScale) }
    }
}

// MARK: Fontes da gravação

/// A faixa da gravação junta tela, câmera, som da tela e microfone. As abas Apresentador e Som ligam ou desligam cada fonte no vídeo
/// todo (`shown`); o trecho escolhe por cima (`TimeRange.sources`) e ganha da faixa e da câmera automática.
extension Edits {
    /// Liga ou desliga a fonte na faixa inteira, sem mexer no que cada trecho escolheu. Tela e câmera nunca ficam as duas
    /// desligadas: desligar uma liga a outra. Sem câmera gravada, tela e câmera não mudam.
    mutating func setSource(_ source: Source, _ on: Bool, hasCamera: Bool) {
        let visual = source == .screen || source == .camera
        if visual, !hasCamera { return }
        if on { shown.insert(source) } else { shown.remove(source) }
        if visual, !on { shown.insert(source == .screen ? .camera : .screen) }
    }

    /// Liga ou desliga a fonte só no trecho `i`. Desligar a tela ou a câmera liga a outra no trecho.
    mutating func setSource(_ source: Source, _ on: Bool, clip i: Int, hasCamera: Bool) {
        let visual = source == .screen || source == .camera
        guard keep.indices.contains(i), !visual || hasCamera else { return }
        keep[i].sources[source] = on
        if visual, !on { keep[i].sources[source == .screen ? .camera : .screen] = true }
    }

    /// Liga ou desliga a fonte em `range` (tempos da gravação), dividindo os trechos nas bordas: é o trecho que guarda.
    /// Uma ponta a até 1 centésimo da borda de um trecho vale a borda: o comando `foca` informa os tempos com 2 casas.
    mutating func setSource(_ source: Source, _ on: Bool, in range: TimeRange, hasCamera: Bool) {
        let edges = keep.flatMap { [$0.start, $0.end] }
        let range = TimeRange(start: Self.snap(range.start, to: edges, within: 0.01 + 1e-9), end: Self.snap(range.end, to: edges, within: 0.01 + 1e-9))
        keep = keep.splitting(at: [range.start, range.end])
        for i in keep.indices where range.start <= keep[i].start + 1e-9 && keep[i].end <= range.end + 1e-9 {
            setSource(source, on, clip: i, hasCamera: hasCamera)
        }
    }

    /// O trecho `i` volta a seguir a faixa em tudo: as fontes (e a câmera automática, se a tela ficou parada nele), o volume e a velocidade.
    mutating func followTrack(clip i: Int) {
        guard keep.indices.contains(i) else { return }
        keep[i].sources = [:]
        keep[i].volumes = [:]
        if keep[i].ownSpeed {
            retime(i, speed)
            keep[i].ownSpeed = false
        }
    }

    /// A exceção à regra: todos os trechos voltam a seguir a faixa nesta fonte, sem procurar um por um qual ficou diferente.
    mutating func applyTrack(_ source: Source) {
        for i in keep.indices { keep[i].sources[source] = nil }
    }

    /// O volume do som da tela ou da voz só no trecho `i`; igual ao da faixa, o trecho volta a segui-la.
    mutating func setVolume(_ source: Source, _ volume: Double, clip i: Int) {
        guard keep.indices.contains(i) else { return }
        let v = min(max(volume, 0), 1)
        keep[i].volumes[source] = abs(v - trackVolume(source)) < 1e-6 ? nil : v
    }

    /// Os trechos com o volume da fonte diferente do da faixa.
    func volumeExceptionClips(_ source: Source) -> [Int] { keep.indices.filter { keep[$0].volumes[source] != nil } }
    func volumeExceptions(_ source: Source) -> Int { volumeExceptionClips(source).count }

    /// Todos os trechos voltam ao volume da faixa nesta fonte.
    mutating func applyTrackVolume(_ source: Source) {
        for i in keep.indices { keep[i].volumes[source] = nil }
    }

    /// Os trechos que escolheram a fonte diferente da faixa (a chave da fonte mostra quantos).
    func exceptionClips(_ source: Source, hasCamera: Bool) -> [Int] {
        let track = onInTrack(source, hasCamera: hasCamera)
        return keep.indices.filter { keep[$0].sources[source].map { $0 != track } ?? false }
    }

    func exceptions(_ source: Source, hasCamera: Bool) -> Int { exceptionClips(source, hasCamera: hasCamera).count }
}

// MARK: Pontos de edição

extension Edits {
    /// Onde algo começa ou termina no vídeo editado (tempo editado): trechos, zooms, frases da legenda, áudios,
    /// mais o começo e o fim. É para onde ↑/↓ pulam e onde o ímã gruda. `excluding`: o que está sendo arrastado,
    /// para ele não grudar na própria posição.
    func editPoints(excluding item: EditorSelection? = nil) -> [Double] {
        var points = clipEditedStarts + [Timeline(keep: keep).duration]
        for i in zoom.indices where item != .zoom(i) {
            for piece in zoomEditedPieces(i) { points += [piece.start, piece.end] }
        }
        if let lines = captions.flatMap({ $0.tracks[$0.language] }) {
            for i in lines.indices where item != .caption(i) {
                for piece in editedPieces(of: TimeRange(start: lines[i].start, end: lines[i].end)) { points += [piece.start, piece.end] }
            }
        }
        for i in sounds.indices where item != .media(.audio, i) { points += [sounds[i].start, sounds[i].start + sounds[i].length] }
        return Set(points).sorted()
    }

    /// `t` grudado no ponto mais perto, se ele estiver a até `tolerance`; senão o próprio `t`.
    /// A legenda arrastada gruda, em cada eixo, no meio do vídeo ou encostada na margem (`margin`) de um lado ou do
    /// outro. `center` e `size` em frações do vídeo; devolve o centro grudado e onde desenhar a guia (o meio ou a linha
    /// da margem), ou nil se não grudou.
    static func captionSnap(_ center: Double, size: Double, within tolerance: Double,
                            margin: Double = 0.05) -> (center: Double, guide: Double?) {
        let guides = [(at: 0.5, line: 0.5), (at: margin + size / 2, line: margin), (at: 1 - margin - size / 2, line: 1 - margin)]
        guard let hit = guides.min(by: { abs($0.at - center) < abs($1.at - center) }), abs(hit.at - center) <= tolerance
        else { return (center, nil) }
        return (hit.at, hit.line)
    }

    static func snap(_ t: Double, to points: [Double], within tolerance: Double) -> Double {
        guard let nearest = points.min(by: { abs($0 - t) < abs($1 - t) }), abs(nearest - t) <= tolerance else { return t }
        return nearest
    }

    /// Para um bloco que vai de `start` a `end`: o quanto movê-lo a mais para o começo ou o fim encostar num ponto,
    /// o que estiver mais perto. Zero se nenhum estiver a até `tolerance`.
    static func snapShift(start: Double, end: Double, to points: [Double], within tolerance: Double) -> Double {
        let head = snap(start, to: points, within: tolerance) - start
        let tail = snap(end, to: points, within: tolerance) - end
        if head == 0 { return tail }
        if tail == 0 { return head }
        return abs(head) <= abs(tail) ? head : tail
    }
}

// MARK: Tempos no vídeo editado

/// Fala, cliques e zooms no tempo do vídeo exportado (o `foca timeline`), para quem continua a edição em outra
/// ferramenta. O que caiu num corte some.
extension Edits {
    /// As palavras da legenda mostrada; a frase inteira quando ela não tem palavras (tradução, frase escrita à mão), pela
    /// parte dela que aparece. Uma palavra num trecho duplicado sai uma vez por cópia; em ordem de tempo, mesmo com
    /// trechos reordenados.
    func editedWords() -> [Word] {
        let lines = captions.flatMap { $0.tracks[$0.language] } ?? []
        let timeline = Timeline(keep: keep)
        let edited: [Word] = lines.flatMap { line -> [Word] in
            guard let words = line.words, words.map(\.text).joined(separator: " ") == line.text else {
                let times = timeline.editedTimes(line.start)
                if !times.isEmpty { return times.map { Word(text: line.text, start: $0, end: $0 + (line.end - line.start) / timeline.speed(atEdited: $0)) } }
                return editedPieces(of: TimeRange(start: line.start, end: line.end)).first
                    .map { [Word(text: line.text, start: $0.start, end: $0.end)] } ?? []
            }
            return words.flatMap { word in
                timeline.editedTimes(word.start).map { Word(text: word.text, start: $0, end: $0 + (word.end - word.start) / timeline.speed(atEdited: $0)) }
            }
        }
        return edited.sorted { $0.start < $1.start }
    }

    /// Os cliques (`.down`) dentro da área gravada, com `t` no vídeo editado (um por cópia de trecho duplicado); x e y continuam em fração
    /// da área gravada.
    func editedClicks(_ events: [InputEvent]) -> [InputEvent] {
        let timeline = Timeline(keep: keep)
        return events.filter { $0.kind == .down && $0.isInside }.flatMap { event in
            timeline.editedTimes(event.t).map { InputEvent(t: $0, x: event.x, y: event.y, kind: .down) }
        }.sorted { $0.t < $1.t }
    }

    /// A parte visível de cada zoom; o que caiu no corte some e as pontas da emenda se juntam.
    func editedZooms() -> [ZoomSegment] {
        zoom.indices.flatMap { i in
            zoomEditedPieces(i).map { piece in
                var segment = zoom[i]
                segment.start = piece.start
                segment.end = piece.end
                segment.pans = []  // os pans ficam em tempo da gravação; o timeline não os entrega
                return segment
            }
        }
    }
}

// MARK: Nome no Desfazer

extension Edits {
    /// O que mudou de `old` para estas edições, no nome do Desfazer: "Desfazer Zoom", "Desfazer Fundo e Cursor".
    func actionName(from old: Edits) -> String {
        let parts: [(changed: Bool, name: LocalizedStringResource)] = [
            (keepWithoutTransitions != old.keepWithoutTransitions, "Trechos"),
            (keep.map(\.transition) != old.keep.map(\.transition)
                || keep.map(\.transitionDuration) != old.keep.map(\.transitionDuration), "Transição"),
            (zoom != old.zoom && zoomScale == old.zoomScale, "Zoom"),
            (frame.background != old.frame.background, "Fundo"),
            (frameWithout(background: old.frame.background) != old.frame, "Cena"),
            (cursor != old.cursor, "Cursor"),
            (keystrokes != old.keystrokes, "Teclas"),
            (camera != old.camera, "Câmera"),
            (audio != old.audio || sounds != old.sounds, "Áudio"),
            (captions != old.captions, "Legendas"),
            (shown != old.shown || keep.map(\.sources) != old.keep.map(\.sources), "Fontes"),
            (autoCamera != old.autoCamera, "Câmera automática"),
            (zoomScale != old.zoomScale, "Ampliação do zoom"),
            (speed != old.speed, "Velocidade"),
            (markers != old.markers || markerNames != old.markerNames, "Marcadores"),
            (export != old.export, "Exportação"),
        ]
        let names = parts.filter(\.changed).map { String(localized: $0.name) }
        return switch names.count {
        case 1: names[0]
        case 2: String(localized: "\(names[0]) e \(names[1])")
        default: String(localized: "Edições")
        }
    }

    private var keepWithoutTransitions: [TimeRange] {
        keep.map { range in
            var range = range
            (range.transition, range.transitionDuration) = (.none, TimeRange.defaultTransitionDuration)
            range.sources = [:]
            return range
        }
    }

    /// A moldura com o fundo de outra, para ver se mudou algo além do fundo.
    private func frameWithout(background: Background) -> FrameStyle {
        var frame = frame
        frame.background = background
        return frame
    }
}
