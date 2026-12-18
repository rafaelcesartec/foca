import SwiftUI

/// As frases da legenda no idioma mostrado. Clicar escolhe a frase e leva a agulha ao ponto; clique duplo edita o texto;
/// arrastar move; as bordas mudam quando ela começa e termina; Delete apaga.
struct CaptionTrack: View {
    let model: EditorModel
    let pps: Double
    let sourceDuration: Double
    let visible: CGRect  // a janela que as faixas desenham: só as frases nela viram vista
    @Environment(\.timelineEdgeDrag) private var edgeDrag
    @State private var display = Display()
    @State private var hovered: Int?  // a frase sob o mouse (`Display.Item.id`): ganha a vista dela

    /// O que cada frase mostra, refeito só quando as frases ou os trechos mudam: arrastar outro item não refaz as contas das ~150 frases.
    private final class Display {
        struct Item: Identifiable {
            var id: Int { index << 16 | occurrence }  // Int: um String novo por frase a cada comparação do ForEach pesava na pinça
            let index: Int
            let occurrence: Int
            let text: String
            let label: String  // VoiceOver e dica prontos: a pinça só muda a largura, e refazer o texto localizado por frase pesava
            let help: String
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
                for (n, shown) in edits.editedCaptions(line).enumerated() {
                    let system = edits.captionSource(i) == .system
                    items.append(Item(index: i, occurrence: n, text: shown.text, label: CaptionTrack.accessibilityText(shown.text, system: system),
                                      help: system ? String(localized: "Do som da tela: \(shown.text)") : shown.text,
                                      piece: TimeRange(start: shown.start, end: shown.end), system: system))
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
        // A escolhida continua viva fora da janela: sumir no meio do arrasto cancelaria o gesto.
        let shown = display.items.filter { onScreen($0.piece, pps: pps, visible: visible) || selected.contains(.caption($0.index)) }
        let live = { (item: Display.Item) in selected.contains(.caption(item.index)) || hovered == item.id }
        let items = thin(shown)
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
            WindowCanvas(visible: visible) { context, size, place in
                let shape = Design.shape(Design.Radius.clip), color = hidden ? Design.TrackColor.hidden : Design.TrackColor.caption
                for item in shown where !live(item) {
                    let (x, width) = place(item.piece.start * pps, Self.width(item.piece, pps: pps))
                    guard x < size.width, x + width > 0 else { continue }
                    let height = item.half ? Self.halfHeight : size.height
                    let rect = CGRect(x: x, y: item.half && item.system ? size.height - height : 0, width: width, height: height)
                    context.fill(shape.path(in: rect), with: .color(color))
                    context.stroke(shape.inset(by: 0.375).path(in: rect), with: .color(.white.opacity(0.18)), lineWidth: 0.75)
                }
            }
            // No salto do zoom, só o texto precisa acompanhar a rolagem. As alças e os gestos ficam na frase ativa.
            ForEach(shown.filter { !live($0) && Self.width($0.piece, pps: pps) >= Self.plainWidth }) { item in
                let width = Self.width(item.piece, pps: pps)
                let x = item.piece.start * pps
                LineLabel(text: item.text, system: item.system, x: x, width: width)
                    .frame(width: width, height: item.half ? Self.halfHeight : nil, alignment: .leading)
                    .clipped()
                    .frame(maxHeight: .infinity, alignment: item.half ? (item.system ? .bottom : .top) : .center)
                    .offset(x: x)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            ThinItemTouch(items: items,
                          label: { id in display.items.first { $0.id == id }.flatMap { live($0) ? nil : $0.label } },
                          click: { id, x in model.click(.caption(id >> 16), at: x / max(pps, 1e-6)) },
                          options: { model.openOptions(.caption($0 >> 16)) },
                          drag: { id, value in
                              edgeDrag(value.location.x)
                              Self.move(id >> 16, occurrence: id & 0xFFFF, by: value, model: model, pps: pps, sourceDuration: sourceDuration)
                          },
                          drop: { _, _ in model.endGesture(); edgeDrag(nil) })
            ForEach(shown.filter(live)) { item in
                Line(model: model, pps: pps, sourceDuration: sourceDuration, index: item.index, occurrence: item.occurrence, text: item.text, label: item.label, help: item.help, piece: item.piece,
                     selected: selected.contains(.caption(item.index)), system: item.system, hidden: hidden)
                    .frame(height: item.half ? Self.halfHeight : nil)
                    .frame(maxHeight: .infinity, alignment: item.half ? (item.system ? .bottom : .top) : .center)
            }
        }
        .thinItemHover(items) { id in
            guard hovered != id else { return }
            if let old = hovered, model.hovered == .caption(old >> 16) { model.hovered = nil }
            hovered = id
            if let id { model.hovered = .caption(id >> 16) }
        }
    }

