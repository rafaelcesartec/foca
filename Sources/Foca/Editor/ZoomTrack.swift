import SwiftUI

struct ZoomTrack: View {
    let model: EditorModel
    let pps: Double
    let sourceDuration: Double
    let visible: CGRect
    @Environment(\.timelineEdgeDrag) private var edgeDrag
    @State private var display = Display()
    @State private var hovered: Int?  // o pedaço sob o mouse (`Piece.id`): ganha a vista dele

    /// Os pedaços de cada zoom, refeitos só quando os zooms ou os trechos mudam: a pinça muda `pps`, não eles.
    @MainActor private final class Display {
        private var key: (zoom: [ZoomSegment], keep: [TimeRange])?
        private(set) var pieces: [Piece] = []
        private(set) var occupied: [TimeRange] = []

        func update(_ edits: Edits) {
            if let key, key.zoom == edits.zoom, key.keep == edits.keep { return }
            key = (edits.zoom, edits.keep)
            pieces = edits.zoom.indices.flatMap { i in
                let ranges = edits.zoomEditedPieces(i)
                let segment = edits.zoom[i]
                return ranges.enumerated().map { n, range in
                    Piece(segment: i, index: n, range: range, first: n == 0, last: n == ranges.count - 1,
                          label: ZoomTrack.accessibilityText(segment, at: range.start))
                }
            }
            occupied = pieces.map(\.range)
        }
    }

    /// O que o bloco do zoom mostra, como no Recordly. Com lugar: a lupa, a ampliação e, no zoom automático, o mouse com
    /// "Automático", que encurta até "Auto…" antes de sair. Faltando lugar, sai nessa ordem: o automático, depois a lupa
    /// (fica o número), depois o número (fica a lupa), e por fim nada. O feito à mão não tem marca: sem "Automático", é seu.
    struct Badge: Hashable {
        var icon = false
        var scale: String?
        var autoWidth: Double?  // o lugar da palavra "Automático"; nil: o automático não aparece
    }

