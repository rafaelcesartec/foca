import SwiftUI

/// Comandos do editor no menu Vídeo: tudo que tem botão também tem item de menu e atalho.
struct EditorCommands: Commands {
    @FocusedValue(\.editor) private var editor
    @AppStorage("editor.showInspector") private var showInspector = true
    @AppStorage(EditorTimeline.thumbnailsKey) private var showsThumbnails = true
    @FocusedValue(\.typing) private var typing  // digitando num campo: as teclas soltas vão para ele, não para o vídeo

    /// Tecla segurada repete o atalho do menu: tocar, pausar e acelerar valem uma vez por aperto. Só o teclado tem
    /// `isARepeat`: lê-lo num evento de mouse (clique no item) lança exceção.
    private var heldKey: Bool { NSApp.currentEvent.map { $0.type == .keyDown && $0.isARepeat } == true }

    var body: some Commands {
        CommandMenu("Vídeo") {
            // Só fazem sentido com um editor aberto.
            Group {
                Button(editor?.clock.isPlaying == true ? LocalizedStringResource("Pausar") : "Reproduzir") { if !heldKey { editor?.togglePlay() } }
                    .shortcut(.playPause, typing: typing)
                Button(EditorShortcut.previousFrame.title) { editor.map { $0.step(by: -$0.frameDuration) } }
                    .shortcut(.previousFrame, typing: typing)
                Button(EditorShortcut.nextFrame.title) { editor.map { $0.step(by: $0.frameDuration) } }
                    .shortcut(.nextFrame, typing: typing)
                Button(EditorShortcut.back.title) { editor?.step(by: -1) }
                    .shortcut(.back, typing: typing)
                Button(EditorShortcut.forward.title) { editor?.step(by: 1) }
                    .shortcut(.forward, typing: typing)
                Button(EditorShortcut.start.title) { editor?.seek(to: 0) }
                    .shortcut(.start, typing: typing)
                Button(EditorShortcut.end.title) { editor.map { $0.seek(to: $0.duration) } }
                    .shortcut(.end, typing: typing)
                Button(EditorShortcut.previousEdit.title) { editor?.seekToEdit(forward: false) }
                    .shortcut(.previousEdit, typing: typing)
                Button(EditorShortcut.nextEdit.title) { editor?.seekToEdit(forward: true) }
                    .shortcut(.nextEdit, typing: typing)
                Button(EditorShortcut.previousMarker.title) { editor?.seekToMarker(forward: false) }
                    .shortcut(.previousMarker, typing: typing)
                Button(EditorShortcut.nextMarker.title) { editor?.seekToMarker(forward: true) }
                    .shortcut(.nextMarker, typing: typing)
                Divider()
                // J, K e L como nos editores profissionais: apertar de novo acelera.
                Button(EditorShortcut.reverse.title) { if !heldKey { editor?.shuttle(-1) } }
                    .shortcut(.reverse, typing: typing)
                Button(EditorShortcut.stop.title) { editor?.shuttle(0) }
                    .shortcut(.stop, typing: typing)
                Button(EditorShortcut.play.title) { if !heldKey { editor?.shuttle(1) } }
                    .shortcut(.play, typing: typing)
                Toggle(EditorShortcut.loop.title, isOn: Binding(get: { editor?.loops ?? false }, set: { editor?.loops = $0 }))
                    .shortcut(.loop, typing: typing)
                Divider()
                Button(EditorShortcut.zoomIn.title) { editor.map { $0.setTimelineZoom($0.timelineZoom * 1.5) } }
                    .shortcut(.zoomIn, typing: typing)
                Button(EditorShortcut.zoomOut.title) { editor.map { $0.setTimelineZoom($0.timelineZoom / 1.5) } }
                    .shortcut(.zoomOut, typing: typing)
                Button(EditorShortcut.fitTimeline.title) { editor?.setTimelineZoom(1) }
                    .shortcut(.fitTimeline, typing: typing)
                Button(EditorShortcut.zoomToSelection.title) { editor.map { $0.timelineFocus = $0.focusSpan } }
                    .shortcut(.zoomToSelection, typing: typing)
                    .disabled(editor?.focusSpan == nil)
                Toggle("Miniaturas na linha do tempo", isOn: $showsThumbnails)
                Toggle(EditorShortcut.snapping.title, isOn: Binding(get: { editor?.snapping ?? true }, set: { editor?.snapping = $0 }))
                    .shortcut(.snapping, typing: typing)
                Toggle(EditorShortcut.skimming.title, isOn: Binding(get: { editor?.skimming ?? true }, set: { editor?.skimming = $0 }))
                    .shortcut(.skimming, typing: typing)
                Divider()
                Button(EditorShortcut.itemOptions.title) {
                    // Um campo sem a marca `typing` não desliga o atalho: o Return volta para ele.
                    if let text = NSApp.keyWindow?.firstResponder as? NSTextView, text.isEditable { text.doCommand(by: #selector(NSResponder.insertNewline(_:))) }
                    else { editor?.openSelectedOptions() }
                }
                    .shortcut(.itemOptions, typing: typing)
                    .disabled(editor?.selected.isEmpty != false)
                SplitCommand(model: editor, typing: typing)
                Button(EditorShortcut.trimStart.title) { editor?.trimAtPlayhead(keepAfter: true) }
                    .shortcut(.trimStart, typing: typing)
                Button(EditorShortcut.trimEnd.title) { editor?.trimAtPlayhead(keepAfter: false) }
                    .shortcut(.trimEnd, typing: typing)
                Button(EditorShortcut.duplicateClip.title) { editor?.duplicateSelection() }
                    .shortcut(.duplicateClip, typing: typing)
                NudgeCommands(model: editor, typing: typing)
                RangeCommands(model: editor, typing: typing).disabled(editor?.gifWindow != nil)
                ClipSpeedMenu(model: editor)
                VideoSpeedMenu(model: editor)
                TransitionMenu(model: editor)
                Button(EditorShortcut.toggleSource.title) { editor?.toggleSelectedSources() }
                    .shortcut(.toggleSource, typing: typing)
                    .disabled(editor?.selected.isEmpty != false)
                Button(EditorShortcut.addZoom.title) { editor?.addZoomAtPlayhead() }
                    .shortcut(.addZoom, typing: typing)
                ChosenItemCommands(model: editor)
                TrackCommands(model: editor)
                Button("Importar apresentador…") { editor?.importingPresenter = true }
                    .disabled(editor?.info == nil || editor?.info?.kind == .camera)
                Button(EditorShortcut.importAudio.title) { editor?.chooseMedia(.audio) }
                    .shortcut(.importAudio, typing: typing)
                // ⌫ é a tecla "delete" do Mac; ⌘⌫ (como no Finder) e ⌦ também apagam (atalhos na janela do editor).
                Button(EditorShortcut.delete.title) { editor?.deleteSelection() }
                    .shortcut(.delete, typing: typing)
                    .disabled(editor.map { $0.selected.isEmpty && !$0.hasRange } ?? true)
                Divider()
                Button(editor?.videoOnly == true ? LocalizedStringResource("Sair da tela cheia do vídeo") : EditorShortcut.fullScreen.title) { editor.map(toggleVideoOnly) }
                    .shortcut(.fullScreen, typing: typing)
                Button(EditorShortcut.copyFrame.title) { editor?.copyFrame() }
                    .shortcut(.copyFrame, typing: typing)
                Divider()
                Button(EditorShortcut.export.title) { editor?.exporting = true }
                    .shortcut(.export, typing: typing)
            }
            .disabled(editor == nil)
        }
        CommandGroup(after: .sidebar) {
            Button(showInspector ? LocalizedStringResource("Ocultar inspetor") : "Mostrar inspetor") { showInspector.toggle() }
                .shortcut(.inspector, typing: typing)
                .disabled(editor == nil)
            Button("Restaurar layout do editor") { EditorContent.restoreLayout() }
                .disabled(editor == nil)
        }
        CommandGroup(after: .help) {
            Button(EditorShortcut.shortcuts.title) { editor?.showingShortcuts = true }
                .shortcut(.shortcuts, typing: typing)
                .disabled(editor == nil)
        }
    }
}

/// Com uma frase selecionada, só este comando acompanha a agulha.
private struct SplitCommand: View {
    let model: EditorModel?
    let typing: Bool?

    var body: some View {
        Button(model?.splitTarget.title ?? EditorShortcut.split.title) { model?.splitAtPlayhead() }
            .shortcut(.split, typing: typing)
    }
}

/// Velocidade dos trechos escolhidos, com a marca na do primeiro. À parte, como as outras peças que leem as edições: só
/// ela se refaz a cada mudança, e não o menu Vídeo inteiro.
private struct ClipSpeedMenu: View {
    let model: EditorModel?

    var body: some View {
        let clips = model?.selectedClips ?? []
        Menu("Velocidade do trecho") {
            ForEach(TimeRange.speeds, id: \.self) { speed in
                Toggle(formatSpeed(speed), isOn: Binding(get: { clips.first.flatMap { model?.edits.keep[safe: $0]?.speed } == speed },
                                                         set: { _ in model?.setSpeed(speed, clips: clips) }))
            }
        }
        .disabled(clips.isEmpty)
    }
}

/// Velocidade do vídeo todo; o trecho com velocidade própria fica com a dele, até o último item igualar todos.
private struct VideoSpeedMenu: View {
    let model: EditorModel?

    var body: some View {
        Menu("Velocidade do vídeo") {
            ForEach(TimeRange.speeds, id: \.self) { speed in
                Toggle(formatSpeed(speed), isOn: Binding(get: { model?.edits.speed == speed },
                                                         set: { _ in model?.change(named: "Velocidade") { $0.setSpeed(speed) } }))
            }
            if let others = model?.edits.speedExceptions, others > 0 {
                Divider()
                Button("Todos os trechos nesta velocidade") { model?.change(named: "Velocidade") { $0.applySpeed() } }
            }
        }
    }
}

/// A transição nas emendas antes e depois do trecho escolhido, como no botão direito dele.
private struct TransitionMenu: View {
    let model: EditorModel?

    var body: some View {
        let edits = model?.edits
        let clip = model.flatMap { $0.selectedClips.count == 1 ? $0.selectedClips.first : nil }
        let sides: [(title: LocalizedStringResource, clip: Int)] = clip.map { i in [(LocalizedStringResource("Antes"), i), (LocalizedStringResource("Depois"), i + 1)] } ?? []
        let seams = sides.filter { edits?.startsAtSeam($0.clip) == true }
        Menu("Transição") {
            ForEach(seams, id: \.clip) { side in
                Section(header: Text(side.title)) {
                    ForEach(TimeRange.Transition.allCases, id: \.self) { transition in
                        Toggle(isOn: Binding(get: { edits?.keep[safe: side.clip]?.transition == transition },
                                             set: { _ in model?.setTransition(transition, clip: side.clip) })) { Text(transition.title) }
                    }
                }
            }
        }
        .disabled(seams.isEmpty)
    }
}

/// Marcar e limpar o intervalo. À parte: só ela se refaz quando o intervalo aparece ou some.
private struct RangeCommands: View {
    let model: EditorModel?
    let typing: Bool?

    var body: some View {
        Group {
            Button(EditorShortcut.pointer.title) { model?.chooseTool(range: false) }.shortcut(.pointer, typing: typing)
            Button(EditorShortcut.rangeTool.title) { model?.chooseTool(range: true) }.shortcut(.rangeTool, typing: typing)
            Button(EditorShortcut.marker.title) { model?.toggleMarker() }.shortcut(.marker, typing: typing)
            Button(EditorShortcut.markerName.title) { model?.nameMarkerAtPlayhead() }.shortcut(.markerName, typing: typing)
            if let model, model.info?.hasCamera == true, model.info?.kind != .camera {
                Toggle("Miniaturas da câmera", isOn: Binding(get: { model.showsCameraStrip }, set: { model.showsCameraStrip = $0 }))
            }
        }
        Button(EditorShortcut.markIn.title) { model?.markRangeStart() }
            .shortcut(.markIn, typing: typing)
        Button(EditorShortcut.markOut.title) { model?.markRangeEnd() }
            .shortcut(.markOut, typing: typing)
        Button(EditorShortcut.markClip.title) { model?.markClipRange() }
            .shortcut(.markClip, typing: typing)
        Button("Limpar intervalo") { model?.chooseTool(range: false) }
            .disabled(model?.canExitRange != true)
        Button(EditorShortcut.playRange.title) { model?.playRange() }
            .shortcut(.playRange, typing: typing)
            .disabled(model?.hasRange != true)
        // As ações da barrinha do intervalo e do botão direito nele.
        Group {
            Button(EditorShortcut.previewCut.title) { model?.previewCut() }.shortcut(.previewCut, typing: typing)
            Button("Apagar intervalo") { model?.deleteSelection() }
            Button("Manter só a seleção") { model?.keepRange() }
            Menu("Velocidade do intervalo") {
                ForEach(TimeRange.speeds, id: \.self) { speed in Button(formatSpeed(speed)) { model?.setRangeSpeed(speed) } }
            }
            .disabled(model?.ranges.count != 1)
            Button("Zoom no intervalo") { model?.zoomRange() }.disabled(model?.ranges.count != 1)
            if let model { RangeSourceActions(model: model) }
        }
        .disabled(model?.hasRange != true)
    }
}

/// Empurrar zooms, frases e áudios escolhidos um quadro (com ⌥, dez). À parte: só ela se refaz com a seleção.
private struct NudgeCommands: View {
    let model: EditorModel?
    let typing: Bool?

    var body: some View {
        let shortcuts: [(EditorShortcut, Int)] = [(.nudgeBack, -1), (.nudgeForward, 1), (.nudgeBackMore, -10), (.nudgeForwardMore, 10)]
        ForEach(shortcuts, id: \.1) { shortcut, frames in
            Button(shortcut.title) { model?.nudgeSelection(frames: frames) }
                .shortcut(shortcut, typing: typing)
        }
        .disabled(model?.canCopy != true)
    }
}

/// O que o botão direito do zoom e da frase escolhidos oferece, também no menu.
private struct ChosenItemCommands: View {
    let model: EditorModel?

    var body: some View {
        let selected = model?.selected ?? []
        let zooms = selected.compactMap { if case .zoom(let i) = $0 { i } else { nil } }.sorted()
        let caption: Int? = if case .caption(let i)? = model?.selection { i } else { nil }
        Menu("Ampliação") {
            ForEach(ItemMenuEntry.scales, id: \.self) { scale in
                Toggle(formatSpeed(scale), isOn: Binding(
                    get: { zooms.first.flatMap { model?.edits.zoom[safe: $0]?.scale }.map { abs($0 - scale) < 0.001 } == true },
                    set: { _ in model?.change { edits in for z in zooms { edits.setZoomScale(scale, zoom: z) } } }))
            }
        }
        .disabled(zooms.isEmpty)
        Button("Escolher foco") { model?.pickingFocus = true }
            .disabled(zooms.count != 1 || selected.count != 1)
        Button("Juntar com a próxima") { if let caption { model?.joinCaption(caption) } }
            .disabled(caption.flatMap { model?.edits.captionJoinTarget($0) } == nil)
    }
}

/// O que as abas Zoom e Legenda do inspetor fazem, também no menu.
private struct TrackCommands: View {
    let model: EditorModel?

    var body: some View {
        Button("Gerar zooms de novo") { model?.regenerateZooms() }
        Button("Limpar zooms") { model?.clearZooms() }
            .disabled(model?.edits.zoom.isEmpty != false)
        Button("Corrigir texto…") { model?.editAllCaptions() }
            .disabled((model?.edits.captions?.lineCount ?? 0) == 0)
        Button("Cortar pelo texto…") { model?.openTextCut() }
            .disabled((model?.edits.captions?.lineCount ?? 0) == 0)
    }
}
