import AppKit
import SwiftUI

/// Os atalhos do editor num lugar só: o menu Vídeo, as dicas dos botões e a folha de atalhos (⌘/) leem daqui.
enum EditorShortcut: CaseIterable {
    case playPause, previousFrame, nextFrame, back, forward, start, homeKey, end, endKey, previousEdit, nextEdit, previousMarker, nextMarker
    case reverse, stop, play, loop
    case zoomIn, zoomOut, fitTimeline, zoomToSelection, snapping, skimming
    case undo, redo, itemOptions, split, trimStart, trimEnd, duplicateClip, toggleSource, addZoom, copyFrame, importAudio, delete, deleteCommand, deleteForward
    case deselect, selectAll
    case copy, cut, paste, nudgeBack, nudgeForward, nudgeBackMore, nudgeForwardMore, playRange
    case markIn, markOut, markClip, pointer, rangeTool, marker, markerName, previewCut
    case export, fullScreen, inspector, shortcuts

    enum Group: CaseIterable {
        case playback, timeline, editing, window

        var title: LocalizedStringResource {
            switch self {
            case .playback: "Reprodução"
            case .timeline: "Linha do tempo"
            case .editing: "Edição"
            case .window: "Janela"
            }
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .playPause: "Reproduzir ou pausar"
        case .previousFrame: "Quadro anterior"
        case .nextFrame: "Próximo quadro"
        case .back: "Voltar 1 segundo"
        case .forward: "Avançar 1 segundo"
        case .start, .homeKey: "Ir para o início"
        case .end, .endKey: "Ir para o fim"
        case .previousEdit: "Ponto de edição anterior"
        case .nextEdit: "Próximo ponto de edição"
        case .previousMarker: "Marcador anterior"
        case .nextMarker: "Próximo marcador"
        case .reverse: "Tocar para trás"
        case .stop: "Parar"
        case .play: "Tocar para frente"
        case .loop: "Repetir"
        case .zoomIn: "Ampliar linha do tempo"
        case .zoomOut: "Reduzir linha do tempo"
        case .fitTimeline: "Ajustar linha do tempo à janela"
        case .zoomToSelection: "Ampliar até a seleção"
        case .snapping: "Ímã"
        case .skimming: "Prévia ao passar o mouse"
        case .undo: "Desfazer"
        case .redo: "Refazer"
        case .itemOptions: "Opções do item…"
        case .split: "Dividir na agulha"
        case .trimStart: "Apagar antes da agulha"
        case .trimEnd: "Apagar depois da agulha"
        case .duplicateClip: "Duplicar"
        case .toggleSource: "Ligar ou desligar a tela no trecho"
        case .addZoom: "Adicionar zoom na agulha"
        case .copyFrame: "Copiar quadro"
        case .importAudio: "Importar áudio…"
        case .delete, .deleteCommand, .deleteForward: "Apagar seleção"
        case .deselect: "Tirar a seleção"
        case .selectAll: "Selecionar tudo"
        case .copy: "Copiar"
        case .cut: "Recortar"
        case .paste: "Colar"
        case .nudgeBack: "Empurrar 1 quadro para trás"
        case .nudgeForward: "Empurrar 1 quadro para a frente"
        case .nudgeBackMore: "Empurrar 10 quadros para trás"
        case .nudgeForwardMore: "Empurrar 10 quadros para a frente"
        case .playRange: "Tocar o intervalo"
        case .pointer: "Ponteiro"
        case .rangeTool: "Selecionar intervalo"
        case .marker: "Adicionar ou remover marcador"
        case .markerName: "Nome do marcador…"
        case .previewCut: "Prévia do corte"
        case .markIn: "Marcar começo do intervalo"
        case .markOut: "Marcar fim do intervalo"
        case .markClip: "Marcar o trecho"
        case .export: "Exportar…"
        case .fullScreen: "Tela cheia do vídeo"
        case .inspector: "Mostrar ou ocultar o inspetor"
        case .shortcuts: "Atalhos do editor"
        }
    }

    var label: String { Self.label(shortcut) }

    var group: Group {
        switch self {
        case .playPause, .previousFrame, .nextFrame, .back, .forward, .start, .homeKey, .end, .endKey, .previousEdit, .nextEdit,
             .previousMarker, .nextMarker, .reverse, .stop, .play, .loop, .playRange: .playback
        case .zoomIn, .zoomOut, .fitTimeline, .zoomToSelection, .snapping, .skimming: .timeline
        case .undo, .redo, .itemOptions, .split, .trimStart, .trimEnd, .duplicateClip, .toggleSource, .addZoom, .copyFrame, .importAudio, .delete, .deleteCommand,
             .deleteForward, .deselect, .selectAll: .editing
        case .pointer, .rangeTool, .marker, .markerName, .previewCut, .markIn, .markOut, .markClip, .copy, .cut, .paste, .nudgeBack, .nudgeForward, .nudgeBackMore, .nudgeForwardMore: .editing
        case .export, .fullScreen, .inspector, .shortcuts: .window
        }
    }

