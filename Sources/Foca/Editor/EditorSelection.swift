import AppKit

enum EditorSelection: Hashable {
    case clip(Int)
    case zoom(Int)
    case caption(Int)  // uma frase da legenda no idioma mostrado
    case media(MediaKind, Int)  // um áudio importado

    var index: Int? {
        switch self {
        case .clip(let i), .zoom(let i), .caption(let i), .media(_, let i): i
        }
    }

    /// Do mesmo tipo: trecho com trecho, áudio com áudio do mesmo tipo de mídia.
    func sameKind(_ other: EditorSelection) -> Bool {
        switch (self, other) {
        case (.clip, .clip), (.zoom, .zoom), (.caption, .caption): true
        case (.media(let a, _), .media(let b, _)): a == b
        default: false
        }
    }

    /// Os trechos de `selected` entre os `count` que existem, em ordem.
    static func clips(_ selected: Set<EditorSelection>, count: Int) -> [Int] {
        selected.compactMap { if case .clip(let j) = $0, (0..<count).contains(j) { j } else { nil } }.sorted()
    }

    /// O que fica escolhido depois de um clique em `item`. Sozinho: só ele. ⌘: junta ou tira ele. ⇧: de `anchor` (o
    /// último escolhido, se ainda está na seleção e é do mesmo tipo) até ele, todos os de `same` no meio, como no Finder.
    /// `same`: os itens do tipo do clicado que aparecem na linha do tempo, na ordem do tempo.
    static func clicked(_ item: EditorSelection, shift: Bool, command: Bool, selected: Set<EditorSelection>,
                        anchor: EditorSelection?, same: [EditorSelection]) -> Set<EditorSelection> {
        if shift, let anchor, selected.contains(anchor), anchor.sameKind(item),
           let a = same.firstIndex(of: anchor), let b = same.firstIndex(of: item) {
            return Set(same[min(a, b)...max(a, b)])
        }
        if command, !shift {
            var result = selected
            if result.remove(item) == nil { result.insert(item) }
            return result
        }
        return [item]
    }

    /// Clique simples, sem ⌘ nem ⇧, dentro do intervalo marcado: só leva a agulha, e o intervalo fica para conferir antes
    /// de apagar. Fora dele, ou com uma tecla, o clique escolhe o item (e o intervalo sai).
    static func clickKeepsRange(_ range: TimeRange?, at t: Double, shift: Bool, command: Bool) -> Bool {
        !shift && !command && range?.contains(t) == true
    }
}

/// O que a tesoura (⌘B) divide: o intervalo marcado, nas duas pontas; a frase escolhida, com a agulha dentro dela; o
/// áudio escolhido; senão, o vídeo na agulha.
enum SplitTarget: Equatable {
    case range(TimeRange)
    case caption(Int)
    case media(MediaKind, Int)
    case video

    var title: LocalizedStringResource {
        switch self {
        case .video: "Dividir vídeo na agulha"
        case .range: "Dividir nas pontas do intervalo"
        case .caption: "Dividir frase"
        case .media: "Dividir áudio na agulha"
        }
    }

    static func of(selection: EditorSelection?, range: TimeRange?, edits: Edits, at t: @autoclosure () -> Double) -> SplitTarget {
        if let range { return .range(range) }
        switch selection {
        case .caption(let i) where edits.captionSplittable(i, at: Timeline(keep: edits.keep).sourceTime(t())): return .caption(i)
        case .media(let kind, let i): return .media(kind, i)
        default: return .video
        }
    }
}

extension Array {
    /// O item `index`, ou nil fora da lista: um arrasto ou um painel pode sobreviver ao item (⌘Z, apagar, o agente).
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

extension EditorModel {
    var splitTarget: SplitTarget { SplitTarget.of(selection: selection, range: range, edits: edits, at: clock.time) }

    /// A tesoura e o ⌘B: divide o que `SplitTarget` diz.
    func splitAtPlayhead() {
        let t = clock.time
        switch splitTarget {
        case .range:
            let before = edits.keep.count
            change { _ = $0.splitSelection(ranges) }
            if edits.keep.count == before { report(String(localized: "Não dá para dividir tão perto de uma ponta do trecho.")) }
        case .caption(let i):
            splitCaption(i)
        case .media(let kind, let i):
            if let second = change({ $0.splitMedia(kind, i, at: t) }) { selection = .media(kind, second) }
            else { report(String(localized: "Não dá para dividir: leve a agulha para dentro do áudio, longe das pontas.")) }
        case .video:
            if !change({ $0.split(atEdited: t) }) { report(String(localized: "Não dá para dividir tão perto de uma ponta do trecho.")) }
        }
    }

