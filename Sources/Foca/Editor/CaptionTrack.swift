import SwiftUI

/// As frases da legenda no idioma mostrado. Clicar escolhe a frase e leva a agulha ao ponto; clique duplo edita o texto;
/// arrastar move; as bordas mudam quando ela começa e termina; Delete apaga.
struct CaptionTrack: View {
    let model: EditorModel
    let pps: Double
    let sourceDuration: Double
    let visible: CGRect  // a janela que as faixas desenham: só as frases nela viram vista
    @State private var display = Display()

    /// O que cada frase mostra, refeito só quando as frases ou os trechos mudam: arrastar outro item não refaz as contas das ~150 frases.
    private final class Display {
        struct Item: Identifiable {
            let id: Int  // posição da frase na faixa
            let text: String
            let piece: TimeRange
            let system: Bool
            var half = false  // sobreposta a uma frase da outra fonte: meia altura
        }
        private var key: (lines: [Caption], keep: [TimeRange])?
        private(set) var items: [Item] = []
        private(set) var occupied: [TimeRange] = []

        func update(_ lines: [Caption], _ edits: Edits) {
            if let key, key.lines == lines, key.keep == edits.keep { return }
            key = (lines, edits.keep)
            items = []
            occupied = []
            for (i, line) in lines.enumerated() {
                let pieces = edits.editedPieces(of: TimeRange(start: line.start, end: line.end))
                // Uma frase cortada pela metade aparece só na parte que ficou.
                // shortcut: num trecho duplicado a frase toca duas vezes no vídeo mas aparece uma só aqui; mostrar
                // todas as partes quando duplicar trechos com legenda virar comum.
                let shown = line.kept(in: edits.keep)
                // Sem palavras que aparecem, o vídeo esconde a frase; a faixa também.
                if shown.words?.isEmpty != true, let piece = pieces.first {
                    items.append(Item(id: i, text: shown.text, piece: piece, system: edits.captionSource(i) == .system))
                }
            }
            // Ocupado é só o que a faixa desenha: uma frase sem palavras que aparecem (cortadas pelo texto ou pelos
            // silêncios) some daqui, e o espaço dela, vazio à vista, recusava uma frase nova.
            occupied = items.map(\.piece)
            for (n, half) in CaptionTrack.overlapsOtherSource(items.map { ($0.piece, $0.system) }).enumerated() { items[n].half = half }
        }
    }

