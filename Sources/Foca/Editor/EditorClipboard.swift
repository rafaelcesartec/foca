import Foundation

/// O que ⌘C e ⌘X guardam: itens de um tipo só, na ordem do tempo. Fica na janela do editor, não na área de
/// transferência do sistema, e não some ao colar.
enum EditorClipboard: Equatable {
    case zooms([ZoomSegment])  // tempo da gravação
    case captions([Caption])  // tempo da gravação, no idioma mostrado
    case sounds([MediaClip])  // tempo editado
}

extension Edits {
    /// Os itens escolhidos, se são todos zooms, todos frases ou todos áudios (trecho da gravação não copia: ⌘D duplica).
    func copied(_ items: Set<EditorSelection>) -> EditorClipboard? {
        guard let first = items.first, items.allSatisfy({ $0.sameKind(first) }) else { return nil }
        let indices = items.compactMap(\.index).sorted()
        switch first {
        case .clip: return nil
        case .zoom:
            let list = indices.compactMap { zoom[safe: $0] }
            return list.isEmpty ? nil : .zooms(list)
        case .caption:
            let lines = captions.flatMap { $0.tracks[$0.language] } ?? []
            let list = indices.compactMap { lines[safe: $0] }
            return list.isEmpty ? nil : .captions(list)
        case .media(let kind, _):
            let list = indices.compactMap { self[keyPath: kind.clips][safe: $0] }.sorted { $0.start < $1.start }
            return list.isEmpty ? nil : .sounds(list)
        }
    }

    /// Cola `clipboard` com o primeiro item em `source` (zoom e frase, tempo da gravação) ou `edited` (áudio, tempo
    /// editado), mantendo a distância entre os itens. Zoom e frase não passam por cima de quem já está ali: encurtam até o
    /// vizinho, ou ficam de fora se não sobra o mínimo. Áudio vai na primeira faixa livre (com `lanes`, a partir da dele).
    /// Devolve os itens colados, para escolher.
    mutating func paste(_ clipboard: EditorClipboard, source: Double, edited: Double, recording: Double, video: Double,
                        lanes: Bool = false) -> [EditorSelection] {
        switch clipboard {
        case .zooms(let list):
            guard let first = list.first else { return [] }
            var pasted: [ZoomSegment] = []
            for z in list {
                guard let block = Self.newBlock(at: source + z.start - first.start, occupied: zoom.map { TimeRange(start: $0.start, end: $0.end) },
                                                length: z.end - z.start, minimum: Self.minZoom, limit: recording) else { continue }
                var copy = z
                let shift = block.start - z.start
                (copy.start, copy.end, copy.manual) = (block.start, block.end, true)
                copy.pans = z.pans.map { var p = $0; p.t += shift; return p }.filter { $0.t < block.end }
                zoom.insert(copy, at: zoom.firstIndex { $0.start > copy.start } ?? zoom.count)
                pasted.append(copy)
            }
            return pasted.compactMap { z in zoom.firstIndex(of: z).map(EditorSelection.zoom) }
        case .captions(let list):
            guard let first = list.first, let shown = captions?.language, captions?.tracks[shown] != nil else { return [] }
            var pasted: [Caption] = []
            for line in list {
                let lines = captions?.tracks[shown] ?? []
                // Frases de fontes diferentes podem se sobrepor, as da mesma não (`captionBounds`).
                let occupied = lines.filter { ($0.source == .system) == (line.source == .system) }.map { TimeRange(start: $0.start, end: $0.end) }
                guard let block = Self.newBlock(at: source + line.start - first.start, occupied: occupied, length: line.end - line.start,
                                                minimum: Self.minCaption, limit: recording) else { continue }
                var copy = line
                let stretch = (block.end - block.start) / max(line.end - line.start, 1e-9)
                (copy.start, copy.end) = (block.start, block.end)
                copy.words = line.words?.map {
                    Word(text: $0.text, start: block.start + ($0.start - line.start) * stretch, end: block.start + ($0.end - line.start) * stretch)
                }
                captions?.tracks[shown]?.insert(copy, at: lines.firstIndex { $0.start > copy.start } ?? lines.count)
                pasted.append(copy)
            }
            let lines = captions?.tracks[shown] ?? []
            return pasted.compactMap { c in lines.firstIndex(of: c).map(EditorSelection.caption) }
        case .sounds(let list):
            guard let first = list.first, video >= Self.minClip else { return [] }
            return list.compactMap { clip in
                var copy = clip
                copy.start = min(max(0, edited + clip.start - first.start), video - Self.minClip)
                copy.length = min(clip.length, video - copy.start)
                if copy.presenter != nil && overlapsPresenter(copy.span) { return nil }
                copy.lane = freeLane(.audio, copy.span, from: lanes ? clip.lane : 0, presenter: copy.presenter != nil)
                sounds.append(copy)
                return .media(.audio, sounds.count - 1)
            }
        }
    }

