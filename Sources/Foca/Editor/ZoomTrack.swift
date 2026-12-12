import SwiftUI

struct ZoomTrack: View {
    let model: EditorModel
    let pps: Double
    let sourceDuration: Double
    let visible: CGRect

    /// O que o bloco do zoom mostra, como no Recordly. Com lugar: a lupa, a ampliação e, no zoom automático, o mouse com
    /// "Automático", que encurta até "Auto…" antes de sair. Faltando lugar, sai nessa ordem: o automático, depois a lupa
    /// (fica o número), depois o número (fica a lupa), e por fim nada. O feito à mão não tem marca: sem "Automático", é seu.
    struct Badge: Equatable {
        var icon = false
        var scale: String?
        var autoWidth: Double?  // o lugar da palavra "Automático"; nil: o automático não aparece
    }

    static func badge(scale: Double, automatic: Bool, width: Double,
                      measure: (String) -> Double = { textWidth($0, size: 10.5, weight: .semibold) }) -> Badge {
        let room = width - 10, label = formatScale(scale), labelWidth = measure(label)
        let both = iconWidth + gap + labelWidth
        if automatic {
            let word = String(localized: "Automático")
            let left = room - both - gap - mouseWidth - gap
            if left >= measure(String(word.prefix(4)) + "…") { return Badge(icon: true, scale: label, autoWidth: min(left, measure(word))) }
        }
        if both <= room { return Badge(icon: true, scale: label) }
        if labelWidth <= room { return Badge(scale: label) }
        if iconWidth <= room { return Badge(icon: true) }
        return Badge()
    }

    static let iconWidth = 11.0, mouseWidth = 8.0, gap = 3.0
    static func formatScale(_ scale: Double) -> String { "\(scale.formatted(.number.precision(.fractionLength(1))))×" }

    private struct Piece: Identifiable {
        var id: String { "\(segment)-\(index)" }
        let segment: Int
        let index: Int
        let range: TimeRange
        let first: Bool
        let last: Bool
    }

