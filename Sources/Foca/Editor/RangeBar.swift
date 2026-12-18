import SwiftUI

struct TimelineTools: View {
    let model: EditorModel

    var body: some View {
        toggleButton(EditorShortcut.pointer.title, "cursorarrow", on: !model.rangeTool) {
            model.chooseTool(range: false)
        }
        .labelStyle(.iconOnly).clickable().tooltip(EditorShortcut.pointer.title, shortcut: EditorShortcut.pointer.label)
        toggleButton(EditorShortcut.rangeTool.title, "timeline.selection", on: model.rangeTool) {
            model.chooseTool(range: true)
        }
        .labelStyle(.iconOnly).clickable().tooltip(EditorShortcut.rangeTool.title, shortcut: EditorShortcut.rangeTool.label)
    }
}

struct TimelineMenu: View {
    let model: EditorModel
    @State private var history = false

    var body: some View {
        Menu {
            Button(EditorShortcut.zoomToSelection.title, systemImage: "plus.magnifyingglass") { model.timelineFocus = model.focusSpan }
                .disabled(model.focusSpan == nil)
            Button(EditorShortcut.marker.title, systemImage: "bookmark") { model.toggleMarker() }
            if !model.edits.markers.isEmpty {
                Menu("Marcadores") {
                    // Com nome, ele vem na frente; o tempo fica: dois marcadores podem ter o mesmo nome.
                    ForEach(model.edits.markerPositions(model.info?.marks ?? []), id: \.t) { mark in
                        Button(mark.text.map { "\($0) · \(formatTime(mark.t))" } ?? formatTime(mark.t)) { model.seek(to: mark.t) }
                    }
                }
            }
            if model.info?.hasCamera == true, model.info?.kind != .camera {
                Toggle("Miniaturas da câmera", isOn: Binding(get: { model.showsCameraStrip }, set: { model.showsCameraStrip = $0 }))
            }
            Button("Histórico de edições", systemImage: "clock.arrow.circlepath") { history = true }
            Button(EditorShortcut.shortcuts.title, systemImage: "keyboard") { model.showingShortcuts = true }
        } label: { Image(systemName: "ellipsis.circle").frame(width: 28, height: 28) }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .accessibilityLabel("Linha do tempo").clickable().tooltip("Linha do tempo")
        .popover(isPresented: $history) { EditHistory(model: model) }
    }
}

