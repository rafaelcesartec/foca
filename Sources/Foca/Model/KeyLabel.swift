import Foundation

/// O rótulo de uma tecla como `events.json` guarda e o vídeo mostra, e a regra do que é atalho. Puro: quem escuta o
/// teclado (a gravação) passa os valores crus do `NSEvent`.
enum KeyLabel {
    static let space = "␣"

    /// Teclas que não são texto, pelo `keyCode`; o Espaço entra aqui para ter rótulo, mas não conta como especial.
    private static let named: [UInt16: String] = [
        36: "↩", 76: "⌤", 48: "⇥", 49: space, 51: "⌫", 53: "⎋", 117: "⌦",
        123: "←", 124: "→", 125: "↓", 126: "↑", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
        103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]
    private static let special = Set(named.values).subtracting([space])

    /// Os modificadores ligados, na ordem do macOS: "⌃⌥⇧⌘". Vazio = nenhum.
    static func modifiers(control: Bool, option: Bool, shift: Bool, command: Bool) -> String {
        (control ? "⌃" : "") + (option ? "⌥" : "") + (shift ? "⇧" : "") + (command ? "⌘" : "")
    }

    /// A tecla base, ou nil quando não há o que mostrar (caractere de controle, tecla de função desconhecida).
    /// `characters` é o `charactersIgnoringModifiers` do evento. Com ⌃, ⌥ ou ⌘ a letra vem em maiúscula, como o macOS
    /// mostra nos menus ("⌘K"); sem eles, o caractere como foi digitado.
    // shortcut: tecla morta e IME mostram a tecla crua, não o texto composto; só importa se a digitação mostrada sair torta.
    static func label(keyCode: UInt16, characters: String?, modifiers: String) -> String? {
        if let name = named[keyCode] { return name }
        guard let first = characters?.first, let scalar = first.unicodeScalars.first,
              ![.control, .privateUse, .unassigned].contains(scalar.properties.generalCategory)
        else { return nil }
        return modifiers.contains { "⌃⌥⌘".contains($0) } ? String(first).uppercased() : String(first)
    }

    /// Tecla que não é texto (↩ ⎋ ⇥ ⌫ ⌦, setas, F1–F20…); o Espaço não conta.
    static func isSpecial(_ label: String) -> Bool { special.contains(label) }

    /// A tecla aparece nas teclas na tela: atalho com ⌘ ou ⌃ e tecla especial, o Espaço junto, sempre. Letra, número e
    /// pontuação, com ou sem ⇧ ou ⌥, são texto dentro de um campo (`inText`) e atalho do app fora dele (K pausa o vídeo).
    static func isShortcut(_ label: String, modifiers: String, inText: Bool) -> Bool {
        modifiers.contains { "⌃⌘".contains($0) } || isSpecial(label) || label == space || !inText
    }
}
