import Carbon.HIToolbox

/// Atalho global via Carbon: não pede nenhuma permissão.
@MainActor
final class HotKey {
    /// ⌥⇧⌘R
    nonisolated static let record = (keyCode: kVK_ANSI_R, modifiers: cmdKey | optionKey | shiftKey, label: "⌥⇧⌘R")
    /// ⌥⇧⌘P
    nonisolated static let pause = (keyCode: kVK_ANSI_P, modifiers: cmdKey | optionKey | shiftKey, label: "⌥⇧⌘P")

    // A função C do Carbon não captura contexto; por isso as ações ficam em estático, pelo id de cada atalho.
    // shortcut: atalhos fixos e quem reservou a combinação primeiro vence, quando precisar de configuráveis.
    private static var actions: [UInt32: @MainActor () -> Void] = [:]

    /// Um só tratador para todos os atalhos, instalado na primeira vez.
    private static let handlerInstalled: Bool = {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let handler: EventHandlerUPP = { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            let key = id.id
            Task { @MainActor in HotKey.actions[key]?() }
            return noErr
        }
        return InstallEventHandler(GetApplicationEventTarget(), handler, 1, &spec, nil, nil) == noErr
    }()

    /// `nil` se o sistema recusou (por exemplo, outro app já usa a combinação).
    init?(keyCode: Int, modifiers: Int, action: @escaping @MainActor () -> Void) {
        guard Self.handlerInstalled else { return nil }
        let key = UInt32(Self.actions.count + 1)
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x464F_4341, id: key)  // "FOCA"
        guard RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), id, GetApplicationEventTarget(), 0, &ref) == noErr else { return nil }
        Self.actions[key] = action
    }
}