    var shortcut: KeyboardShortcut {
        switch self {
        case .playPause: KeyboardShortcut(.space, modifiers: [])
        case .previousFrame: KeyboardShortcut(.leftArrow, modifiers: [])
        case .nextFrame: KeyboardShortcut(.rightArrow, modifiers: [])
        case .back: KeyboardShortcut(.leftArrow, modifiers: .shift)
        case .forward: KeyboardShortcut(.rightArrow, modifiers: .shift)
        case .start: KeyboardShortcut(.leftArrow, modifiers: .command)
        case .end: KeyboardShortcut(.rightArrow, modifiers: .command)
        case .homeKey: KeyboardShortcut(.home, modifiers: [])
        case .endKey: KeyboardShortcut(.end, modifiers: [])
        case .previousEdit: KeyboardShortcut(.upArrow, modifiers: [])
        case .nextEdit: KeyboardShortcut(.downArrow, modifiers: [])
        case .previousMarker: KeyboardShortcut(.upArrow, modifiers: .shift)  // ⇧↑ e ⇧↓, como no DaVinci Resolve
        case .nextMarker: KeyboardShortcut(.downArrow, modifiers: .shift)
        case .reverse: KeyboardShortcut("j", modifiers: [])
        case .stop: KeyboardShortcut("k", modifiers: [])
        case .play: KeyboardShortcut("l", modifiers: [])
        case .loop: KeyboardShortcut("l", modifiers: .command)
        case .zoomIn: KeyboardShortcut("=", modifiers: .command)
        case .zoomOut: KeyboardShortcut("-", modifiers: .command)
        case .fitTimeline: KeyboardShortcut("z", modifiers: .shift)
        case .zoomToSelection: KeyboardShortcut("z", modifiers: [.option, .shift])
        case .snapping: KeyboardShortcut("n", modifiers: [])
        case .skimming: KeyboardShortcut("s", modifiers: [])
        case .undo: KeyboardShortcut("z", modifiers: .command)
        case .redo: KeyboardShortcut("z", modifiers: [.command, .shift])
        case .itemOptions: KeyboardShortcut(.return, modifiers: [])
        case .split: KeyboardShortcut("b", modifiers: .command)
        case .trimStart: KeyboardShortcut("q", modifiers: [])
        case .trimEnd: KeyboardShortcut("w", modifiers: [])
        case .duplicateClip: KeyboardShortcut("d", modifiers: .command)
        case .toggleSource: KeyboardShortcut("v", modifiers: [])
        case .addZoom: KeyboardShortcut("z", modifiers: [.command, .option])
        case .copyFrame: KeyboardShortcut("c", modifiers: [.command, .option])
        case .importAudio: KeyboardShortcut("i", modifiers: [.command, .shift])
        case .delete: KeyboardShortcut(.delete, modifiers: [])
        case .deleteCommand: KeyboardShortcut(.delete, modifiers: .command)
        case .deleteForward: KeyboardShortcut(.deleteForward, modifiers: [])
        case .deselect: KeyboardShortcut(.escape, modifiers: [])
        case .selectAll: KeyboardShortcut("a", modifiers: .command)
        case .copy: KeyboardShortcut("c", modifiers: .command)
        case .cut: KeyboardShortcut("x", modifiers: .command)
        case .paste: KeyboardShortcut("v", modifiers: .command)
        case .nudgeBack: KeyboardShortcut(",", modifiers: [])
        case .nudgeForward: KeyboardShortcut(".", modifiers: [])
        case .nudgeBackMore: KeyboardShortcut(",", modifiers: .option)  // ⇧, chega como "<" e depende do teclado
        case .nudgeForwardMore: KeyboardShortcut(".", modifiers: .option)
        case .playRange: KeyboardShortcut("/", modifiers: [])
        case .pointer: KeyboardShortcut("a", modifiers: [])
        case .rangeTool: KeyboardShortcut("r", modifiers: [])
        case .marker: KeyboardShortcut("m", modifiers: [])
        case .markerName: KeyboardShortcut("m", modifiers: .shift)
        case .previewCut: KeyboardShortcut("k", modifiers: .shift)
        case .markIn: KeyboardShortcut("i", modifiers: [])
        case .markOut: KeyboardShortcut("o", modifiers: [])
        case .markClip: KeyboardShortcut("x", modifiers: [])
        case .export: KeyboardShortcut("e", modifiers: .command)
        case .fullScreen: KeyboardShortcut("f", modifiers: [.command, .shift])
        case .inspector: KeyboardShortcut("i", modifiers: [.control, .command])
        case .shortcuts: KeyboardShortcut("/", modifiers: .command)
        }
    }

    /// A tecla também serve para escrever ou andar no texto: digitando num campo, o atalho fica desligado para a
    /// tecla ir para o campo (espaço, letras, setas, apagar).
    var conflictsWithTyping: Bool { Self.conflictsWithTyping(shortcut) }

