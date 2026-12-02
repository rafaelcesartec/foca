import Foundation

/// `foca srt <gravação> export <idioma> <saída.srt>`: a legenda em .srt, nos tempos do vídeo editado.
extension FocaCommand {
    @MainActor
    static func srt(_ arguments: [String]) throws {
        guard arguments.count >= 4, arguments[1] == "export" else {
            throw FocaError.message("Use: foca srt <gravação> export <idioma> <saída.srt>")
        }
        let (_, _, _, edits) = try open(arguments)
        let language = arguments[2], url = file(arguments[3])
        guard edits.captions?.tracks[language] != nil else {
            throw FocaError.message("Não há legenda em \(language). Idiomas com legenda: foca info <gravação>")
        }
        let cues = edits.srtCues(language: language)
        try SRT.format(cues).write(to: url, atomically: true, encoding: .utf8)
        output(["file": url.path, "language": language, "cues": cues.count])
    }
}