    nonisolated static let halfHeight = 13.5
    /// Abaixo disso sobram menos de 16 pt para o texto (duas ou três letras): a frase é só o bloco, desenhado.
    private static let plainWidth = 30.0
    fileprivate nonisolated static func width(_ piece: TimeRange, pps: Double) -> Double { max(piece.duration * pps - 1, 4) }

    /// O corpo de uma frase arrastada, do bloco dela ou, quando ainda é só desenho, da faixa (`ThinItemTouch`).
    private static func move(_ i: Int, occurrence: Int, by value: DragGesture.Value, model: EditorModel, pps: Double, sourceDuration: Double) {
        model.selection = .caption(i)
        model.drag { edits in
            guard let line = edits.captions.flatMap({ $0.tracks[$0.language] })?[safe: i] else { return }
            let range = TimeRange(start: line.start, end: line.end)
            guard let shown = edits.editedCaptions(line)[safe: occurrence] else { return }
            let dx = value.translation.width / pps
            let shift = model.snapShift(start: shown.start + dx, end: shown.end + dx, pps: pps, excluding: .caption(i))
            // O corpo anda em tempo editado, como as bordas.
            // shortcut: com trechos fora de ordem, passar por uma junção pode saltar o item; tratar quando alguém reordenar e reclamar.
            edits.moveCaption(i, toStart: edits.sourceStart(of: range, movedTo: shown.start + dx + shift), duration: sourceDuration)
        }
    }

    private func thin(_ items: [Display.Item]) -> [ThinItem] {
        items.map { item in
            let width = Self.width(item.piece, pps: pps)
            return Self.thinItem(id: item.id, x: item.piece.start * pps, width: width, half: item.half, system: item.system, trackHeight: EditorTimeline.laneHeight)
        }
    }

    /// A área de uma frase estreita, a mesma do desenho: sobreposta à outra fonte, meia altura, o microfone em cima.
    nonisolated static func thinItem(id: Int, x: Double, width: Double, half: Bool, system: Bool, trackHeight: Double) -> ThinItem {
        var item = ThinItem(id: id, x: x, width: width)
        if half { item.height = halfHeight; item.top = system ? trackHeight - halfHeight : 0 }
        return item
    }

    /// Quais frases (pedaço em tempo editado e se é do som da tela) se sobrepõem a uma da outra fonte: só essas dividem a
    /// altura da faixa; as outras ficam inteiras, legíveis.
    nonisolated static func overlapsOtherSource(_ items: [(piece: TimeRange, system: Bool)]) -> [Bool] {
        guard items.contains(where: \.system), items.contains(where: { !$0.system }) else { return items.map { _ in false } }
        return items.map { item in
            items.contains { $0.system != item.system && $0.piece.start < item.piece.end && item.piece.start < $0.piece.end }
        }
    }

    private nonisolated static func accessibilityText(_ text: String, system: Bool) -> String {
        switch (text.isEmpty, system) {
        case (true, false): String(localized: "Frase vazia")
        case (true, true): String(localized: "Frase vazia. Do som da tela")
        case (false, false): String(localized: "Frase: \(text)")
        case (false, true): String(localized: "Frase: \(text). Do som da tela")
        }
    }

    private struct LineLabel: View {
        let text: String
        let system: Bool
        let x: Double
        let width: Double

        var body: some View {
            HStack(spacing: 3) {
                if system { Image(systemName: "speaker.wave.2").imageScale(.small) }
                Text(text).lineLimit(1)
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .stickyLeading(x: x, width: width)
        }
    }

    private struct Line: View {
        let model: EditorModel
        let pps: Double
        let sourceDuration: Double
        let index: Int
        let occurrence: Int
        let text: String
        let label: String
        let help: String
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

        var body: some View {
            let i = index
            let width = CaptionTrack.width(piece, pps: pps)
            let shape = Design.shape(Design.Radius.clip)
            shape
                .fill(hidden ? Design.TrackColor.hidden : Design.TrackColor.caption)
                // Estreito demais para o texto aparecer: sem rótulo (e sem ler a rolagem). A dica e o VoiceOver seguem com o texto.
                .overlay(alignment: .leading) {
                    if width >= detailWidth {
                        LineLabel(text: text, system: system, x: piece.start * pps, width: width)
                    }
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
                                      let shown = edits.editedCaptions(line)[safe: occurrence] else { return }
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
                                      let shown = edits.editedCaptions(line)[safe: occurrence] else { return }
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
                .accessibilityLabel(label)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { model.click(.caption(i), at: piece.start, count: 1, shift: false, command: false) }
                .itemOptions(.caption(i), model: model)
                .help(help)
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
                        CaptionTrack.move(i, occurrence: occurrence, by: value, model: model, pps: pps, sourceDuration: sourceDuration)
                    }
                    .onEnded { _ in dragging = false; model.endGesture(); edgeDrag(nil) })
                // Vista removida no meio do arrasto: o SwiftUI cancela o gesto sem onEnded.
                .onDisappear { if dragging { dragging = false; model.endGesture(); edgeDrag(nil) } }
        }
    }
}