    static func conflictsWithTyping(_ shortcut: KeyboardShortcut) -> Bool {
        let textKeys = [KeyEquivalent.leftArrow, .rightArrow, .upArrow, .downArrow, .delete, .deleteForward].map(\.character)
        // ⌥ + letra também escreve (⌥⇧Z dá "¸").
        return shortcut.modifiers.subtracting([.shift, .option]).isEmpty || textKeys.contains(shortcut.key.character)
            || shortcut == KeyboardShortcut("a", modifiers: .command)  // ⌘A no campo é o Selecionar Tudo do texto
    }

    /// "⇧⌘Z", "Espaço", "←".
    static func label(_ shortcut: KeyboardShortcut) -> String {
        let modifiers: [(EventModifiers, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        let names: [Character: String] = [
            KeyEquivalent.space.character: String(localized: "Espaço"), KeyEquivalent.leftArrow.character: "←",
            KeyEquivalent.rightArrow.character: "→", KeyEquivalent.upArrow.character: "↑",
            KeyEquivalent.downArrow.character: "↓", KeyEquivalent.delete.character: "⌫",
            KeyEquivalent.deleteForward.character: "⌦", KeyEquivalent.escape.character: "Esc",
            KeyEquivalent.home.character: "↖", KeyEquivalent.end.character: "↘", KeyEquivalent.return.character: "↩",
        ]
        let key = shortcut.key.character
        return modifiers.filter { shortcut.modifiers.contains($0.0) }.map(\.1).joined() + (names[key] ?? String(key).uppercased())
    }
}

/// Campo de texto num popover (a caixa do agente, a frase da legenda, as buscas): o popover é outra janela, e o
/// `focusedValue(\.typing)` de lá não chega aos menus. Sem isto, as setas, o espaço e o ⌫ iriam para o vídeo.
enum PopoverTyping {
    /// Uma vez, ao abrir o app: entrega ao campo, antes dos atalhos do menu, as teclas que servem para escrever.
    @MainActor static func install() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let window = event.window, window !== NSApp.mainWindow,
                      let text = window.firstResponder as? NSTextView, text.isEditable,
                      isTextKey(keyCode: event.keyCode, modifiers: event.modifierFlags,
                                character: event.charactersIgnoringModifiers) else { return false }
                window.sendEvent(event)
                return true
            }
            return handled ? nil : event
        }
    }

    /// Tecla de escrever ou andar no texto: letra, espaço, setas e apagar (com ou sem ⇧), ⌘ + seta e ⌘A. Return, Esc e
    /// Tab seguem o caminho de sempre (botão padrão, fechar o popover, próximo campo).
    static func isTextKey(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, character: String?) -> Bool {
        let editing: Set<UInt16> = [123, 124, 125, 126, 51, 117]  // ← → ↓ ↑ ⌫ ⌦
        let passing: Set<UInt16> = [36, 76, 53, 48]  // Return, Enter, Esc, Tab
        let mods = modifiers.intersection([.command, .option, .control])
        if editing.contains(keyCode) { return true }
        if mods.isEmpty { return !passing.contains(keyCode) }
        return mods == .command && character?.lowercased() == "a"
    }
}

extension FocusedValues {
    /// Um campo de texto do editor está com o foco: os atalhos de uma tecla ficam desligados.
    @Entry var typing: Bool?
}

extension View {
    /// O atalho da lista, desligado enquanto se digita se a tecla também escreve no campo.
    func shortcut(_ shortcut: EditorShortcut, typing: Bool?) -> some View {
        keyboardShortcut(shortcut.shortcut).disabled(typing == true && shortcut.conflictsWithTyping)
    }
}

/// A folha de atalhos (⌘/): os atalhos da lista, por grupo; os que fazem a mesma coisa numa linha só.
struct EditorShortcutsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                ForEach(EditorShortcut.Group.allCases, id: \.self) { group in
                    Section(group.title) {
                        ForEach(rows(group), id: \.title) { row in LabeledContent(row.title) { keys(row.labels) } }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .softScrollEdge()
            HStack {
                Spacer()
                Button("OK") { dismiss() }
                    .prominentButtonStyle()
                    .keyboardShortcut(.defaultAction)
                    .clickable()
            }
            .padding(Design.Space.xl)
        }
        .frame(width: 440, height: 420)  // cabe na janela mínima do editor (480); a lista rola
        .windowCanvas()
        .navigationTitle("Atalhos do editor")
    }

    private func keys(_ labels: String) -> some View {
        Text(labels)
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Design.Surface.cardHover, in: Design.shape(Design.Radius.small))
    }

    private func rows(_ group: EditorShortcut.Group) -> [(title: String, labels: String)] {
        var rows: [(title: String, labels: String)] = []
        for item in EditorShortcut.allCases where item.group == group {
            let title = String(localized: item.title)
            if let last = rows.indices.last, rows[last].title == title {
                rows[last].labels += "  " + item.label
            } else {
                rows.append((title, item.label))
            }
        }
        return rows
    }
}
