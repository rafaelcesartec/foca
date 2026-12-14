import SwiftUI

/// Em cima da linha do tempo, de ponta a ponta, como nos editores de vídeo: tempo e ferramentas de edição à esquerda,
/// tocar no meio, e à direita som, velocidade, repetir, tela cheia e os modos da linha do tempo (ímã, prévia, zoom). Os controles saíram de
/// cima do vídeo para não atrapalhar a visibilidade; só na tela cheia do vídeo, sem esta barra, eles voltam para lá
/// (`VideoControls`). Andar por quadro e ir ao início ou ao fim ficam nos atalhos e no menu.
struct TransportBar: View {
    let model: EditorModel

    var body: some View {
        // Numa janela estreita some primeiro a régua do volume (fica o mudo), depois a do zoom da linha do tempo, o
        // ajustar à janela e por fim o ímã e a prévia; todos seguem no menu Vídeo e nos atalhos.
        ViewThatFits(in: .horizontal) {
            bar(squeeze: 0)
            bar(squeeze: 1)
            bar(squeeze: 2)
            bar(squeeze: 3)
            bar(squeeze: 4)
        }
        .font(.system(size: 13, weight: .medium))
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .frame(height: 38)  // os botões têm 28: 5 pontos em cima e embaixo, sem espremer
    }

    private func bar(squeeze: Int) -> some View {
        CenteredBar {
            // Três grupos de ações, como no CapCut: desfazer; cortar e apagar; acrescentar.
            HStack(spacing: 2) {
                TimeLabel(clock: model.clock, duration: model.duration)
                    .padding(.trailing, 6)
                UndoButtons(model: model)
                separator
                TimelineTools(model: model)
                SplitButton(model: model)
                TrimButton(model: model, action: .trimStart)
                TrimButton(model: model, action: .trimEnd)
                Button("Apagar", systemImage: "trash") { model.deleteSelection() }
                    .chromeButton()
                    .clickable()
                    .tooltip("Apagar", shortcut: EditorShortcut.delete.label)
                    .unavailable(model.selected.isEmpty && !model.hasRange)
                if squeeze < 4 {
                    separator
                    Button { model.addZoomAtPlayhead() } label: {
                        Label { Text("Adicionar zoom") } icon: { AddZoomIcon() }
                    }
                        .chromeButton()
                        .clickable()
                        .tooltip(EditorShortcut.addZoom.title, shortcut: EditorShortcut.addZoom.label)
                    Button("Adicionar áudio", systemImage: "music.note") { model.chooseMedia(.audio) }
                        .chromeButton()
                        .clickable()
                        .tooltip("Adicionar áudio", shortcut: EditorShortcut.importAudio.label)
                }
                // No fim do grupo, onde aparecer e sumir não empurra nenhum botão.
                if model.isRebuilding || model.importingMedia {
                    ProgressView()
                        .controlSize(.small)
                        .padding(.leading, 8)
                        .tooltip(model.importingMedia ? "Importando…" : "Montando o vídeo")
                }
            }

            PlayButton(model: model)

            HStack(spacing: 2) {
                VolumeControl(model: model, slider: squeeze < 1)
                RateButton(model: model)
                LoopButton(model: model)
                FullScreenButton(model: model)
                if squeeze < 2 {
                    Button(EditorShortcut.marker.title, systemImage: "bookmark") { model.toggleMarker() }
                        .chromeButton().clickable().tooltip(EditorShortcut.marker.title, shortcut: EditorShortcut.marker.label)
                    if model.info?.hasCamera == true, model.info?.kind != .camera {
                        toggleButton("Miniaturas da câmera", "video", on: model.showsCameraStrip) { model.showsCameraStrip.toggle() }
                            .clickable().tooltip("Miniaturas da câmera")
                    }
                }
                TimelineMenu(model: model)
                // Ímã e prévia são modos da linha do tempo, não ações de edição: ficam com o zoom dela.
                if squeeze < 4 {
                    separator
                    // O catálogo de ícones da Apple não tem ímã: a ferradura é desenhada aqui.
                    Button { model.snapping.toggle() } label: {
                        Label { Text("Ímã") } icon: { MagnetIcon() }
                    }
                    .chromeButton(active: model.snapping)
                    .accessibilityAddTraits(model.snapping ? .isSelected : [])
                    .clickable()
                    .tooltip(model.snapping ? "Ímã ligado" : "Ímã desligado", shortcut: EditorShortcut.snapping.label)
                    Button("Prévia ao passar o mouse", systemImage: "arrow.left.and.line.vertical.and.arrow.right") { model.skimming.toggle() }
                        .chromeButton(active: model.skimming)
                        .accessibilityAddTraits(model.skimming ? .isSelected : [])
                        .clickable()
                        .tooltip(model.skimming ? "Prévia ao passar o mouse ligada" : "Prévia ao passar o mouse desligada", shortcut: EditorShortcut.skimming.label)
                }
                if squeeze < 3 {
                    if squeeze < 2 {
                        Slider(value: Binding(get: { zoomPosition }, set: { model.setTimelineZoom(zoom(at: $0)) }), in: 0...1)
                            .controlSize(.mini)
                            .frame(width: 84)
                            .padding(.horizontal, 2)
                            .disabled(model.timelineMaxZoom <= 1)
                            .grabbable()
                            .tooltip("Zoom da linha do tempo", shortcut: String(localized: "⌘ + roda"))
                    }
                    Button("Ajustar à janela", systemImage: "arrow.left.and.right.square") { model.setTimelineZoom(1) }
                        .chromeButton()
                        .disabled(model.timelineZoom <= 1)
                        .clickable()
                        .tooltip(EditorShortcut.fitTimeline.title, shortcut: EditorShortcut.fitTimeline.label)
                }
            }
        }
    }

