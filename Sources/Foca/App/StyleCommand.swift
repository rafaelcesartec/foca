import Foundation

enum StyleCommand {
    static func report(_ book: StyleBook) -> [String: Any] {
        ["file": StyleBook.url.path, "forNewVideos": book.newVideoStyle?.name ?? Style.focaName,
         "styles": [Style.focaName] + book.styles.map(\.name),
         "items": book.styles.map { ["id": $0.id.uuidString, "name": $0.name] }]
    }

    @MainActor
    static func run(_ args: [String]) throws -> [String: Any] {
        let book = try StyleBook.update { book in
            try change(&book, args: args) { name in
                let project = try ProjectCommand.project(name, in: Library.folder)
                return try FocaCommand.open([project.folder.path]).3
            }
        }
        return report(book)
    }

    static func change(_ book: inout StyleBook, args: [String], edits: (String) throws -> Edits) throws {
        let usage = FocaError.message("Use: foca styles save <gravação> <nome>, default <id|foca>, rename <id> <nome>, replace <id> <gravação> --confirm ou remove <id> --confirm.")
        guard args.count >= 2 else { throw usage }
        func styleName(_ raw: String) throws -> String {
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name != Style.focaName, !book.styles.contains(where: { $0.name == name }) else {
                throw FocaError.message("Escolha um nome de estilo novo.")
            }
            return name
        }
        if args[0] == "save", args.count == 3 {
            let name = try styleName(args[2])
            book.styles.append(Style(name: name, from: try edits(args[1])))
            return
        }
        if args == ["default", "foca"] { book.forNewVideos = nil; return }
        guard let id = UUID(uuidString: args[1]), let i = book.styles.firstIndex(where: { $0.id == id }) else { throw usage }
        switch (args[0], args.count) {
        case ("default", 2): book.forNewVideos = id
        case ("rename", 3): book.styles[i].name = try styleName(args[2])
        case ("replace", 4) where args[3] == "--confirm": book.replace(id, from: try edits(args[2]))
        case ("remove", 3) where args[2] == "--confirm": book.remove(id)
        default: throw usage
        }
    }
}