    /// Onde entra a cópia de `clipboard` com ⌘D: logo depois do último item, ou na primeira vaga depois dele (pula os
    /// blocos encostados). Zoom e frase em tempo da gravação; áudio, editado.
    func duplicateStart(_ clipboard: EditorClipboard) -> Double {
        switch clipboard {
        case .zooms(let list): Self.gap(after: list.map(\.end).max() ?? 0, occupied: zoom.map { TimeRange(start: $0.start, end: $0.end) })
        case .captions(let list):
            Self.gap(after: list.map(\.end).max() ?? 0, occupied: (captions.flatMap { $0.tracks[$0.language] } ?? [])
                .filter { ($0.source == .system) == (list.first?.source == .system) }.map { TimeRange(start: $0.start, end: $0.end) })
        case .sounds(let list): list.map { $0.start + $0.length }.max() ?? 0
        }
    }

    /// O primeiro instante a partir de `t` fora de todos os blocos.
    static func gap(after t: Double, occupied: [TimeRange]) -> Double {
        var t = t
        while let block = occupied.first(where: { $0.start <= t + 1e-9 && t < $0.end - 1e-9 }) { t = block.end }
        return t
    }

    /// Empurra os itens escolhidos `delta` segundos (zoom e frase na gravação, áudio no vídeo editado), cada um parando
    /// no vizinho. Anda primeiro o da frente, para um escolhido não travar no outro.
    mutating func nudge(_ items: Set<EditorSelection>, by delta: Double, recording: Double, video: Double) {
        // Zooms e frases ficam guardados em ordem de tempo; os áudios, na ordem em que entraram.
        func start(_ item: EditorSelection) -> Double {
            if case .media(let kind, let i) = item { self[keyPath: kind.clips][safe: i]?.start ?? 0 } else { 0 }
        }
        let ordered = items.sorted { (start($0), $0.index ?? 0) < (start($1), $1.index ?? 0) }
        for item in delta > 0 ? ordered.reversed() : ordered {
            switch item {
            case .clip: continue
            case .zoom(let i):
                if let z = zoom[safe: i] { moveZoom(i, toStart: z.start + delta, duration: recording) }
            case .caption(let i):
                if let line = (captions.flatMap { $0.tracks[$0.language] })?[safe: i] { moveCaption(i, toStart: line.start + delta, duration: recording) }
            case .media(let kind, let i):
                if let clip = self[keyPath: kind.clips][safe: i] { moveMedia(kind, i, toStart: clip.start + delta, videoDuration: video) }
            }
        }
    }
}

extension EditorModel {
    /// Copiar e recortar valem para zooms, frases e áudios de um tipo só.
    var canCopy: Bool { edits.copied(selected) != nil }

    /// A ação de Copiar, Recortar ou Colar do menu Editar; nil deixa o item indisponível (trecho da gravação escolhido).
    func pasteboardCommand(_ shortcut: EditorShortcut) -> (() -> Void)? {
        switch shortcut {
        case .copy: canCopy ? { self.copySelection() } : nil
        case .cut: canCopy ? { self.cutSelection() } : nil
        case .paste: clipboard != nil && selectedClips.isEmpty ? { self.paste() } : nil
        default: nil
        }
    }

    func copySelection() {
        guard let copied = edits.copied(selected) else { return }
        clipboard = copied
    }

    func cutSelection() {
        guard let copied = edits.copied(selected) else { return }
        clipboard = copied
        deleteSelection()
    }

    /// Cola na agulha e escolhe o que entrou.
    func paste() {
        guard let clipboard else { return }
        let t = clock.time
        let pasted = change(named: "Colar") {
            $0.paste(clipboard, source: Timeline(keep: $0.keep).sourceTime(t), edited: t, recording: info?.duration ?? duration, video: duration)
        }
        if pasted.isEmpty { report(String(localized: "Não cabe aqui: a agulha está sobre outro item do mesmo tipo, ou não sobra espaço.")) }
        else { selected = Set(pasted) }
    }

    /// ⌘D: com zooms, frases ou áudios escolhidos, a cópia entra logo depois deles; senão, duplica o trecho.
    func duplicateSelection() {
        guard let copied = edits.copied(selected) else { return duplicateClip() }
        let start = edits.duplicateStart(copied)
        let pasted = change(named: "Duplicar") {
            $0.paste(copied, source: start, edited: start, recording: info?.duration ?? duration, video: duration, lanes: true)
        }
        if pasted.isEmpty { report(String(localized: "Não sobra espaço para a cópia depois do item.")) }
        else { selected = Set(pasted) }
    }

    /// `,` e `.`: um quadro (com ⌥, dez) para trás ou para a frente, sem o ímã. Empurrões seguidos são um passo de desfazer.
    func nudgeSelection(frames: Int) {
        guard edits.copied(selected) != nil else { return }
        let items = selected
        change(coalescing: \EditorModel.selected, named: "Empurrar") {
            $0.nudge(items, by: Double(frames) * frameDuration, recording: info?.duration ?? duration, video: duration)
        }
    }

    /// `/`: toca o intervalo do começo ao fim uma vez e para no fim dele.
    func playRange() {
        guard let range else { return }
        if player.rate != 0 { togglePlay() }
        seek(to: range.start)
        playsUntil = range.end
        player.rate = Float(playbackRate)
        clock.isPlaying = true
        clock.rate = player.rate
    }
}