    /// Apaga o trecho sob a agulha antes (`keepAfter`) ou depois dela. Não mexe na mídia selecionada.
    func trimAtPlayhead(keepAfter: Bool) {
        let at = edits.clipIndex(atEdited: clock.time).map { edits.clipEditedStarts[$0] }
        let trimmed = change(named: keepAfter ? EditorShortcut.trimStart.title : EditorShortcut.trimEnd.title) {
            $0.trimToPlayhead(atEdited: clock.time, keepAfter: keepAfter)
        }
        // Apagar o começo puxa o trecho para trás: a agulha fica no quadro que estava sob ela.
        if trimmed, keepAfter, let at { seek(to: at) }
        if !trimmed { report(String(localized: "Não dá para apagar: a agulha está numa ponta do trecho.")) }
    }

    /// Duplica o trecho selecionado (sem seleção, o que está na agulha) logo depois dele e seleciona a cópia.
    func duplicateClip() {
        let i: Int? = switch selection {
        case .clip(let i): i
        default: selected.isEmpty ? edits.clipIndex(atEdited: clock.time) : nil
        }
        guard let i, let copy = change({ $0.duplicateClip(i) }) else {
            report(String(localized: "Escolha um trecho só para duplicar."))
            return
        }
        selection = .clip(copy)
    }

    /// Solta o trecho `i` arrastado na junção mais perto de `t` (tempo editado) e o deixa selecionado.
    func moveClip(_ i: Int, toward t: Double) {
        let j = edits.clipJunction(nearest: t)
        guard j != i, j != i + 1 else { return }
        selection = .clip(change { $0.moveClip(i, to: j) })
    }

    /// V: liga ou desliga a tela em cada trecho selecionado (a escolha fica no trecho).
    func toggleSelectedSources() {
        guard let info else { return }
        // Sem câmera a tela é o vídeo; só a câmera, a tela é a mesma câmera: nos dois casos ela não se desliga.
        guard availableSources.contains(.screen) else {
            report(String(localized: "A tela só se desliga numa gravação com a tela e a câmera."))
            return
        }
        guard !selectedClips.isEmpty else {
            report(String(localized: "Escolha um trecho para ligar ou desligar a tela nele."))
            return
        }
        let clips = selectedClips
        change { edits in
            for i in clips {
                edits.setSource(.screen, !edits.sourceOn(.screen, clip: i, hasCamera: info.hasCamera), clip: i, hasCamera: info.hasCamera)
            }
        }
    }

    /// As fontes que esta gravação tem: a tela sempre; câmera, som da tela e microfone se foram gravados.
    var availableSources: [Edits.Source] {
        guard info != nil else { return [] }
        return Edits.Source.allCases.filter { source in
            switch source {
            case .screen, .camera: info?.hasCamera == true && info?.kind != .camera  // sem câmera a tela é o vídeo e não se desliga; só a câmera, ela é o vídeo
            case .system: info?.hasSystemAudio == true
            case .microphone: info?.hasMicrophone == true || !project.dubs().isEmpty
            }
        }
    }

    /// Os trechos selecionados que ainda existem, em ordem.
    var selectedClips: [Int] { EditorSelection.clips(selected, count: edits.keep.count) }

    /// Os trechos que o painel ou o botão direito do trecho `i` muda: todos os selecionados quando ele está na
    /// seleção, senão só ele.
    func clipTargets(_ i: Int) -> [Int] {
        selected.contains(.clip(i)) ? selectedClips : [i]
    }

    /// Liga ou desliga a fonte só nesses trechos (o painel do trecho, com um ou vários selecionados).
    func setSource(_ source: Edits.Source, clips: [Int], on: Bool) {
        guard let info else { return }
        change { edits in for i in clips { edits.setSource(source, on, clip: i, hasCamera: info.hasCamera) } }
    }

    func setSpeed(_ speed: Double, clips: [Int]) {
        change(named: "Velocidade") { edits in for i in clips { edits.setSpeed(i, speed) } }
    }

    /// Os trechos voltam a seguir o vídeo todo: fontes, volume, câmera automática e velocidade.
    func followTrack(clips: [Int]) {
        change(named: "Seguir o vídeo") { edits in for i in clips { edits.followTrack(clip: i) } }
    }

    /// A transição da emenda onde o trecho `clip` começa.
    func setTransition(_ transition: TimeRange.Transition, clip: Int) {
        change(named: "Transição") { $0.setTransition(clip, transition) }
    }

    /// Cria de novo os zooms onde a pessoa clicou e digitou; os que ela ajustou ficam.
    func regenerateZooms() {
        change(named: "Gerar zooms") { $0.regenerateZoom(events: events) }
    }

