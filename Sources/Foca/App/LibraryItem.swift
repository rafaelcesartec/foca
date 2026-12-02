import Foundation

/// O recorte de datas da página Início.
enum LibraryPeriod: String, CaseIterable, Identifiable {
    case all, week, month
    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .all: "Todos"
        case .week: "Últimos 7 dias"
        case .month: "Últimos 30 dias"
        }
    }

    var days: Int? {
        switch self {
        case .all: nil
        case .week: 7
        case .month: 30
        }
    }
}

enum LibrarySort: String, CaseIterable, Identifiable {
    case edited, created, name
    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .edited: "Editados mais recentemente"
        case .created: "Criados mais recentemente"
        case .name: "Nome"
        }
    }
}

struct LibraryItem: Identifiable, Sendable {
    let project: Project
    let info: RecordingInfo?
    var entry = LibraryEntry()
    /// Última edição (o `edits.json`); sem ele, a data da gravação.
    var editedAt = Date.distantPast
    var id: URL { project.id }

    var dateText: String { project.dateText(info: info) }
    var createdAt: Date { info?.createdAt ?? editedAt }

    static func loadAll() async -> [LibraryItem] {
        await Task.detached {
            Library.projects().map { project in
                let info = try? project.loadInfo()
                return LibraryItem(project: project, info: info, entry: project.loadEntry(),
                                   editedAt: project.editsDate() ?? info?.createdAt ?? .distantPast)
            }
        }.value
    }

    /// Os itens com todas as palavras da busca no título, na data mostrada ou no nome da pasta (2026-11-17T…),
    /// sem diferença de maiúsculas e acentos.
    static func filter(_ items: [LibraryItem], query: String) -> [LibraryItem] {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return items }
        return items.filter { item in
            let text = [item.entry.title ?? "", item.dateText, item.project.name].joined(separator: " ")
            return words.allSatisfy { text.localizedStandardContains($0) }
        }
    }

    /// Só o que foi editado dentro do período, na ordem escolhida. A ordem natural é a mais nova primeiro (nas datas) e
    /// de A a Z (no nome); `reversed` a inverte.
    static func arrange(_ items: [LibraryItem], period: LibraryPeriod, sort: LibrarySort, reversed: Bool,
                        now: Date = .now) -> [LibraryItem] {
        var items = items
        if let days = period.days, let since = Calendar.current.date(byAdding: .day, value: -days, to: now) {
            items = items.filter { $0.editedAt >= since }
        }
        // Sem título, o nome da pasta (a data da gravação, que começa por número) entra no lugar dele.
        let key: (LibraryItem) -> String = { $0.entry.title ?? $0.project.name }
        items.sort { a, b in
            switch sort {
            case .edited where a.editedAt != b.editedAt: return a.editedAt > b.editedAt
            case .created where a.createdAt != b.createdAt: return a.createdAt > b.createdAt
            case .name where key(a) != key(b): return key(a).localizedStandardCompare(key(b)) == .orderedAscending
            default: return a.id.path < b.id.path
            }
        }
        return reversed ? items.reversed() : items
    }
}

/// A seleção em lote da página Início, em funções puras.
enum LibrarySelection {
    /// Todos os visíveis marcados (e há algum): é quando o botão vira "Desmarcar tudo".
    static func allMarked(_ visible: [URL], marked: Set<URL>) -> Bool {
        !visible.isEmpty && visible.allSatisfy(marked.contains)
    }

    static func countText(_ count: Int) -> String {
        count == 0 ? String(localized: "Nenhum selecionado") : count == 1 ? String(localized: "1 selecionado") : String(localized: "\(count) selecionados")
    }

    /// Os ids de `anchor` a `id`, inclusive, em qualquer direção; se um não está na lista, só `id`.
    static func range(in ids: [URL], from anchor: URL, to id: URL) -> [URL] {
        guard let a = ids.firstIndex(of: anchor), let b = ids.firstIndex(of: id) else { return [id] }
        return Array(ids[min(a, b)...max(a, b)])
    }
}
