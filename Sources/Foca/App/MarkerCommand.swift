import Foundation

/// `foca marker`: põe, nomeia e tira marcadores pelo segundo do vídeo editado, como o M e o "Nome do marcador…" do editor.
enum MarkerCommand {
    static let usage = FocaError.message("Use: foca marker <gravação> add <segundo> [nome], name <segundo> <nome> ou remove <segundo>")

    /// `args`: o que vem depois da gravação. `marks`: os textos que vieram da gravação (`foca record mark`).
    static func change(_ edits: inout Edits, args: [String], marks: [RecordingMark]) throws {
        guard args.count >= 2, let time = Double(args[1]) else { throw usage }
        // Meio décimo de segundo de folga: o tempo vem do `foca timeline` e pode chegar arredondado.
        let found = edits.editedMarker(near: time, tolerance: 0.05)
        let missing = FocaError.message("Marcador não encontrado em \(time) s. Os tempos estão em: foca timeline <gravação>")
        switch (args[0], args.count) {
        case ("add", 2), ("add", 3):
            let duration = Timeline(keep: edits.keep).duration
            guard time >= 0, time <= duration else {
                throw FocaError.message("O segundo \(time) está fora do vídeo editado, que vai de 0 a \(duration).")
            }
            guard found == nil else {
                throw FocaError.message("Já existe um marcador em \(time) s. Para dar nome a ele: foca marker <gravação> name \(time) <nome>")
            }
            edits.toggleMarker(atEdited: time, tolerance: 0)
            if args.count == 3, let at = edits.editedMarker(near: time, tolerance: 0.05) { edits.nameMarker(atEdited: at, args[2], marks: marks) }
        case ("name", 3):
            guard let found else { throw missing }
            edits.nameMarker(atEdited: found, args[2], marks: marks)
        case ("remove", 2):
            guard let found else { throw missing }
            edits.toggleMarker(atEdited: found, tolerance: 1e-5)
        default: throw usage
        }
    }
}