    func clearZooms() {
        change(named: "Limpar zooms") { $0.zoom = [] }
    }

    /// A folha de corrigir todas as frases.
    func editAllCaptions() {
        selection = nil  // o Delete do menu não apaga um trecho ou zoom enquanto se digita
        range = nil  // nem o intervalo
        cuttingByText = false
        editingCaptions = true
    }

    /// Liga ou desliga a fonte no vídeo todo (a aba Apresentador ou Som).
    func setSource(_ source: Edits.Source, on: Bool) {
        guard let info else { return }
        change { $0.setSource(source, on, hasCamera: info.hasCamera) }
    }

    /// Clique num item da linha do tempo, lido do evento que o trouxe: quantos cliques e as teclas apertadas.
    func click(_ item: EditorSelection, at t: Double) {
        let flags = NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
        click(item, at: t, count: NSApp.currentEvent?.clickCount ?? 1, shift: flags.contains(.shift), command: flags.contains(.command))
    }

    /// Clique num item: escolhe ele e leva a agulha a `t` (tempo editado). Com ⌘ ou ⇧ só muda a seleção
    /// (`EditorSelection.clicked`). O segundo clique de um clique duplo mostra as opções no inspetor; a frase já com o
    /// cursor no texto.
    func click(_ item: EditorSelection, at t: Double, count: Int, shift: Bool, command: Bool) {
        if ranges.contains(where: { EditorSelection.clickKeepsRange($0, at: t, shift: shift, command: command) }) { return seek(to: t) }
        if count >= 2 { return openOptions(item, editing: true) }
        // Sem âncora que valha (o item veio de um arrasto, do ⌘D, de um zoom novo), estende a partir do escolhido.
        let anchor = selectionAnchor.flatMap { selected.contains($0) ? $0 : nil } ?? selection
        selected = EditorSelection.clicked(item, shift: shift, command: command, selected: selected, anchor: anchor, same: items(like: item))
        if !shift || selected == [item] { selectionAnchor = item }
        if !shift, !command {
            seek(to: t)
            tabChosen = false  // clicar de novo no zoom que já estava escolhido traz o painel dele
        }
    }

    /// Botão direito num item: fora da seleção, ele vira a seleção; numa seleção, ela fica (o menu age em todos).
    func contextClick(_ item: EditorSelection) {
        guard !selected.contains(item) else { return }
        selection = item
        selectionAnchor = item
    }

    /// Return: as opções do que está escolhido, no inspetor (com vários, de todos).
    func openSelectedOptions() {
        if let first = EditorSelection.representative(selected) { openOptions(first) }
    }

    /// Os itens do tipo de `item` que aparecem na linha do tempo, na ordem do tempo.
    func items(like item: EditorSelection) -> [EditorSelection] {
        switch item {
        case .clip: edits.keep.indices.map(EditorSelection.clip)
        case .zoom: edits.zoom.indices.map(EditorSelection.zoom)
        case .caption: (edits.captions.flatMap { $0.tracks[$0.language] } ?? []).indices.map(EditorSelection.caption)
        // Só os que aparecem: a voz dublada (de um projeto de outra versão) está escondida, e um Delete em seguida a apagaria.
        // Os áudios ficam na lista na ordem em que entraram: o tempo vem do começo de cada um.
        case .media(let kind, _):
            edits[keyPath: kind.clips].indices.filter { edits[keyPath: kind.clips][$0].language == nil }
                .sorted { edits[keyPath: kind.clips][$0].start < edits[keyPath: kind.clips][$1].start }
                .map { EditorSelection.media(kind, $0) }
        }
    }

    /// ⌘A: todos os itens do tipo da seleção; sem seleção ou com tipos misturados, todos os trechos.
    func selectAll() {
        let groups = Set(selected.map { Set(items(like: $0)) })
        selected = groups.count == 1 ? groups.first! : Set(items(like: .clip(0)))
    }

    func deleteSelection() {
        if hasRange {
            // Apagar o que não se vê é perder trabalho sem saber: o primeiro Delete só leva a linha do tempo até ele.
            guard ranges.allSatisfy({ Self.isShown($0, in: timelineVisible) }) else { timelineFocus = focusSpan; return }
            return deleteRange()
        }
        guard !selected.isEmpty else { return }
        endGesture()  // senão o próximo passo do arrasto refaz a partir de antes e o item apagado volta
        let items = selected
        change { $0.delete(items) }
        selected = []
    }

    func addZoom(atEdited t: Double) {
        addZoom(TimeRange(start: t, end: t + Edits.newZoomLength))
    }