    private var separator: some View {
        Rectangle()
            .fill(Design.Surface.divider)
            .frame(width: 1, height: 16)
            .padding(.horizontal, 6)
    }

    // A régua do zoom é logarítmica: cada pedaço dela multiplica o zoom pelo mesmo tanto.
    private var zoomPosition: Double {
        model.timelineMaxZoom > 1 ? log(model.timelineZoom) / log(model.timelineMaxZoom) : 0
    }

    private func zoom(at position: Double) -> Double { pow(max(model.timelineMaxZoom, 1), position) }
}

struct UndoButtons: View {
    let model: EditorModel

    var body: some View {
        HStack(spacing: 2) {
            Button("Desfazer", systemImage: "arrow.uturn.backward") { model.undo() }
                .chromeButton()
                .disabled(!model.canUndo)  // depois do estilo: antes, ele não via o desativado e desenhava aceso
                .clickable()
                .tooltip(model.undoTitle, shortcut: EditorShortcut.undo.label)
            Button("Refazer", systemImage: "arrow.uturn.forward") { model.redo() }
                .chromeButton()
                .disabled(!model.canRedo)
                .clickable()
                .tooltip(model.redoTitle, shortcut: EditorShortcut.redo.label)
        }
        .labelStyle(.iconOnly)
    }
}

/// Botão que liga e desliga: aceso em pílula quando ligado.
@MainActor func toggleButton(_ title: LocalizedStringResource, _ symbol: String, on: Bool, action: @escaping () -> Void) -> some View {
    Button(title, systemImage: symbol, action: action)
        .chromeButton(active: on)
        .accessibilityAddTraits(on ? .isSelected : [])
}

/// Lê o relógio (décimos); fica separado para só ele redesenhar.
struct TimeLabel: View {
    let clock: PlayheadClock
    let duration: Double
    var chip = true  // com fundo rebaixado, como na barra de reprodução

    var body: some View {
        HStack(spacing: 3) {
            Text(formatTime(clock.skim ?? Double(clock.tenths) / 10)).foregroundStyle(.primary)
            Text("/ \(formatTime(duration))").foregroundStyle(.secondary)
        }
        .font(.caption.weight(.medium).monospacedDigit())
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(chip ? Design.Surface.well : .clear, in: Design.shape(Design.Radius.clip))
        .accessibilityElement(children: .combine)
    }
}

/// Esquerda, centro e direita: o centro fica no meio da barra enquanto os lados deixam; faltando largura ele sai do
/// meio em vez de se sobrepor a um lado. A barra só "cabe" quando os três cabem lado a lado.
private struct CenteredBar: Layout {
    private static let gap = 8.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let needed = sizes.reduce(0) { $0 + $1.width } + 2 * Self.gap
        return CGSize(width: max(proposal.width ?? 0, needed), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let middle = min(max(bounds.midX, bounds.minX + sizes[0].width + Self.gap + sizes[1].width / 2),
                         bounds.maxX - sizes[2].width - Self.gap - sizes[1].width / 2)
        for (index, x, anchor) in [(0, bounds.minX, UnitPoint.leading), (1, middle, .center), (2, bounds.maxX, .trailing)] {
            subviews[index].place(at: CGPoint(x: x, y: bounds.midY), anchor: anchor, proposal: ProposedViewSize(sizes[index]))
        }
    }
}

