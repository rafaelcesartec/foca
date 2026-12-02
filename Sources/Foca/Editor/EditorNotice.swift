import Foundation

/// Um aviso em cima do vídeo. Os comuns somem sozinhos; um erro que pode perder trabalho (salvar) fica até fechar.
struct EditorNotice: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let until: Date?  // nil = fica até a pessoa fechar

    static let lifetime = 8.0
    static let limit = 3

    /// Os avisos com `text` no fim (o mesmo texto não repete). Passando de `limit`, sai o aviso comum mais antigo.
    static func adding(_ text: String, sticky: Bool, to notices: [EditorNotice], at now: Date) -> [EditorNotice] {
        var result = notices.filter { $0.text != text }
        result.append(EditorNotice(text: text, until: sticky ? nil : now + lifetime))
        while result.count > limit, let old = result.firstIndex(where: { $0.until != nil }) ?? result.indices.first {
            result.remove(at: old)
        }
        return result
    }

    /// Os que ainda valem em `now`.
    static func current(_ notices: [EditorNotice], at now: Date) -> [EditorNotice] {
        notices.filter { $0.until.map { now < $0 } ?? true }
    }
}
