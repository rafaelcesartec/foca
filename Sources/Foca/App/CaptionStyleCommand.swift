import Foundation

/// O estilo da legenda pelo comando: `foca captions <gravação> style …` e a galeria, `foca caption-styles`. Os mesmos
/// estilos e a mesma regra do painel Legenda: os dois fixos e os da pessoa, numerados como no editor ("Estilo 1").
extension FocaCommand {
    /// O estilo de `foca captions <gravação> style <estilo> [inverted]`, que só vale com legendas.
    static func captionPreset(_ rest: [String], edits: Edits) throws -> (preset: Captions.Preset, inverted: Bool) {
        let names = Captions.Preset.allCases.map(\.rawValue).joined(separator: "|")
        guard rest.count == 3 || rest.count == 4 && rest[3] == "inverted", let preset = Captions.Preset(rawValue: rest[2]) else {
            throw FocaError.message("Use: foca captions <gravação> style [\(names) [inverted] | <n> | add]")
        }
        guard edits.captions != nil else { throw FocaError.message("Gere as legendas antes: foca transcript <gravação>") }
        return (preset, rest.count == 4)
    }

    /// `style classic|box [inverted]`, `style <n>` (o estilo n da galeria) ou `style add`, que guarda o visual de agora na
    /// galeria e o deixa na gravação, como o Adicionar do editor.
    static func captionStyle(_ rest: [String], edits: Edits, in library: URL = Library.folder) throws -> Edits {
        var edits = edits
        guard let captions = edits.captions else { throw FocaError.message("Gere as legendas antes: foca transcript <gravação>") }
        if rest.count == 3, rest[2] == "add" {
            // Sem o campo que o desenho ignora: senão o editor mostraria "Estilo próprio" ao lado do mesmo "Estilo n".
            let look = captions.cleaned(captions.look)
            guard !Captions.isFixed(look) else {
                throw FocaError.message("O visual da legenda é o de um estilo fixo (classic ou box), que já tem miniatura: nada entrou na "
                                        + "galeria. Mude antes com foca set (captions.font, captions.weight, captions.uppercase…).")
            }
            try CaptionGallery.add(look, in: library)
            edits.captions?.look = look
        } else if rest.count == 3, Int(rest[2]) != nil {
            edits.captions?.look = try galleryStyle(rest[2], in: library)
        } else {
            let (preset, inverted) = try captionPreset(rest, edits: edits)
            edits.captions?.apply(preset, inverted: inverted)
        }
        return edits
    }

    /// O estilo como `foca captions <gravação> style` responde: o fixo com o Inverter; senão o número na galeria (`custom`
    /// num visual fora dela) e o visual.
    static func captionStyleFields(_ captions: Captions, in library: URL = Library.folder) -> [String: Any] {
        if let preset = captions.preset { return ["style": preset.rawValue, "inverted": captions.inverted] }
        let number = gallery(in: library).firstIndex(of: captions.look).map { $0 + 1 }
        return ["style": number.map { $0 as Any } ?? "custom", "look": json(captions.look)]
    }

    /// `foca caption-styles [remove <n>]`: os estilos da pessoa, numerados como no editor, depois de tirar o `n`. Tirar nunca
    /// muda um vídeo: a gravação guarda os campos dela.
    static func captionStyles(_ arguments: [String], in library: URL = Library.folder) throws -> [[String: Any]] {
        if !arguments.isEmpty {
            guard arguments.count == 2, arguments[0] == "remove" else { throw FocaError.message("Use: foca caption-styles [remove <n>]") }
            try CaptionGallery.remove(galleryStyle(arguments[1], in: library), in: library)
        }
        return gallery(in: library).enumerated().map { ["style": $0.offset + 1, "look": json($0.element)] }
    }

    // A lista que o editor numera "Estilo 1", "Estilo 2" (`styleRow`): sem os iguais a um fixo.
    private static func gallery(in library: URL) -> [Captions.Look] {
        CaptionGallery.styles(in: library).filter { !Captions.isFixed($0) }
    }

    private static func galleryStyle(_ value: String, in library: URL) throws -> Captions.Look {
        let mine = gallery(in: library)
        guard let n = Int(value), mine.indices.contains(n - 1) else {
            throw FocaError.message("O estilo \(value) não está na galeria. " + (mine.isEmpty
                ? "Ela está vazia: guarde o visual de agora com foca captions <gravação> style add."
                : "Vai de 1 a \(mine.count): veja foca caption-styles."))
        }
        return mine[n - 1]
    }
}
