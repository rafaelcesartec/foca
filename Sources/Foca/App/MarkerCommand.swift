import Foundation

/// `foca marker`: põe, nomeia e tira marcadores pelo segundo do vídeo editado, como o M e o "Nome do marcador…" do editor.
enum MarkerCommand {
    static let usage = FocaError.message("Use: foca marker <gravação> add <segundo> [nome], name <segundo> <nome> ou remove <segundo>")

    /// `args`: o que vem depois da gravação. `marks`: os textos que vieram da gravação (`foca record mark`).
    static func change(_ edits: inout Edits, args: [String], marks: [RecordingMark]) throws {
        guard args.count >= 2, let time = Double(args[1]) else { throw usage }
        let duration = Timeline(keep: edits.keep).duration
        guard duration > 0, time.isFinite, time >= 0, time <= duration else {
            throw FocaError.message("O segundo \(args[1]) está fora do vídeo editado, que vai de 0 a \(duration).")
        }
        switch (args[0], args.count) {
        case ("add", 2), ("add", 3):
            guard !edits.editedMarkers.contains(time), let at = edits.addMarker(atEdited: time) else {
                throw FocaError.message("Já existe um marcador em \(seconds(time)) s. Para dar nome a ele: foca marker <gravação> name \(seconds(time)) <nome>")
            }
            if args.count == 3 { edits.nameMarker(atEdited: at, args[2], marks: marks) }
        case ("name", 3):
            edits.nameMarker(atEdited: try match(edits, time), args[2], marks: marks)
        case ("remove", 2):
            edits.toggleMarker(atEdited: try match(edits, time), tolerance: 1e-5)
        default: throw usage
        }
    }

    /// O agente usa o mesmo segundo na próxima chamada. Arredondar pode juntar dois marcadores.
    static func seconds(_ t: Double) -> NSDecimalNumber { NSDecimalNumber(string: String(t)) }

    /// O marcador de `time`: o exato ganha; sem exato, só vale um marcador na folga. Dois seria escolher no escuro.
    private static func match(_ edits: Edits, _ time: Double) throws -> Double {
        let near = edits.markerPositions([]).filter { (time - 0.05...time + 0.05).contains($0.t) }
        guard let best = near.min(by: { abs($0.t - time) < abs($1.t - time) }) else {
            throw FocaError.message("Marcador não encontrado em \(time) s. Os tempos estão em: foca timeline <gravação>")
        }
        // Repetições do mesmo marcador (trecho duplicado) são um marcador só.
        guard best.t == time || near.allSatisfy({ $0.original == best.original }) else {
            let times = near.map { seconds($0.t).stringValue }.joined(separator: ", ")
            throw FocaError.message("Há mais de um marcador perto de \(time) s (\(times)). Use o segundo exato de: foca timeline <gravação>")
        }
        return best.t
    }
}
