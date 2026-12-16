import Foundation

/// A referência é o trecho da tela que acompanhava o arquivo quando a pessoa conferiu a sincronia.
struct PresenterClip: Codable, Equatable, Sendable {
    var hasAudio: Bool
    var usesAudio: Bool
    var offset: Double
    var reference: [TimeRange]
}

extension MediaClip {
    var span: TimeRange { TimeRange(start: start, end: start + length) }
}

extension Timeline {
    /// Só o mapeamento de tempo, sem trazer desfoques, transições ou volumes para a referência.
    func sourcePieces(in span: TimeRange) -> [TimeRange] {
        var at = 0.0
        return keep.compactMap { clip in
            defer { at += clip.editedDuration }
            let a = max(0, span.start - at), b = min(clip.editedDuration, span.end - at)
            guard b - a > 1e-8 else { return nil }
            return TimeRange(start: clip.start + a * clip.speed, end: clip.start + b * clip.speed, speed: clip.speed)
        }
    }
}

extension Edits {
    var hasPresenter: Bool { sounds.contains { $0.presenter != nil } }

    func overlapsPresenter(_ span: TimeRange, except index: Int? = nil) -> Bool {
        sounds.indices.contains { i in
            let other = sounds[i]
            return i != index && other.presenter != nil && min(span.end, other.span.end) - max(span.start, other.start) > 1e-8
        }
    }

    mutating func alignPresenter(_ i: Int) {
        guard sounds.indices.contains(i), var presenter = sounds[i].presenter else { return }
        presenter.offset = sounds[i].offset
        presenter.reference = Timeline(keep: keep).sourcePieces(in: sounds[i].span)
        sounds[i].presenter = presenter
    }

    func needsSync(_ i: Int) -> Bool {
        guard sounds.indices.contains(i), let presenter = sounds[i].presenter else { return false }
        let clip = sounds[i], offset = clip.offset - presenter.offset
        let timeline = Timeline(keep: keep)
        guard clip.span.end <= timeline.duration + 0.001, offset >= -0.001,
              !overlapsPresenter(clip.span, except: i) else { return true }
        let expected = Timeline(keep: presenter.reference).sourcePieces(in: TimeRange(start: offset, end: offset + clip.length))
        let current = timeline.sourcePieces(in: clip.span)
        return expected.count != current.count || zip(expected, current).contains { a, b in
            abs(a.start - b.start) > 0.001 || abs(a.end - b.end) > 0.001 || a.speed != b.speed
        }
    }
}
