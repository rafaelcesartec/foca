import SwiftUI

/// O intervalo marcado (`EditorModel.range`): marcar pela agulha e o que fazer com ele. As contas ficam em
/// `RangeOperations.swift`; aqui, os passos de desfazer, os avisos e onde a agulha fica.
extension EditorModel {
    /// I: o começo do intervalo na agulha.
    func markRangeStart() {
        if let marked = TimeRange.markingStart(range, at: clock.time, duration: duration) { range = marked }
    }

    /// O: o fim do intervalo na agulha.
    func markRangeEnd() {
        if let marked = TimeRange.markingEnd(range, at: clock.time, duration: duration) { range = marked }
    }

    /// X: o trecho sob a agulha vira o intervalo.
    func markClipRange() {
        guard let i = edits.clipIndex(atEdited: clock.time) else { return }
        range = edits.editedSpans(of: .clip(i)).first
    }

    /// Apaga o intervalo e fecha o buraco; a agulha fica na emenda, para ver o corte.
    func deleteRange() {
        guard let range else { return }
        endGesture()
        var new = edits
        do { try new.deleteEdited(range) } catch { return report(error.localizedDescription) }
        change(named: "Apagar intervalo") { $0 = new }
        self.range = nil
        seek(to: range.start)
    }

    /// Apaga tudo fora do intervalo.
    func keepRange() {
        guard let range else { return }
        endGesture()
        let new: Edits
        do { new = try edits.excerpt(fromEdited: range.start, to: range.end) } catch { return report(error.localizedDescription) }
        change(named: "Manter só isto") { $0 = new }
        self.range = nil
        seek(to: 0)
    }

    /// A velocidade do que está no intervalo; ele continua marcado, com a duração nova.
    func setRangeSpeed(_ speed: Double) {
        guard let range else { return }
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
        guard let range, let info else { return }
        guard let block = edits.zoomBlock(forEdited: range) else { return report(String(localized: "O intervalo é curto demais.")) }
        if let i = change(named: "Zoom no intervalo", { $0.addZoom(covering: block, events: events, duration: info.duration) }) {
            selection = .zoom(i)
        } else {
            report(String(localized: "O intervalo é curto demais para um zoom."))
        }
    }

    /// O botão direito no intervalo (`t`: o tempo sob o mouse): as ações da barrinha. Nil fora dele.
    func rangeMenu(at t: Double?) -> NSMenu? {
        guard let range, let t, range.contains(t) else { return nil }
        let menu = NSMenu()
        menu.addItem(MenuAction(String(localized: "Apagar"), shortcut: .delete) { self.deleteRange() })
        menu.addItem(MenuAction(String(localized: "Manter só isto")) { self.keepRange() })
        let speeds = NSMenuItem(title: String(localized: "Velocidade"), action: nil, keyEquivalent: "")
        speeds.submenu = NSMenu()
        for speed in TimeRange.speeds { speeds.submenu?.addItem(MenuAction(formatSpeed(speed)) { self.setRangeSpeed(speed) }) }
        menu.addItem(speeds)
        menu.addItem(MenuAction(String(localized: "Zoom aqui")) { self.zoomRange() })
        menu.addItem(.separator())
        menu.addItem(MenuAction(String(localized: "Limpar intervalo"), shortcut: .deselect) { self.range = nil })
        return menu
    }
}

