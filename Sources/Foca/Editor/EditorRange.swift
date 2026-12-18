import SwiftUI

/// O intervalo marcado (`EditorModel.range`): marcar pela agulha e o que fazer com ele. As contas ficam em
/// `RangeOperations.swift`; aqui, os passos de desfazer, os avisos e onde a agulha fica.
extension EditorModel {
    /// I, O e X marcam o quadro que se vê, sob o ponteiro ou na agulha.
    func markRangeStart() {
        if let marked = TimeRange.markingStart(range, at: clock.skim ?? clock.time, duration: duration) { range = marked }
    }

    func markRangeEnd() {
        if let marked = TimeRange.markingEnd(range, at: clock.skim ?? clock.time, duration: duration) { range = marked }
    }

    func markClipRange() {
        guard let i = edits.clipIndex(atEdited: clock.skim ?? clock.time) else { return }
        range = edits.editedSpans(of: .clip(i)).first
    }

    func beginRangeDrag() {
        player.pause()
        playsUntil = nil
        beginGesture()
    }

    func markRange(from: Double, to: Double, addingTo previous: [TimeRange]) {
        guard rangeTool else { return }
        let span = TimeRange.marked(from: from, to: to, duration: duration)
        ranges = span.map { previous.adding($0) } ?? previous
        rangeFrame = span.map { edgeTime(of: $0, start: to < from) }
    }

    /// A última imagem ainda dentro do intervalo, mesmo se a ponta cair numa emenda.
    func edgeTime(of range: TimeRange, start: Bool) -> Double {
        if start { return range.start }
        let lastFrame = (ceil(range.end / frameDuration - 1e-9) - 1) * frameDuration
        return max(range.start, lastFrame)
    }

    /// Apaga o intervalo e fecha o buraco; a agulha fica na emenda, para ver o corte.
    func deleteRange() {
        guard let range else { return }
        endGesture()
        var new = edits
        do { try new.retainSelection(ranges, keeping: false) } catch { return report(error.localizedDescription) }
        change(named: "Apagar intervalo") { $0 = new }
        self.range = nil
        seek(to: range.start)
    }

    /// Apaga tudo fora do intervalo.
    func keepRange() {
        guard hasRange else { return }
        endGesture()
        var new = edits
        do { try new.retainSelection(ranges, keeping: true) } catch { return report(error.localizedDescription) }
        change(named: "Manter só a seleção") { $0 = new }
        self.range = nil
        seek(to: 0)
    }

    /// A velocidade do que está no intervalo; ele continua marcado, com a duração nova.
    func setRangeSpeed(_ speed: Double) {
        guard ranges.count == 1, let range else { return }
        endGesture()
        var new = edits
        do {
            let span = try new.setSpeed(speed, inEdited: range)
            change(named: "Velocidade") { $0 = new }
            self.range = span
        } catch { report(error.localizedDescription) }
    }

    /// Um zoom cobrindo o intervalo, que fica escolhido (e o intervalo sai).
    func zoomRange() {
        guard ranges.count == 1, let range, let info else { return }
        guard let block = edits.zoomBlock(forEdited: range) else { return report(String(localized: "O intervalo é curto demais.")) }
        if let i = change(named: "Zoom no intervalo", { $0.addZoom(covering: block, events: events, duration: info.duration) }) {
            selection = .zoom(i)
        } else {
            report(String(localized: "O intervalo é curto demais para um zoom."))
        }
    }

    /// O botão direito no intervalo (`t`: o tempo sob o mouse): as ações da barrinha. Nil fora dele.
    func rangeMenu(at t: Double?) -> NSMenu? {
        guard let t, ranges.contains(where: { $0.contains(t) }) else { return nil }
        let menu = NSMenu()
        menu.addItem(MenuAction(String(localized: "Apagar intervalo"), shortcut: .delete) { self.deleteSelection() })
        menu.addItem(MenuAction(String(localized: "Manter só a seleção")) { self.keepRange() })
        let speeds = NSMenuItem(title: String(localized: "Velocidade"), action: nil, keyEquivalent: "")
        speeds.submenu = NSMenu()
        for speed in TimeRange.speeds { speeds.submenu?.addItem(MenuAction(formatSpeed(speed)) { self.setRangeSpeed(speed) }) }
        if ranges.count == 1 {
            menu.addItem(speeds)
            menu.addItem(MenuAction(String(localized: "Zoom no intervalo")) { self.zoomRange() })
        }
        for source in availableSources {
            let on = sourceIsOff(source)
            menu.addItem(MenuAction(String(localized: source.actionTitle(on: on))) { self.changeSource(source, on: on) })
        }
        menu.addItem(MenuAction(String(localized: "Desfocar área…")) { self.startBlur() })
        menu.addItem(MenuAction(String(localized: "Prévia do corte")) { self.previewCut() })
        menu.addItem(.separator())
        menu.addItem(MenuAction(String(localized: "Limpar intervalo"), shortcut: .deselect) { self.chooseTool(range: false) })
        return menu
    }
}