/// Adicionar zoom: o ícone do Zoom (o da aba e da faixa), com um "+" fora da lente. Um bloco com uma lupa de 7 pt dentro não
/// se lia; a lupa com "+" sozinha se lia como ampliar a linha do tempo.
private struct AddZoomIcon: View {
    var body: some View {
        Image(systemName: InspectorGroup.zoom.symbol)
            .font(.system(size: 12, weight: .regular))
            .frame(width: 17, height: 17, alignment: .bottomLeading)
            .overlay(alignment: .topTrailing) {
                Image(systemName: "plus").font(.system(size: 7.5, weight: .heavy)).offset(x: 1.5, y: -1.5)
            }
            .accessibilityHidden(true)
    }
}

private struct SplitButton: View {
    let model: EditorModel

    var body: some View {
        let title = model.splitTarget.title
        Button(title, systemImage: "scissors") { model.splitAtPlayhead() }
            .chromeButton()
            .clickable()
            .tooltip(title, shortcut: EditorShortcut.split.label)
    }
}

private struct TrimButton: View {
    let model: EditorModel
    let action: EditorShortcut
    @FocusState private var focused: Bool
    @State private var hovering = false

    var body: some View {
        let before = action == .trimStart
        Button {
            model.previewTrim = nil
            model.trimAtPlayhead(keepAfter: before)
        } label: {
            Label { Text(action.title) } icon: { TrimIcon().scaleEffect(x: before ? 1 : -1) }
        }
        .chromeButton()
        .focused($focused)
        .clickable()
        .tooltip(action.title, shortcut: action.label)
        .onHover { hovering = $0 }
        .onChange(of: hovering || focused) { _, active in
            if active { model.previewTrim = action } else { clear() }
        }
        .onDisappear { clear() }
    }

    private func clear() {
        if model.previewTrim == action { model.previewTrim = nil }
    }
}

/// O × indica o lado que sai. O botão de apagar depois usa o mesmo desenho espelhado.
private struct TrimIcon: View {
    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let left = (size.width - s) / 2, top = (size.height - s) / 2, mid = left + s / 2, line = s * 0.1
            var needle = Path()
            needle.move(to: CGPoint(x: mid, y: top + s * 0.1))
            needle.addLine(to: CGPoint(x: mid, y: top + s))
            var head = Path()
            head.move(to: CGPoint(x: mid - s * 0.17, y: top))
            head.addLine(to: CGPoint(x: mid + s * 0.17, y: top))
            head.addLine(to: CGPoint(x: mid, y: top + s * 0.2))
            head.closeSubpath()
            // Um único preenchimento evita que a cor semitransparente se acumule na junção da agulha.
            var icon = head.union(needle.strokedPath(StrokeStyle(lineWidth: line, lineCap: .round)))
            let kept = CGRect(x: mid + s * 0.1, y: top + s * 0.3, width: s * 0.4, height: s * 0.6)
            icon.addRoundedRect(in: kept, cornerSize: CGSize(width: s * 0.08, height: s * 0.08))
            let c = CGPoint(x: left + kept.width / 2, y: kept.midY), r = s * 0.17
            var cross = Path()
            cross.move(to: CGPoint(x: c.x - r, y: c.y - r))
            cross.addLine(to: CGPoint(x: c.x + r, y: c.y + r))
            cross.move(to: CGPoint(x: c.x + r, y: c.y - r))
            cross.addLine(to: CGPoint(x: c.x - r, y: c.y + r))
            icon.addPath(cross.strokedPath(StrokeStyle(lineWidth: s * 0.12, lineCap: .round)))
            context.fill(icon, with: .foreground)
        }
        .frame(width: 17, height: 17)
        .accessibilityHidden(true)
    }
}

/// Ímã em ferradura, no tamanho e na cor dos ícones do sistema ao lado: a curva embaixo, as duas pontas em cima,
/// separadas do corpo por um traço, como no 🧲.
private struct MagnetIcon: View {
    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let line = s * 0.2, inset = s * 0.18 + line / 2
            let left = (size.width - s) / 2 + inset, right = (size.width + s) / 2 - inset
            let top = (size.height - s) / 2 + s * 0.12, radius = (right - left) / 2
            let bottom = (size.height + s) / 2 - s * 0.1 - line / 2 - radius
            var horseshoe = Path()
            horseshoe.move(to: CGPoint(x: left, y: top))
            horseshoe.addLine(to: CGPoint(x: left, y: bottom))
            horseshoe.addArc(center: CGPoint(x: (left + right) / 2, y: bottom), radius: radius,
                             startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
            horseshoe.addLine(to: CGPoint(x: right, y: top))
            context.stroke(horseshoe, with: .foreground, lineWidth: line)
            // O traço que separa as pontas do corpo.
            let cut = top + s * 0.24
            context.blendMode = .clear
            context.fill(Path(CGRect(x: left - line, y: cut, width: right - left + 2 * line, height: max(1, s * 0.07))), with: .color(.black))
        }
        .frame(width: 17, height: 17)
        .accessibilityHidden(true)
    }
}