    /// O zoom no bloco que a pílula da faixa mostrou (tempo editado).
    func addZoom(_ block: TimeRange) {
        guard let info else { return }
        let (source, length) = sourceBlock(block)
        if let i = change({ $0.addZoom(at: source, length: length, events: events, duration: info.duration) }) {
            selection = .zoom(i)
        } else {
            report(String(localized: "Já tem um zoom nesse ponto, ou não sobra espaço para outro."))
        }
    }

    /// Onde o bloco `block` (tempo editado) começa na gravação e quanto dura nela, sem passar do trecho onde começa (a
    /// velocidade do trecho muda a conta).
    func sourceBlock(_ block: TimeRange) -> (start: Double, length: Double) {
        let start = Timeline(keep: edits.keep).sourceTime(block.start)
        guard let i = edits.clipIndex(atEdited: block.start) else { return (start, block.duration) }
        let clip = edits.keep[i]
        return (start, max(0, min(block.duration * clip.speed, clip.end - start)))
    }

    /// Algum pedaço de `range` aparece em `visible`; sem a linha do tempo medida, conta como à vista.
    nonisolated static func isShown(_ range: TimeRange, in visible: TimeRange?) -> Bool {
        guard let visible else { return true }
        return range.start < visible.end && range.end > visible.start
    }

    /// Apaga um item só, sem depender do que está selecionado.
    func delete(_ item: EditorSelection) {
        selected = [item]
        deleteSelection()
    }

    /// O Apagar do botão direito: o item, ou a seleção inteira quando ele está numa seleção de vários.
    func deleteFromItem(_ item: EditorSelection) {
        selected.count > 1 && selected.contains(item) ? deleteSelection() : delete(item)
    }

    func addZoomAtPlayhead() {
        addZoom(atEdited: clock.time)
    }

    func setPinned(_ pinned: Bool, _ targets: [Int]) {
        // Só o clique na prévia confirma a mudança de um zoom. Esc preserva as panorâmicas.
        pickingFocus = pinned && targets.count == 1
        guard !pickingFocus else { return }
        change(named: "Foco do zoom") { edits in
            for j in targets where edits.zoom[safe: j]?.pinned != pinned {
                if pinned { edits.updateZoom(j) { $0.pin(x: $0.x, y: $0.y) } } else { edits.followMouse(zoom: j) }
            }
        }
    }

    /// Foco escolhido clicando no preview. Sem as panorâmicas do texto: a pessoa quer este ponto.
    func setFocus(x: Double, y: Double) {
        guard case .zoom(let i) = selection else { return }
        change(named: "Foco do zoom") { $0.updateZoom(i) { $0.pin(x: x, y: y) } }
        pickingFocus = false
    }
}

extension Edits {
    /// Onde o item aparece na linha do tempo (tempo editado): um pedaço, ou vários num zoom ou frase que um corte dividiu.
    func editedSpans(of item: EditorSelection) -> [TimeRange] {
        switch item {
        case .clip(let i):
            guard keep.indices.contains(i) else { return [] }
            let start = clipEditedStarts[i]
            return [TimeRange(start: start, end: start + keep[i].editedDuration)]
        case .zoom(let i): return zoom.indices.contains(i) ? zoomEditedPieces(i) : []
        case .caption(let i):
            guard let line = captions.flatMap({ $0.tracks[$0.language] })?[safe: i] else { return [] }
            return editedCaptions(line).map { TimeRange(start: $0.start, end: $0.end) }
        case .media(let kind, let i):
            guard let clip = self[keyPath: kind.clips][safe: i] else { return [] }
            return [TimeRange(start: clip.start, end: clip.start + clip.length)]
        }
    }

    /// Onde o trecho `i`, solto na junção `j` (`clipJunction`), passa a começar (tempo editado): o tempo que o arrasto mostra.
    func movedClipStart(_ i: Int, to j: Int) -> Double {
        let starts = clipEditedStarts + [Timeline(keep: keep).duration]
        guard keep.indices.contains(i), starts.indices.contains(j) else { return 0 }
        // Saindo de antes da junção, ele deixa de ocupar o lugar dele antes dela.
        return j > i ? starts[j] - keep[i].editedDuration : starts[j]
    }

    /// O que vale para a fonte no trecho `i`: a escolha dele, a câmera automática (tela parada: sem a tela) ou a faixa
    /// (a câmera pela regra do Apresentador, `cameraInTrack`).
    func sourceOn(_ source: Source, clip i: Int, hasCamera: Bool) -> Bool {
        guard keep.indices.contains(i) else { return false }
        if let chosen = keep[i].sources[source] { return chosen }
        if source == .screen, autoCameraActs(on: keep[i], hasCamera: hasCamera) { return false }
        return source == .camera ? cameraInTrack(hasCamera: hasCamera) : onInTrack(source, hasCamera: hasCamera)
    }
}