extension Edits.Source {
    func actionTitle(on: Bool) -> LocalizedStringResource {
        switch self {
        case .camera: on ? "Mostrar câmera" : "Ocultar câmera"
        case .screen: on ? "Mostrar tela" : "Ocultar tela"
        case .microphone: on ? "Ligar microfone" : "Silenciar microfone"
        case .system: on ? "Ligar som do Mac" : "Silenciar som do Mac"
        }
    }
}

extension EditorModel {
    var canExitRange: Bool {
        (rangeTool || hasRange) && !pickingBlur && !pickingFocus && !videoOnly && !previewingCut && gifWindow == nil
    }

    func chooseTool(range enabled: Bool) {
        guard gifWindow == nil else { return }
        if !enabled || !selected.isEmpty { deselect() }
        rangeTool = enabled
    }

    func sourceIsOff(_ source: Edits.Source) -> Bool {
        let off = edits.offPieces(source, hasCamera: info?.hasCamera == true)
        return ranges.allSatisfy { range in
            off.contains { $0.start <= range.start + 1e-9 && $0.end >= range.end - 1e-9 }
        }
    }

    func changeSource(_ source: Edits.Source, on: Bool) {
        guard hasRange, let info, availableSources.contains(source) else { return }
        change(named: source.actionTitle(on: on)) {
            $0.setSource(source, on: on, inEdited: ranges, hasCamera: info.hasCamera)
        }
    }

    func toggleMarker() {
        change(named: "Marcadores") { $0.toggleMarker(atEdited: clock.time, tolerance: frameDuration / 2) }
    }

    func nameMarker(at t: Double, _ text: String) {
        change(named: "Nome do marcador") { $0.nameMarker(atEdited: t, text, marks: info?.marks ?? []) }
    }

    /// Abre o campo do nome do marcador que está na agulha; sem marcador ali, cria um antes, como o M.
    func nameMarkerAtPlayhead() {
        let here = { self.edits.editedMarkers.first { abs($0 - self.clock.time) <= self.frameDuration / 2 } }
        if here() == nil { toggleMarker() }
        namingMarker = here()
    }

    func removeMarker(at t: Double) {
        change(named: "Remover marcador") { $0.toggleMarker(atEdited: t, tolerance: 1e-5) }
    }

    func startBlur() {
        guard let range else { return }
        player.pause()
        if !ranges.contains(where: { $0.contains(clock.time) }) { seek(to: range.start + range.duration / 2) }
        skim(to: nil)
        pickingBlur = true
    }

    func applyBlur(_ area: Sides?) {
        guard hasRange else { return }
        pickingBlur = false
        change(named: "Desfoque localizado") { $0.blur(area, inEdited: ranges) }
    }

    func previewCut() {
        guard hasRange, video != nil else { return }
        player.pause()
        playsUntil = nil
        skim(to: nil)
        previewingCut = true
    }
}

/// Só a ferramenta Intervalo cobre as faixas e recebe o arraste no lugar dos clipes.
struct RangeDrag: View {
    let model: EditorModel
    let pps: Double
    @Environment(\.timelineEdgeDrag) private var edgeDrag
    @State private var origin: (time: Double, ranges: [TimeRange])?

