import Foundation

extension FocaCommand {
    @MainActor
    static func addPresenter(_ args: [String]) async throws {
        let usage = FocaError.message("Use: foca add-presenter <gravação> <vídeo> [segundo] [--audio on|off] [--length segundos]")
        guard args.count >= 2 else { throw usage }
        let (project, info, events, edits) = try open(args)
        guard info.kind != .camera else { throw FocaError.message("Escolha uma gravação de tela ou janela.") }
        var rest = args.dropFirst(2)
        var start = 0.0, audio: Bool?, length: Double?
        if let first = rest.first, !first.hasPrefix("--") {
            guard let value = Double(first), value.isFinite else { throw usage }
            start = value
            rest.removeFirst()
        }
        while let key = rest.popFirst() {
            guard let value = rest.popFirst() else { throw usage }
            switch key {
            case "--audio" where audio == nil && ["on", "off"].contains(value): audio = value == "on"
            case "--length" where length == nil:
                guard let n = Double(value), n.isFinite else { throw usage }
                length = n
            default: throw usage
            }
        }
        let media = try await PresenterImport.copy(file(args[1]), into: project, at: start, edits: edits, length: length, audio: audio)
        var index = 0
        let after = try save(project, edits, events: events, info: info) {
            index = try $0.addPresenter(media, at: start, audio: audio, hasCamera: info.hasCamera)
        }
        output(["path": "sounds[\(index)]", "clip": json(after.sounds[index])])
    }

    static func presenters(_ edits: Edits) -> [[String: Any]] {
        edits.sounds.enumerated().compactMap { i, clip in
            guard let presenter = clip.presenter else { return nil }
            return ["path": "sounds[\(i)]", "file": clip.file, "start": clip.start, "end": clip.span.end,
                    "audio": presenter.usesAudio, "needsSync": edits.needsSync(i)]
        }
    }

    /// Cada marca ou troca de trecho abre uma cena. Os tempos originais servem para consultar frame --raw.
    static func narration(_ edits: Edits, events: [InputEvent], marks: [RecordingMark]) -> [String: Any] {
        let timeline = Timeline(keep: edits.keep)
        let markers = edits.markerPositions(marks)
        let points = Set(edits.clipEditedStarts + markers.map(\.t) + [timeline.duration]).sorted()
        let ranges = zip(points, points.dropFirst()).map { TimeRange(start: $0, end: $1) }
        var texts = Array(repeating: [String](), count: ranges.count)
        for word in edits.editedWords() {
            // Uma frase pode começar um pouco antes da marca da cena que ela explica.
            var best = 0.0, index: Int?
            for (i, range) in ranges.enumerated() where range.start < word.end {
                let overlap = min(word.end, range.end) - max(word.start, range.start)
                if overlap > best { best = overlap; index = i }
            }
            if let index { texts[index].append(word.text) }
        }
        let clicks = edits.editedClicks(events)
        let scenes: [[String: Any]] = ranges.enumerated().map { i, range in
            let start = range.start, end = range.end
            let text = texts[i].joined(separator: " ")
            let actions = clicks.filter { range.contains($0.t) }.map { ["t": $0.t, "x": $0.x, "y": $0.y] }
            var scene: [String: Any] = ["start": start, "end": end, "duration": end - start,
                                        "originalStart": timeline.sourceTime(start), "originalEnd": timeline.sourceEnd(end),
                                        "text": text, "clicks": actions]
            scene["mark"] = markers.first { $0.t == start }?.text
            return scene
        }
        var result: [String: Any] = ["duration": timeline.duration, "scenes": scenes, "presenters": presenters(edits)]
        result["language"] = edits.captions?.language
        return result
    }
}
