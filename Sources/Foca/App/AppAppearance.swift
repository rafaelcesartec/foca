import AppKit

/// A aparência do app, escolhida nos Ajustes: Sistema segue o macOS; Claro e Escuro fixam o tema só no Foca.
enum AppAppearance: String, CaseIterable {
    case light, dark, system  // na ordem em que aparecem nos Ajustes

    /// Um valor guardado que não existe (ou a falta dele) vale Sistema.
    init(stored: String?) { self = stored.flatMap(Self.init(rawValue:)) ?? .system }

    /// O nome da aparência do AppKit; nil deixa o app seguir o sistema.
    var name: NSAppearance.Name? {
        switch self {
        case .system: nil
        case .light: .aqua
        case .dark: .darkAqua
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .system: "Sistema"
        case .light: "Claro"
        case .dark: "Escuro"
        }
    }

    /// Vale para todas as janelas na hora, sem animação.
    @MainActor func apply() { NSApp.appearance = name.flatMap(NSAppearance.init(named:)) }

    @MainActor static func applyStored() {
        AppAppearance(stored: UserDefaults.standard.string(forKey: SettingsKey.appearance)).apply()
    }
}