    var body: some View {
        let edits = model.edits
        let lines = edits.captions.flatMap { $0.tracks[$0.language] } ?? []
        let selected = model.selected
        let _ = display.update(lines, edits)
        ZStack(alignment: .leading) {
            Design.shape(Design.Radius.clip).fill(Design.Surface.well)
            // O vazio da faixa: um clique escreve uma frase ali (as frases ficam por cima e pegam o clique delas).
            EmptySpaceAdder(model: model, pps: pps, title: "Adicionar frase", occupied: display.occupied,
                            block: (Edits.newCaptionLength, Edits.minCaption)) { model.addCaption($0) }
            if lines.isEmpty {
                Text(model.transcribing.map { $0 == 0 ? String(localized: "Preparando a transcrição…") : String(localized: "Transcrevendo \(Int($0 * 100))%…") }
                     ?? String(localized: "Clique num ponto para escrever uma frase"))
                    .monospacedDigit()
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 12)
                    .allowsHitTesting(false)
            }
            // Uma pista só; a frase sobreposta a outra de outra fonte divide a altura: em cima o microfone, embaixo o som da tela.
            let hidden = edits.captions?.visible == false
            // A escolhida continua viva fora da janela: sumir no meio do arrasto cancelaria o gesto.
            ForEach(display.items.filter { onScreen($0.piece, pps: pps, visible: visible) || selected.contains(.caption($0.id)) }) { item in
                Line(model: model, pps: pps, sourceDuration: sourceDuration, index: item.id, text: item.text, piece: item.piece,
                     selected: selected.contains(.caption(item.id)), system: item.system, hidden: hidden)
                    .frame(height: item.half ? 13.5 : nil)
                    .frame(maxHeight: .infinity, alignment: item.half ? (item.system ? .bottom : .top) : .center)
            }
        }
    }

    /// Quais frases (pedaço em tempo editado e se é do som da tela) se sobrepõem a uma da outra fonte: só essas dividem a
    /// altura da faixa; as outras ficam inteiras, legíveis.
    nonisolated static func overlapsOtherSource(_ items: [(piece: TimeRange, system: Bool)]) -> [Bool] {
        guard items.contains(where: \.system), items.contains(where: { !$0.system }) else { return items.map { _ in false } }
        return items.map { item in
            items.contains { $0.system != item.system && $0.piece.start < item.piece.end && item.piece.start < $0.piece.end }
        }
    }

    private struct Line: View {
        let model: EditorModel
        let pps: Double
        let sourceDuration: Double
        let index: Int
        let text: String
        let piece: TimeRange
        let selected: Bool  // vem do pai: ler `model.selected` aqui refaria as ~150 frases a cada seleção
        let system: Bool    // a frase é do som da tela, não do microfone
        let hidden: Bool    // a legenda está escondida no vídeo
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.timelineEdgeDrag) private var edgeDrag
        @GestureState private var moving = false
        @State private var trimming = false
        @State private var dragging = false
        @State private var hovering = false

        private var accessibilityText: String {
            switch (text.isEmpty, system) {
            case (true, false): String(localized: "Frase vazia")
            case (true, true): String(localized: "Frase vazia. Do som da tela")
            case (false, false): String(localized: "Frase: \(text)")
            case (false, true): String(localized: "Frase: \(text). Do som da tela")
            }
        }

        var body: some View {
            let i = index
            let width = max(piece.duration * pps - 1, 4)
            let shape = Design.shape(Design.Radius.clip)
            shape
                .fill(hidden ? Design.TrackColor.hidden : Design.TrackColor.caption)
                .overlay(alignment: .leading) {
                    HStack(spacing: 3) {
                        if system { Image(systemName: "speaker.wave.2").imageScale(.small) }
                        Text(text).lineLimit(1)
                    }
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .stickyLeading(x: piece.start * pps, width: width)
                }
                .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.75))
                .selectionRing(selected, in: shape)
                .clipShape(shape)
                .overlay(alignment: .topLeading) {
                    if moving || trimming { TimeBadge(time: piece.duration).padding(5) }
                }
                // As alças só existem na frase selecionada ou sob o mouse (150 alças sempre montadas pesavam à toa).
                .overlay(alignment: .leading) {
                    if selected || hovering {
                        EdgeHandle(blockWidth: width) { dx in
                            model.selection = .caption(i)
                            trimming = true
                            model.drag { edits in
                                guard let line = edits.captions.flatMap({ $0.tracks[$0.language] })?[safe: i],
                                      let shown = edits.editedPieces(of: TimeRange(start: line.start, end: line.end)).first else { return }
                                let target = model.snapped(shown.start + dx / pps, pps: pps, excluding: .caption(i), playhead: true)
                                edits.resizeCaption(i, start: Timeline(keep: edits.keep).sourceTime(target), duration: sourceDuration)
                            }
                        } endGesture: { trimming = false; model.endGesture() }
                    }
                }
                .overlay(alignment: .trailing) {
                    if selected || hovering {
                        EdgeHandle(blockWidth: width) { dx in
                            model.selection = .caption(i)
                            trimming = true
                            model.drag { edits in
                                guard let line = edits.captions.flatMap({ $0.tracks[$0.language] })?[safe: i],
                                      let shown = edits.editedPieces(of: TimeRange(start: line.start, end: line.end)).first else { return }
                                let target = model.snapped(shown.end + dx / pps, pps: pps, excluding: .caption(i), playhead: true)
                                edits.resizeCaption(i, end: Timeline(keep: edits.keep).sourceEnd(target),
                                                    duration: sourceDuration)
                            }
                        } endGesture: { trimming = false; model.endGesture() }
                    }
                }
                .frame(width: width)
                .onHover { inside in
                    withAnimation(Design.snappy(reduceMotion)) { hovering = inside }
                }
                .accessibilityElement()
                .accessibilityLabel(accessibilityText)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { model.click(.caption(i), at: piece.start, count: 1, shift: false, command: false) }
                .itemOptions(.caption(i), model: model)
                .help(system ? String(localized: "Do som da tela: \(text)") : text)
                // Antes do `.offset`: depois dele a área de cursor do AppKit fica no começo da faixa e a mão pisca com a seta.
                .grabbable(dragging: moving, when: width >= detailWidth || moving)
                .offset(x: piece.start * pps)
                // Um gesto só, com o número de cliques do evento: com um de clique duplo, o simples esperaria por ele.
                .onTapGesture(coordinateSpace: .named(timelineSpace)) { location in
                    model.click(.caption(i), at: location.x / max(pps, 1e-6))
                }
                .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named(timelineSpace))
                    .updating($moving) { _, state, _ in state = true }
                    .onChanged { value in
                        dragging = true
                        edgeDrag(value.location.x)
                        model.selection = .caption(i)
                        model.drag { edits in
                            guard let line = edits.captions.flatMap({ $0.tracks[$0.language] })?[safe: i] else { return }
                            let range = TimeRange(start: line.start, end: line.end)
                            guard let first = edits.editedPieces(of: range).first else { return }
                            let dx = value.translation.width / pps
                            let shift = model.snapShift(start: first.start + dx, end: first.end + dx, pps: pps, excluding: .caption(i))
                            // O corpo anda em tempo editado, como as bordas.
                            // shortcut: com trechos fora de ordem, passar por uma junção pode saltar o item; tratar quando alguém reordenar e reclamar.
                            edits.moveCaption(i, toStart: edits.sourceStart(of: range, movedTo: first.start + dx + shift), duration: sourceDuration)
                        }
                    }
                    .onEnded { _ in dragging = false; model.endGesture(); edgeDrag(nil) })
                // Vista removida no meio do arrasto: o SwiftUI cancela o gesto sem onEnded.
                .onDisappear { if dragging { dragging = false; model.endGesture(); edgeDrag(nil) } }
        }
    }
}