    static func badge(scale: Double, automatic: Bool, width: Double,
                      measure: (String) -> Double = { cachedWidth($0) }) -> Badge {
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

    /// Uma frase inteira por caso, para cada idioma ordenar como quiser.
    private static func accessibilityText(_ segment: ZoomSegment, at start: Double) -> String {
        let scale = formatScale(segment.scale), time = formatTime(start)
        return segment.manual ? String(localized: "Zoom \(scale), \(time)") : String(localized: "Zoom automático \(scale), \(time)")
    }

    /// A largura de cada rótulo medida uma vez: medir com o AppKit cada bloco a cada passo da pinça pesava.
    private static var widths: [String: Double] = [:]
    @MainActor private static func cachedWidth(_ text: String) -> Double {
        if let width = widths[text] { return width }
        if widths.count > 64 { widths.removeAll() }
        let width = textWidth(text, size: 10.5, weight: .semibold)
        widths[text] = width
        return width
    }

    static let iconWidth = 11.0, mouseWidth = 8.0, gap = 3.0
    static func formatScale(_ scale: Double) -> String { "\(scale.formatted(.number.precision(.fractionLength(1))))×" }

    private struct Piece: Identifiable {
        var id: Int { segment << 16 | index }  // Int: um String novo por pedaço a cada comparação do ForEach pesava na pinça
        let segment: Int
        let index: Int
        let range: TimeRange
        let first: Bool
        let last: Bool
        let label: String  // VoiceOver pronto: a pinça só muda a largura
    }

    var body: some View {
        let edits = model.edits
        let _ = display.update(edits)
        let pieces = display.pieces
        ZStack(alignment: .leading) {
            Design.shape(Design.Radius.clip).fill(Design.Surface.well)
            // O vazio da faixa: um clique cria um zoom ali (os blocos ficam por cima e pegam o clique deles).
            EmptySpaceAdder(model: model, pps: pps, title: "Adicionar zoom", occupied: display.occupied,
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
            let shown = pieces.filter { onScreen($0.range, pps: pps, visible: visible) || selected.contains(.zoom($0.segment)) }
            let live = { (piece: Piece) in selected.contains(.zoom(piece.segment)) || hovered == piece.id }
            // Só o pedaço escolhido ou sob o mouse é vista (`ThinItem`): os outros são desenho, com o mesmo selo.
            let drawn = shown.filter { !live($0) }
            let badges = Dictionary(drawn.compactMap { piece in
                Self.width(piece, pps: pps) >= detailWidth ? (piece.id, Self.badge(edits.zoom[piece.segment], width: Self.width(piece, pps: pps))) : nil
            }) { first, _ in first }
            WindowCanvas(visible: visible) { context, size, place in
                let shape = Design.shape(Design.Radius.clip)
                for piece in drawn {
                    let start = piece.range.start * pps, full = Self.width(piece, pps: pps)
                    let (x, width) = place(start, full)
                    guard x < size.width, x + width > 0 else { continue }
                    let path = shape.path(in: CGRect(x: x, y: 0, width: width, height: size.height))
                    context.fill(path, with: .color(Design.TrackColor.zoom))
                    if let badge = badges[piece.id], let label = context.resolveSymbol(id: badge) {
                        // Centrado no pedaço à vista e cortado pelo bloco, como na vista dele (`drawn(in:)`).
                        let span = visibleSpan(x: start, width: full, visible: visible)
                        var inside = context
                        inside.clip(to: path)
                        let left = place(start + (span.lowerBound + span.upperBound - label.size.width) / 2, 0).x
                        inside.draw(label, at: CGPoint(x: left, y: size.height / 2), anchor: .leading)
                    }
                    context.stroke(shape.inset(by: 0.375).path(in: CGRect(x: x, y: 0, width: width, height: size.height)),
                                   with: .color(.white.opacity(0.2)), lineWidth: 0.75)
                }
            } symbols: {
                ForEach(Array(Set(badges.values)), id: \.self) { BadgeLabel(badge: $0).tag($0) }
            }
            ThinItemTouch(items: items(shown),
                          label: { id in pieces.first { $0.id == id }.flatMap { live($0) ? nil : $0.label } },
                          click: { id, x in model.click(.zoom(id >> 16), at: x / max(pps, 1e-6)) },
                          options: { model.openOptions(.zoom($0 >> 16)) },
                          drag: { id, value in
                              edgeDrag(value.location.x)
                              Self.move(id >> 16, by: value, model: model, pps: pps, sourceDuration: sourceDuration)
                          },
                          drop: { _, _ in model.endGesture(); edgeDrag(nil) })
            ForEach(shown.filter(live)) { piece in
                // O bloco recebe só o pedaço dele à vista, que não muda no bloco inteiro dentro da janela: com a janela,
                // todos se refaziam a cada troca dela.
                Block(model: model, pps: pps, sourceDuration: sourceDuration,
                      span: visibleSpan(x: piece.range.start * pps, width: Self.width(piece, pps: pps), visible: visible),
                      piece: piece, segment: edits.zoom[piece.segment],
                      selected: selected.contains(.zoom(piece.segment)))
            }
        }
        .thinItemHover(items(pieces.filter { onScreen($0.range, pps: pps, visible: visible) })) { id in
            guard hovered != id else { return }
            if let old = hovered, model.hovered == .zoom(old >> 16) { model.hovered = nil }
            hovered = id
            if let id { model.hovered = .zoom(id >> 16) }
        }
    }

    private nonisolated static func width(_ piece: Piece, pps: Double) -> Double { max(piece.range.duration * pps, 4) }

    /// O corpo de um zoom arrastado, do bloco dele ou, quando ainda é só desenho, da faixa (`ThinItemTouch`).
    private static func move(_ i: Int, by value: DragGesture.Value, model: EditorModel, pps: Double, sourceDuration: Double) {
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

    /// Abaixo de `detailWidth` nada cabe (o selo pede mais de 16 pt): nem mede.
    private static func badge(_ segment: ZoomSegment, width: Double) -> Badge {
        width >= detailWidth ? badge(scale: segment.scale, automatic: !segment.manual, width: width) : Badge()
    }

    private func items(_ pieces: [Piece]) -> [ThinItem] {
        pieces.map { ThinItem(id: $0.id, x: $0.range.start * pps, width: Self.width($0, pps: pps)) }
    }

    /// O selo de um bloco: o mesmo na vista dele e no desenho dos outros, para a troca não aparecer.
    private struct BadgeLabel: View {
        let badge: Badge

        var body: some View {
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
        @Environment(\.timelineEdgeDrag) private var edgeDrag
        @GestureState private var moving = false
        @State private var trimming = false
        @State private var dragging = false

        var body: some View {
            let i = piece.segment
            let width = max(piece.range.duration * pps, 4)
            let shape = Design.shape(Design.Radius.clip)
            let detailed = width >= detailWidth
            return shape
                .fill(Design.TrackColor.zoom)
                .overlay {
                    BadgeLabel(badge: ZoomTrack.badge(segment, width: width))
                        .drawn(in: span)  // centrado no pedaço à vista
                        .allowsHitTesting(false)
                }
                .overlay(shape.strokeBorder(.white.opacity(0.2), lineWidth: 0.75))
                .selectionRing(selected, in: shape)
                .clipShape(shape)
                .overlay(alignment: .topLeading) {
                    if moving || trimming { TimeBadge(time: piece.range.duration).padding(5) }
                }
                // As alças vêm com o bloco, que só é vista escolhido ou sob o mouse.
                .overlay(alignment: .leading) {
                    if piece.first {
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
                    if piece.last {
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
                .accessibilityElement()
                .accessibilityLabel(piece.label)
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
                        ZoomTrack.move(i, by: value, model: model, pps: pps, sourceDuration: sourceDuration)
                    }
                    .onEnded { _ in dragging = false; model.endGesture(); edgeDrag(nil) })
                // Vista removida no meio do arrasto: o SwiftUI cancela o gesto sem onEnded.
                .onDisappear { if dragging { dragging = false; model.endGesture(); edgeDrag(nil) } }
        }
    }
}
