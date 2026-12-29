import AVFoundation

struct PresenterImport: Sendable {
    let file: String
    let length: Double
    let hasAudio: Bool

    static func copy(_ url: URL, into project: Project, at start: Double, edits: Edits, length: Double? = nil,
                     audio: Bool? = nil, replacing: Int? = nil) async throws -> PresenterImport {
        let asset = AVURLAsset(url: url)
        guard url.isFileURL, try await asset.load(.isPlayable),
              let video = try await asset.loadTracks(withMediaType: .video).first else {
            throw FocaError.message(String(localized: "Escolha um arquivo de vídeo para o apresentador."))
        }
        let duration = try await video.load(.timeRange).end.seconds
        let hasAudio = try await !asset.loadTracks(withMediaType: .audio).isEmpty
        if audio == true && !hasAudio { throw FocaError.message(String(localized: "\(url.path) não tem áudio.")) }
        let use = length ?? duration
        guard duration.isFinite, use >= Edits.minClip, use <= duration + 0.001 else {
            throw FocaError.message(String(localized: "Confira a duração do vídeo do apresentador."))
        }
        try edits.checkPresenter(TimeRange(start: start, end: start + use), except: replacing)
        return try PresenterImport(file: project.addMedia(url), length: min(use, duration), hasAudio: hasAudio)
    }
}

extension Edits {
    func checkPresenter(_ span: TimeRange, except index: Int? = nil) throws {
        guard span.start >= 0, span.end <= Timeline(keep: keep).duration + 0.001, span.duration >= Self.minClip - 1e-8 else {
            throw FocaError.message(String(localized: "O apresentador passa do fim do vídeo. Escolha um trecho mais curto ou mova a agulha para trás."))
        }
        guard !overlapsPresenter(span, except: index) else {
            throw FocaError.message(String(localized: "Já existe um apresentador neste intervalo."))
        }
    }

    @discardableResult
    mutating func addPresenter(_ media: PresenterImport, at start: Double, audio: Bool?, hasCamera: Bool) throws -> Int {
        try checkPresenter(TimeRange(start: start, end: start + media.length))
        if !hasCamera {
            if !hasPresenter { camera.mirror = false }
            if !camera.look.showsCamera { camera.look = .standard }
            shown.insert(.camera)
        }
        let i = sounds.count
        var clip = MediaClip(file: media.file, start: start, length: media.length)
        clip.lane = freeLane(.audio, clip.span, from: sounds.first { $0.presenter != nil }?.lane ?? newLane(.audio), presenter: true)
        clip.presenter = PresenterClip(hasAudio: media.hasAudio, usesAudio: audio ?? media.hasAudio, offset: 0, reference: [])
        sounds.append(clip)
        alignPresenter(i)
        return i
    }
}

extension EditorModel {
    func importPresenter(_ url: URL) {
        guard let info, info.kind != .camera else { return }
        let start = clock.time
        Task {
            importingMedia = true
            defer { importingMedia = false }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let media = try await PresenterImport.copy(url, into: project, at: start, edits: edits)
                dropGesture()
                var next = edits
                let i = try next.addPresenter(media, at: start, audio: nil, hasCamera: info.hasCamera)
                change(named: "Apresentador") { $0 = next }
                selection = .media(.audio, i)
            } catch { problem = error.localizedDescription }
        }
    }
}