    var body: some View {
        let edits = model.edits
        let pieces = edits.zoom.indices.flatMap { i in
            let ranges = edits.zoomEditedPieces(i)
            return ranges.enumerated().map { n, range in
                Piece(segment: i, index: n, range: range, first: n == 0, last: n == ranges.count - 1)
            }
        }
        ZStack(alignment: .leading) {
            Design.shape(Design.Radius.clip).fill(Design.Surface.well)
            // O vazio da faixa: um clique cria um zoom ali (os blocos ficam por cima e pegam o clique deles).
            EmptySpaceAdder(model: model, pps: pps, title: "Adicionar zoom", occupied: pieces.map(\.range),
                            block: (Edits.newZoomLength, Edits.minZoom)) { model.addZoom($0) }
            if pieces.isEmpty {
                Text("Clique num ponto para criar um zoom")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 12)
                    .allowsHitTesting(false)
            }
            // O escolhido continua vivo fora da janela: sumir no meio do arrasto cancelaria o gesto.
            let selected = model.selected
            ForEach(pieces.filter { onScreen($0.range, pps: pps, visible: visible) || selected.contains(.zoom($0.segment)) }) { piece in
                // O bloco recebe só o pedaço dele à vista, que não muda no bloco inteiro dentro da janela: com a janela,
                // todos se refaziam a cada troca dela.
                Block(model: model, pps: pps, sourceDuration: sourceDuration,
                      span: visibleSpan(x: piece.range.start * pps, width: max(piece.range.duration * pps, 4), visible: visible),
                      piece: piece, segment: edits.zoom[piece.segment],
                      selected: selected.contains(.zoom(piece.segment)))
            }
        }
    }

    /// Struct à parte para guardar se este bloco está sendo arrastado (muda o cursor do mouse).
    private struct Block: View {
        let model: EditorModel
        let pps: Double
        let sourceDuration: Double
        let span: ClosedRange<Double>  // o pedaço do bloco dentro da janela das faixas
        let piece: Piece
        let segment: ZoomSegment
        let selected: Bool  // vem do pai: ler `model.selected` aqui refaria todos os blocos a cada seleção
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.timelineEdgeDrag) private var edgeDrag
        @GestureState private var moving = false
        @State private var trimming = false
        @State private var dragging = false
        @State private var hovering = false

        /// Uma frase inteira por caso, para cada idioma ordenar como quiser.
        private var accessibilityText: String {
            let scale = ZoomTrack.formatScale(segment.scale), time = formatTime(piece.range.start)
            return segment.manual ? String(localized: "Zoom \(scale), \(time)") : String(localized: "Zoom automático \(scale), \(time)")
        }

        var body: some View {
            let i = piece.segment
            let width = max(piece.range.duration * pps, 4)
            let shape = Design.shape(Design.Radius.clip)
            let badge = ZoomTrack.badge(scale: segment.scale, automatic: !segment.manual, width: width)
            let detailed = width >= detailWidth
            return shape
                .fill(Design.TrackColor.zoom)
                .overlay {
                    HStack(spacing: ZoomTrack.gap) {
                        if badge.icon { Image(systemName: InspectorGroup.zoom.symbol).font(.system(size: 9, weight: .semibold)) }
                        if let scale = badge.scale { Text(verbatim: scale).font(.system(size: 10.5, weight: .semibold).monospacedDigit()) }
                        if let width = badge.autoWidth {
                            Image(systemName: "computermouse.fill").font(.system(size: 8, weight: .semibold)).padding(.leading, ZoomTrack.gap)
                            Text("Automático").font(.system(size: 10.5, weight: .semibold)).lineLimit(1).truncationMode(.tail)
                                .frame(width: width, alignment: .leading)
                        }
                    }
                    .foregroundStyle(.white)
                    .fixedSize()
                    .drawn(in: span)  // centrado no pedaço à vista
                    .allowsHitTesting(false)
                }
                .overlay(shape.strokeBorder(.white.opacity(0.2), lineWidth: 0.75))
                .selectionRing(selected, in: shape)
                .clipShape(shape)
                .overlay(alignment: .topLeading) {
                    if moving || trimming { TimeBadge(time: piece.range.duration).padding(5) }
                }
                // As alças só no bloco escolhido ou sob o mouse, como nas frases: sempre montadas, eram 220 à toa.
                .overlay(alignment: .leading) {
                    if piece.first, selected || hovering {
                        EdgeHandle(blockWidth: width) { dx in
                            model.selection = .zoom(i)
                            trimming = true
                            model.drag { edits in
                                // A borda segue o mouse no tempo editado, mesmo que o começo real esteja num corte.
                                // shortcut: com trechos fora de ordem, passar por uma junção pode saltar a borda para
                                // outro ponto da gravação; tratar quando alguém reordenar e reclamar.
                                guard let edge = edits.zoomEditedPieces(i).first?.start else { return }
                                let target = model.snapped(edge + dx / pps, pps: pps, excluding: .zoom(i), playhead: true)
                                let t = Timeline(keep: edits.keep).sourceTime(target)
                                edits.resizeZoom(i, start: t, duration: sourceDuration)
                            }
                        } endGesture: { trimming = false; model.endGesture() }
                    }
                }
                .overlay(alignment: .trailing) {
                    if piece.last, selected || hovering {
                        EdgeHandle(blockWidth: width) { dx in
                            model.selection = .zoom(i)
                            trimming = true
                            model.drag { edits in
                                guard let edge = edits.zoomEditedPieces(i).last?.end else { return }
                                let target = model.snapped(edge + dx / pps, pps: pps, excluding: .zoom(i), playhead: true)
                                let t = Timeline(keep: edits.keep).sourceEnd(target)
                                edits.resizeZoom(i, end: t, duration: sourceDuration)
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
                .accessibilityAction { model.click(.zoom(i), at: piece.range.start, count: 1, shift: false, command: false) }
                .itemOptions(.zoom(i), model: model)
                .help(segment.manual ? Text("Zoom feito à mão: gerar os zooms de novo não o troca") : Text("Zoom automático, do clique ou da digitação"))
                // Antes do `.offset`: depois dele a área de cursor do AppKit fica no começo da faixa e a mão pisca com a seta.
                .grabbable(dragging: moving, when: detailed || moving)
                .offset(x: piece.range.start * pps)
                .onTapGesture(coordinateSpace: .named(timelineSpace)) { location in
                    model.click(.zoom(i), at: location.x / max(pps, 1e-6))
                }
                .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named(timelineSpace))
                    .updating($moving) { _, state, _ in state = true }
                    .onChanged { value in
                        dragging = true
                        edgeDrag(value.location.x)
                        model.selection = .zoom(i)
                        model.drag { edits in
                            let dx = value.translation.width / pps
                            let pieces = edits.zoomEditedPieces(i)
                            guard let first = pieces.first else { return }
                            let shift = model.snapShift(start: first.start + dx, end: (pieces.last ?? first).end + dx, pps: pps, excluding: .zoom(i))
                            // O corpo anda em tempo editado, como as bordas.
                            // shortcut: com trechos fora de ordem, passar por uma junção pode saltar o item; tratar quando alguém reordenar e reclamar.
                            let range = TimeRange(start: edits.zoom[i].start, end: edits.zoom[i].end)
                            edits.moveZoom(i, toStart: edits.sourceStart(of: range, movedTo: first.start + dx + shift), duration: sourceDuration)
                        }
                    }
                    .onEnded { _ in dragging = false; model.endGesture(); edgeDrag(nil) })
                // Vista removida no meio do arrasto: o SwiftUI cancela o gesto sem onEnded.
                .onDisappear { if dragging { dragging = false; model.endGesture(); edgeDrag(nil) } }
        }
    }
}