/// O intervalo sobre as faixas: o resto escurece de leve e as pontas ganham uma linha na cor de destaque. Não pega o
/// mouse: as alças e a barrinha ficam na régua. Lê `model.range` aqui dentro, para marcar redesenhar só esta peça.
struct RangeOverlay: View {
    let model: EditorModel
    let pps: Double
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let range = model.range {
            let x = range.start * pps, width = max(range.duration * pps, 1.5)
            // No escuro escurecer quase não aparece: fora escurece mais e dentro clareia, para o contraste de 3:1.
            let dark = scheme == .dark
            let outside = Color.black.opacity(dark ? 0.55 : 0.22)
            ZStack(alignment: .topLeading) {
                outside.frame(width: x)
                outside.padding(.leading, x + width)
                Rectangle()
                    .fill(dark ? Color.white.opacity(0.26) : .clear)
                    .overlay(Color.accentColor.opacity(dark ? 0.22 : 0.12))
                    .overlay(alignment: .leading) { Rectangle().fill(Design.accent).frame(width: 1.5) }
                    .overlay(alignment: .trailing) { Rectangle().fill(Design.accent).frame(width: 1.5) }
                    .frame(width: width)
                    .offset(x: x)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// O intervalo na régua: o mesmo tom, uma alça em cada ponta para ajustar (com o ímã) e a barrinha de ações com a duração.
struct RangeRuler: View {
    let model: EditorModel
    let pps: Double
    let viewport: TimelineViewport
    @Environment(\.timelineEdgeDrag) private var edgeDrag
    @State private var origin: (range: TimeRange, scroll: Double)?  // o intervalo e a rolagem de quando o arrasto começou

    var body: some View {
        if let range = model.range {
            let x = range.start * pps - viewport.rect.minX, width = max(range.duration * pps, 1.5)
            ZStack(alignment: .topLeading) {
                Color.clear.allowsHitTesting(false)
                Rectangle()
                    .fill(Color.accentColor.opacity(0.25))
                    .frame(width: width)
                    .offset(x: x)
                    .allowsHitTesting(false)
                handle(start: true, range: range, x: x)
                handle(start: false, range: range, x: x + width)
                if let barX = Self.barX(rangeX: x, rangeWidth: width, barWidth: RangeBar.width(range.duration), viewWidth: viewport.rect.width) {
                    RangeBar(model: model, duration: range.duration).offset(x: barX, y: 1)
                }
            }
            .onDisappear { if origin != nil { finish() } }  // vista removida no meio do arrasto: sem onEnded
        }
    }

    /// Onde fica a barrinha (x na vista): centrada na parte à vista do intervalo quando cabe nela com folga para as alças;
    /// senão logo depois do fim, ou antes do começo quando falta lugar à direita. Sempre inteira na vista; nil com o
    /// intervalo fora dela.
    nonisolated static func barX(rangeX: Double, rangeWidth: Double, barWidth: Double, viewWidth: Double) -> Double? {
        let lo = max(rangeX, 0), hi = min(rangeX + rangeWidth, viewWidth), gap = 8.0
        guard hi >= lo else { return nil }
        let x = hi - lo >= barWidth + 2 * gap ? (lo + hi - barWidth) / 2
            : rangeX + rangeWidth + gap + barWidth <= viewWidth ? rangeX + rangeWidth + gap
            : rangeX - gap - barWidth
        return min(max(0, x), max(0, viewWidth - barWidth))
    }

    /// A alça de uma ponta, centrada nela. Mede o arrasto pelo deslocamento na janela mais o quanto a vista rolou, como a
    /// cabeça da agulha: a ponta segue o mouse também na rolagem da borda.
    private func handle(start: Bool, range: TimeRange, x: Double) -> some View {
        let edge = start ? range.start : range.end, other = start ? range.end : range.start
        return Capsule()
            .fill(Design.accent)
            .overlay(Capsule().strokeBorder(.white.opacity(0.85), lineWidth: 1))
            .frame(width: 5, height: 16)
            .frame(width: 12, height: 20)
            .contentShape(Rectangle())
            // Antes do `.offset`: depois dele a área de cursor do AppKit fica no começo da régua.
            .cursor(.resizeLeftRight)
            .offset(x: x - 6)
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let o = origin ?? (range, viewport.rect.minX)
                    origin = o
                    model.beginGesture()  // a guia do ímã aparece e a escala fica parada; sem edição, não vira passo de desfazer
                    let moved = (start ? o.range.start : o.range.end) + (value.translation.width + viewport.rect.minX - o.scroll) / max(pps, 1e-6)
                    let t = model.snapped(moved, pps: pps, playhead: true)
                    if let marked = TimeRange.marked(from: t, to: start ? o.range.end : o.range.start, duration: model.duration) { model.range = marked }
                    edgeDrag(t * pps)
                }
                .onEnded { _ in finish() })
            .accessibilityElement()
            .accessibilityLabel(start ? Text("Começo do intervalo") : Text("Fim do intervalo"))
            .accessibilityValue(formatTime(edge))
            .accessibilityAdjustableAction { direction in
                let t = edge + (direction == .increment ? 0.1 : -0.1)
                if let marked = TimeRange.marked(from: t, to: other, duration: model.duration) { model.range = marked }
            }
    }

    private func finish() {
        origin = nil
        model.endGesture()
        edgeDrag(nil)
    }
}

/// A barrinha de ações do intervalo, na régua: a duração e, em ícones, Apagar, Manter só isto, Velocidade e Zoom aqui.
private struct RangeBar: View {
    let model: EditorModel
    let duration: Double

    private static let button = 20.0
    /// A largura que ela ocupa, para caber inteira na vista.
    static func width(_ duration: Double) -> Double { textWidth(TimeRange.durationLabel(duration), size: 10) + 12 + 4 * button + 4 }

    var body: some View {
        HStack(spacing: 0) {
            Text(TimeRange.durationLabel(duration))
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .padding(.horizontal, 6)
                .accessibilityLabel(Text("Duração: \(TimeRange.durationLabel(duration))"))
            action("Apagar", "trash", shortcut: EditorShortcut.delete.label) { model.deleteRange() }
            // O de dentro cheio dentro do contorno: fica só o de dentro.
            action("Manter só isto", "rectangle.center.inset.filled") { model.keepRange() }
            Menu {
                ForEach(TimeRange.speeds, id: \.self) { speed in Button(formatSpeed(speed)) { model.setRangeSpeed(speed) } }
            } label: {
                icon("gauge.with.dots.needle.67percent")
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .clickable()
            .tooltip("Velocidade")
            .accessibilityLabel(Text("Velocidade"))
            action("Zoom aqui", InspectorGroup.zoom.symbol) { model.zoomRange() }
        }
        .padding(.horizontal, 2)
        .frame(height: 18)
        .foregroundStyle(.white)
        // Quase opaca: os rótulos da régua não aparecem através dela; o fio claro a separa da régua escura.
        .background(.black.opacity(0.9), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
        .fixedSize()
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 10, weight: .semibold))
            .frame(width: Self.button, height: 16)
            .contentShape(Rectangle())
    }

    private func action(_ title: LocalizedStringResource, _ symbol: String, shortcut: String? = nil,
                        run: @escaping () -> Void) -> some View {
        Button(action: run) { icon(symbol) }
            .buttonStyle(.plain)
            .clickable()
            .tooltip(title, shortcut: shortcut)
            .accessibilityLabel(Text(title))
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
