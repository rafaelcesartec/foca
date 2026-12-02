import Foundation

/// O idioma da interface, escolhido nos Ajustes: o mesmo `AppleLanguages` só do Foca que os Ajustes do Sistema gravam
/// em Idioma e Região › Aplicativos. Sem escolha, vale o idioma do Mac; sem tradução para ele, o inglês.
enum AppLanguage {
    /// Os idiomas com tradução, como em `CFBundleLocalizations`, com o nome escrito no próprio idioma.
    static let all: [(code: String, name: String)] = [
        ("en", "English"), ("zh-Hans", "简体中文"), ("es", "Español"), ("pt-BR", "Português (Brasil)"), ("fr", "Français"),
    ]

    private static let key = "AppleLanguages"

    /// O código escolhido; nil é o idioma do Mac.
    static var chosen: String? {
        get {
            // Só a escolha do próprio Foca: `UserDefaults.standard` também devolve a lista do sistema.
            (UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[key] as? [String])?.first
        }
        set {
            if let newValue { UserDefaults.standard.set([newValue], forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
        }
    }
}
