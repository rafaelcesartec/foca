import Foundation

/// Onde um item fica entre os do mesmo tipo, na ordem em que aparecem no vídeo editado: o título do painel ("Zoom 3 de
/// 48 · 0:24.1 a 0:27.0") e as setas de anterior e próximo saem daqui. O que um corte escondeu inteiro não conta.
struct ItemPosition: Equatable {
    let item: EditorSelection
    let number: Int  // a partir de 1
    let count: Int
    let span: TimeRange  // tempo editado: do começo do primeiro pedaço ao fim do último

    /// Os itens de `same` (um tipo só, como `EditorModel.items(like:)`) que aparecem no vídeo, na ordem do tempo editado.
    static func ordered(_ same: [EditorSelection], in edits: Edits) -> [(item: EditorSelection, span: TimeRange)] {
        same.compactMap { item in
            let spans = edits.editedSpans(of: item)
            guard let first = spans.map(\.start).min(), let last = spans.map(\.end).max() else { return nil }
            return (item, TimeRange(start: first, end: last))
        }
        .sorted { $0.span.start < $1.span.start }
    }

    static func of(_ item: EditorSelection, among same: [EditorSelection], in edits: Edits) -> ItemPosition? {
        let list = ordered(same, in: edits)
        guard let n = list.firstIndex(where: { $0.item == item }) else { return nil }
        return ItemPosition(item: item, number: n + 1, count: list.count, span: list[n].span)
    }

    /// O vizinho `step` lugares adiante (−1: o anterior), nil passando das pontas.
    static func neighbor(of item: EditorSelection, by step: Int, among same: [EditorSelection], in edits: Edits) -> ItemPosition? {
        let list = ordered(same, in: edits)
        guard let n = list.firstIndex(where: { $0.item == item }), list.indices.contains(n + step) else { return nil }
        return ItemPosition(item: list[n + step].item, number: n + step + 1, count: list.count, span: list[n + step].span)
    }

    /// "Zoom 3 de 48 · 0:24.1 a 0:27.0".
    var title: String {
        let (n, start, end) = (number, formatTime(span.start), formatTime(span.end))
        return switch item {
        // Um trecho só é o vídeo todo: "Trecho 1 de 1" não diz nada.
        case .clip where count == 1: String(localized: "Vídeo inteiro · \(start) a \(end)")
        case .clip: String(localized: "Trecho \(n) de \(count) · \(start) a \(end)")
        case .zoom: String(localized: "Zoom \(n) de \(count) · \(start) a \(end)")
        case .caption: String(localized: "Frase \(n) de \(count) · \(start) a \(end)")
        case .media: String(localized: "Áudio \(n) de \(count) · \(start) a \(end)")
        }
    }
}

extension EditorSelection {
    /// "3 trechos": o título do painel com vários do mesmo tipo.
    static func countTitle(_ item: EditorSelection, _ count: Int) -> String {
        switch item {
        case .clip: String(localized: "\(count) trechos")
        case .zoom: String(localized: "\(count) zooms")
        case .caption: String(localized: "\(count) frases")
        case .media: String(localized: "\(count) áudios")
        }
    }
}

extension EditorSelection {
    /// O item que representa uma seleção de vários no inspetor: o de menor índice, para o painel não pular de um para outro.
    static func representative(_ selected: Set<EditorSelection>) -> EditorSelection? {
        selected.min { ($0.index ?? 0) < ($1.index ?? 0) }
    }
}

extension EditorModel {
    func position(of item: EditorSelection) -> ItemPosition? { ItemPosition.of(item, among: items(like: item), in: edits) }

    /// Os itens que o painel de `item` muda: os escolhidos do mesmo tipo quando ele está na seleção, senão só ele.
    func targets(of item: EditorSelection) -> [EditorSelection] {
        guard selected.contains(item) else { return [item] }
        return selected.filter(item.sameKind).sorted { ($0.index ?? 0) < ($1.index ?? 0) }
    }

    /// As setas ⌃ ⌄ do painel e o Tab da frase: o item anterior ou o próximo do mesmo tipo, com a agulha no começo dele.
    func openNeighbor(of item: EditorSelection, by step: Int, editing: Bool = false) {
        guard let next = ItemPosition.neighbor(of: item, by: step, among: items(like: item), in: edits) else { return }
        selection = next.item
        openOptions(next.item, editing: editing)
        seek(to: next.span.start)
    }

    /// "Mostrar" das exceções: escolhe esses itens na linha do tempo sem trocar a aba aberta pelo painel deles.
    func showChosen(_ items: [EditorSelection]) {
        selected = Set(items)
        selectionAnchor = items.first
        tabChosen = true
    }

    /// Divide a frase `i` na agulha; as duas metades ficam, e a da esquerda escolhida.
    func splitCaption(_ i: Int) {
        let t = Timeline(keep: edits.keep).sourceTime(clock.time)
        guard change(named: "Dividir frase", { $0.splitCaption(i, at: t) }) else {
            return report(String(localized: "Não dá para dividir: leve a agulha para dentro da frase, longe das pontas."))
        }
        selection = .caption(i)
    }

    /// Junta a frase `i` com a próxima da mesma fonte e deixa a frase juntada escolhida.
    func joinCaption(_ i: Int) {
        guard change(named: "Juntar frases", { $0.joinCaption(i) }) else { return }
        selection = .caption(i)
    }
}
