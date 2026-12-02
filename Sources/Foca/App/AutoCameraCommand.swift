import Foundation

extension FocaCommand {
    /// `foca auto-camera <gravação> on|off`: liga ou desliga a câmera automática (tela parada por
    /// `Edits.autoCameraAfter` segundos vira só a câmera) no vídeo todo. Não mede nada agora: a tela parada é medida
    /// uma vez, no editor ou no `foca export`, e fica em still.json. Se ela já foi medida, os trechos dela já saem
    /// marcados (`Edits.markStill`) e a resposta os traz com a fala.
    @MainActor
    static func autoCamera(_ rest: [String]) throws {
        guard rest.count >= 2, ["on", "off"].contains(rest[1]) else { throw FocaError.message("Use: foca auto-camera <gravação> on|off") }
        let (project, info, events, edits) = try open(rest)
        guard info.hasCamera else { throw FocaError.message("Esta gravação não tem câmera.") }
        guard info.kind != .camera else { throw FocaError.message("Esta gravação é só da câmera: ela já é o vídeo inteiro.") }
        let after = try save(project, edits, events: events, info: info) {
            $0.autoCamera = rest[1] == "on"
            if let still = project.loadStill() { $0.markStill(still) }
        }
        var reply: [String: Any] = ["autoCamera": after.autoCamera]
        if after.autoCamera, project.loadStill() != nil {
            reply["still"] = after.keep.enumerated().filter(\.element.still).map { i, clip in
                ["clip": i, "start": clip.start, "end": clip.end, "text": spoken(in: clip, captions: after.captions)] as [String: Any]
            }
        }
        output(reply)
    }

    /// O que foi falado em `range`, nas palavras da legenda do idioma falado; frase sem palavras entra inteira se toca o trecho.
    static func spoken(in range: TimeRange, captions: Captions?) -> String {
        guard let captions, let lines = captions.tracks[captions.spoken] else { return "" }
        return lines.filter { $0.start < range.end && range.start < $0.end }
            .map { $0.kept(in: [range]).text }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}