struct RangeBar: View {
    let model: EditorModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            actions.labelStyle(.titleAndIcon)
            actions.labelStyle(.iconOnly)
        }
        .lineLimit(1)
        .font(.callout.weight(.medium))
        .padding(.horizontal, 10)
        .frame(height: 38)
    }

    private var actions: some View {
        HStack(spacing: 4) {
            UndoButtons(model: model)
            Divider().frame(height: 16).padding(.horizontal, 3)
            TimelineTools(model: model)
            let total = TimeRange.durationLabel(model.ranges.reduce(0) { $0 + $1.duration })
            if model.ranges.count > 1 {
                Text("\(model.ranges.count) intervalos · \(total)").monospacedDigit()
            } else {
                Text(total).monospacedDigit()
            }
            Button(EditorShortcut.zoomToSelection.title, systemImage: "plus.magnifyingglass") { model.timelineFocus = model.focusSpan }
                .labelStyle(.iconOnly).chromeButton().clickable()
                .tooltip(EditorShortcut.zoomToSelection.title, shortcut: EditorShortcut.zoomToSelection.label)
            Spacer(minLength: 0)
            Button(model.clock.isPlaying ? LocalizedStringResource("Pausar") : "Reproduzir", systemImage: model.clock.isPlaying ? "pause.fill" : "play.fill") {
                if model.clock.isPlaying { model.togglePlay() } else { model.playRange() }
            }
            .chromeButton().clickable()
            .accessibilityLabel(model.clock.isPlaying ? Text("Pausar") : Text("Tocar o intervalo"))
            .tooltip(model.clock.isPlaying ? "Pausar" : EditorShortcut.playRange.title, shortcut: model.clock.isPlaying ? EditorShortcut.playPause.label : EditorShortcut.playRange.label)
            RateButton(model: model)
            Button("Prévia do corte", systemImage: "play.rectangle") { model.previewCut() }
                .chromeButton().clickable().tooltip(EditorShortcut.previewCut.title, shortcut: EditorShortcut.previewCut.label)
            Divider().frame(height: 16).padding(.horizontal, 3)
            if model.info?.hasCamera == true, model.info?.kind != .camera {
                sourceButton(.camera, symbol: "video")
            }
            if model.info?.hasMicrophone == true {
                sourceButton(.microphone, symbol: "mic")
            }
            Button(model.ranges.count > 1 ? LocalizedStringResource("Apagar seleção") : "Apagar trecho", systemImage: "trash") { model.deleteSelection() }
                .clickable().tooltip("Apagar intervalo", shortcut: EditorShortcut.delete.label)
            Menu {
                RangeSourceActions(model: model)
                if model.info?.hasCamera == true, model.info?.kind != .camera {
                    Toggle("Miniaturas da câmera", isOn: Binding(get: { model.showsCameraStrip }, set: { model.showsCameraStrip = $0 }))
                }
                Divider()
                Button("Manter só a seleção") { model.keepRange() }
                if model.ranges.count == 1 {
                    Menu("Velocidade do intervalo") {
                        ForEach(TimeRange.speeds, id: \.self) { speed in Button(formatSpeed(speed)) { model.setRangeSpeed(speed) } }
                    }
                    Button("Zoom no intervalo") { model.zoomRange() }
                }
            } label: { Image(systemName: "ellipsis.circle").frame(width: 28, height: 28) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .clickable().accessibilityLabel("Ações do intervalo").tooltip("Ações do intervalo")
            Spacer(minLength: 0)
            Button("Limpar intervalo", systemImage: "xmark") { model.chooseTool(range: false) }
                .labelStyle(.iconOnly).chromeButton().clickable().tooltip("Limpar intervalo", shortcut: "esc")
        }
    }

    private func sourceButton(_ source: Edits.Source, symbol: String) -> some View {
        let off = model.sourceIsOff(source)
        let title = source.actionTitle(on: off)
        return Button { model.changeSource(source, on: off) } label: {
            Label(title, systemImage: off ? symbol : symbol + ".slash").padding(.horizontal, 5)
        }
        .chromeButton(active: off).clickable().tooltip(title)
    }
}

struct RangeSourceActions: View {
    let model: EditorModel

    var body: some View {
        ForEach(model.availableSources, id: \.self) { source in
            let on = model.sourceIsOff(source)
            Button(source.actionTitle(on: on)) { model.changeSource(source, on: on) }
        }
        Button("Desfocar área…") { model.startBlur() }
        if model.edits.hasBlur(inEdited: model.ranges) {
            Button("Remover desfoques da seleção") { model.applyBlur(nil) }
        }
    }
}

private struct EditHistory: View {
    let model: EditorModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Histórico de edições").font(.headline)
            Text("Escolha uma edição para voltar ao momento anterior a ela. ⌘Z desfaz.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if model.history.isEmpty {
                Text("Nenhuma edição nesta sessão.").foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(model.history.enumerated().reversed()), id: \.offset) { i, step in
                            Button {
                                model.change(named: "Restaurar edição") { $0 = step.before }
                                dismiss()
                            } label: {
                                HStack {
                                    Text(verbatim: "\(i + 1)").monospacedDigit().foregroundStyle(.secondary)
                                    Text(verbatim: step.name)
                                    Spacer()
                                    Image(systemName: "arrow.uturn.backward")
                                }
                                .padding(7).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).clickable().disabled(step.before == model.edits)
                        }
                    }
                }
                .softScrollEdge()
                .frame(height: min(CGFloat(model.history.count) * 36, 300))
            }
        }
        .padding(14).frame(width: 300)
    }
}