    var body: some View {
        let drag = DragGesture(minimumDistance: 3, coordinateSpace: .named(timelineSpace))
            .onChanged { value in
                guard pps > 0 else { return }
                if origin == nil {
                    model.beginRangeDrag()
                    let flags = NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
                    origin = (model.snapped(value.startLocation.x / pps, pps: pps, playhead: true), flags.contains(.shift) ? model.ranges : [])
                }
                guard let origin else { return }
                let to = model.snapped(value.location.x / pps, pps: pps, playhead: true)
                model.markRange(from: origin.time, to: to, addingTo: origin.ranges)
                edgeDrag(value.location.x)
            }
            .onEnded { _ in finish() }
        Color.clear.contentShape(Rectangle())
            .cursor(.iBeam)
            .tooltip("Arraste para marcar. ⇧ + arraste adiciona outro intervalo.")
            .gesture(drag)
            .onTapGesture { point in model.seek(to: point.x / max(pps, 1e-6)) }
            .onDisappear { if origin != nil { finish() } }
    }

    private func finish() {
        origin = nil
        model.endGesture()
        edgeDrag(nil)
    }
}

struct RangeOverlay: View {
    let model: EditorModel
    let pps: Double
    let visible: CGRect
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if model.hasRange {
            let ranges = model.ranges
            let span = visibleSpan(x: 0, width: model.duration * pps, visible: visible)
            Canvas { context, size in
                let dark = scheme == .dark
                var outside = Path(CGRect(origin: .zero, size: size))
                for range in ranges {
                    let rect = CGRect(x: range.start * pps - span.lowerBound, y: 0, width: range.duration * pps, height: size.height)
                    outside.addRect(rect)
                    context.fill(Path(rect), with: .color(.accentColor.opacity(0.12)))
                    context.stroke(Path(rect), with: .color(.accentColor), lineWidth: 1.5)
                }
                context.fill(outside, with: .color(.black.opacity(dark ? 0.45 : 0.22)), style: FillStyle(eoFill: true))
            }
            .drawn(in: span)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

struct RangeRuler: View {
    let model: EditorModel
    let pps: Double
    let viewport: TimelineViewport
    @Environment(\.timelineEdgeDrag) private var edgeDrag
    @State private var origin: (edge: Double, scroll: Double)?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.allowsHitTesting(false)
            ForEach(Array(model.ranges.enumerated()), id: \.offset) { i, range in
                let x = range.start * pps - viewport.rect.minX
                let width = range.duration * pps
                Rectangle().fill(Color.accentColor.opacity(0.25))
                    .frame(width: width).offset(x: x).allowsHitTesting(false)
                handle(i, start: true, edge: range.start, x: x)
                handle(i, start: false, edge: range.end, x: x + width)
            }
        }
        .onDisappear { if origin != nil { finish() } }
    }

    private func handle(_ i: Int, start: Bool, edge: Double, x: Double) -> some View {
        Capsule()
            .fill(Design.accent)
            .overlay(Capsule().strokeBorder(.white.opacity(0.85), lineWidth: 1))
            .frame(width: 6, height: 18)
            .frame(width: 13, height: 20)
            .contentShape(Rectangle())
            .cursor(.resizeLeftRight)
            .offset(x: x - 6.5)
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let o = origin ?? (edge, viewport.rect.minX)
                    if origin == nil { model.beginRangeDrag(); origin = o }
                    let moved = o.0 + (value.translation.width + viewport.rect.minX - o.1) / max(pps, 1e-6)
                    let t = model.snapped(moved, pps: pps, playhead: true)
                    model.ranges.moveEdge(i, start: start, to: t, duration: model.duration)
                    if let range = model.ranges[safe: i] { model.rangeFrame = model.edgeTime(of: range, start: start) }
                    edgeDrag(t * pps)
                }
                .onEnded { _ in finish() })
            .accessibilityElement()
            .accessibilityLabel(start ? Text("Começo do intervalo") : Text("Fim do intervalo"))
            .accessibilityValue(formatTime(edge))
            .accessibilityAdjustableAction { direction in
                model.ranges.moveEdge(i, start: start, to: edge + (direction == .increment ? 0.1 : -0.1), duration: model.duration)
            }
    }

    private func finish() {
        origin = nil
        model.endGesture()
        edgeDrag(nil)
    }
}

extension TimeRange {
    /// A duração do intervalo na barrinha: abaixo de um minuto, em segundos ("58,5 s"); "0:58.5" se lia como um ponto do
    /// vídeo, e não como a duração.
    static func durationLabel(_ duration: Double) -> String {
        if duration < 0.1 { return ValueSlider.text(duration, .seconds) }
        return duration < 60 ? SeamTransitionOptions.seconds(duration) : formatTime(duration)
    }
}
