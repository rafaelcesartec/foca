import AppKit

struct ProjectCommand {
    private enum Action { case duplicate, reveal, close, rename(String), trash }
    private let action: Action
    private let id: String

    init(_ args: [String]) throws {
        let usage = FocaError.message("Use: foca project duplicate|reveal|close <id>, rename <id> <título> ou trash <id> --confirm. Veja: foca list")
        guard args.count >= 2, !args[1].isEmpty, args[1] != "last", !args[1].contains("/") else { throw usage }
        id = args[1]
        switch (args[0], args.count) {
        case ("duplicate", 2): action = .duplicate
        case ("reveal", 2): action = .reveal
        case ("close", 2): action = .close
        case ("rename", 3): action = .rename(args[2])
        case ("trash", 3) where args[2] == "--confirm": action = .trash
        default: throw usage
        }
    }

    func resolve(in folder: URL, open: URL?) throws -> Project {
        let project = try Self.project(id, in: folder)
        let isOpen = open.map { EditorContext.same($0, project.folder.path) } ?? false
        switch action {
        case .close:
            guard isOpen else { throw FocaError.message("Esse projeto não está aberto.") }
        case .trash, .duplicate:
            guard !isOpen else { throw FocaError.message("O projeto está aberto. Volte ao Início antes de continuar.") }
        case .rename, .reveal: break
        }
        return project
    }

    static func project(_ id: String, in folder: URL) throws -> Project {
        guard id != "last", let project = Library.projects(in: folder).first(where: { $0.name == id }),
              try project.folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
              !FileManager.default.fileExists(atPath: project.partialInfoURL.path) else {
            throw FocaError.message("Projeto indisponível na biblioteca. Confira o campo name de foca list.")
        }
        _ = try project.loadInfo()
        return project
    }

    @MainActor
    func run(on model: AppModel) async throws -> [String: Any] {
        guard !model.movingFolder else { throw AppModel.movingError }
        var project = try resolve(in: Library.folder, open: model.openProject)
        switch action {
        case .duplicate: project = try await model.copyProject(project)
        case .reveal: NSWorkspace.shared.activateFileViewerSelecting([project.folder])
        case .close:
            guard ExportJob.running == 0 else { throw FocaError.message("Espere a exportação terminar antes de fechar o projeto.") }
            model.show(.home)
        case .rename(let title): try model.setTitle(project, to: title)
        case .trash:
            guard ExportJob.running == 0 else { throw FocaError.message("Espere a exportação terminar antes de mover para o Lixo.") }
            try model.trashFromCommand(project)
            return ["name": project.name, "status": "trashed"]
        }
        return FocaCommand.entryFields(project.loadEntry()).merging(["name": project.name, "folder": project.folder.path]) { $1 }
    }
}

extension LibraryItem {
    static func list(_ items: [LibraryItem], options: [String]) throws -> [LibraryItem] {
        guard !options.isEmpty else { return items }
        let usage = FocaError.message("Use: foca list [--search texto] [--period all|week|month] [--sort created|edited|name] [--reverse]")
        var rest = options[...], seen = Set<String>()
        var query = "", period = LibraryPeriod.all, sort = LibrarySort.created
        while let flag = rest.popFirst() {
            guard seen.insert(flag).inserted else { throw usage }
            if flag == "--reverse" { continue }
            guard let value = rest.popFirst(), !value.hasPrefix("--") else { throw usage }
            switch flag {
            case "--search": query = value
            case "--period":
                guard let choice = LibraryPeriod(rawValue: value) else { throw usage }
                period = choice
            case "--sort":
                guard let choice = LibrarySort(rawValue: value) else { throw usage }
                sort = choice
            default: throw usage
            }
        }
        return arrange(filter(items, query: query), period: period, sort: sort, reversed: seen.contains("--reverse"))
    }
}
