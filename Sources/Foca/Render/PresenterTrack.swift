import AVFoundation
import CoreImage

/// Os vídeos de apresentador usam uma única trilha de imagem, com lacunas onde vale a câmera original.
struct PresenterTrack: Sendable {
    let id: CMPersistentTrackID
    let pieces: [(index: Int, span: TimeRange, transform: CGAffineTransform)]

    static func make(_ edits: Edits, project: Project, duration: Double,
                     composition: AVMutableComposition) async -> PresenterTrack? {
        let clips = edits.sounds.indices.filter { edits.sounds[$0].presenter != nil }.sorted { edits.sounds[$0].start < edits.sounds[$1].start }
        guard !clips.isEmpty, let target = composition.addMutableTrack(withMediaType: .video,
                                                                       preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
        var pieces: [(index: Int, span: TimeRange, transform: CGAffineTransform)] = []
        for i in clips {
            let clip = edits.sounds[i]
            let end = min(clip.span.end, duration)
            guard clip.start >= 0, end > clip.start, clip.offset >= 0,
                  clip.start >= (pieces.last?.span.end ?? 0) - 1e-8 else { continue }
            let asset = AVURLAsset(url: project.mediaFolder.appending(path: clip.file))
            guard let track = try? await asset.loadTracks(withMediaType: .video).first,
                  let transform = try? await track.load(.preferredTransform),
                  let source = try? await track.load(.timeRange),
                  clip.offset + end - clip.start <= source.end.seconds + 0.001 else { continue }
            let range = CMTimeRange(start: CMTime(seconds: clip.offset, preferredTimescale: 60000),
                                    duration: CMTime(seconds: end - clip.start, preferredTimescale: 60000))
            do {
                try target.insertTimeRange(range, of: track, at: CMTime(seconds: clip.start, preferredTimescale: 60000))
                pieces.append((i, TimeRange(start: clip.start, end: end), transform))
            } catch { continue }
        }
        if pieces.isEmpty { composition.removeTrack(target); return nil }
        return PresenterTrack(id: target.trackID, pieces: pieces)
    }

    static func oriented(_ image: CIImage, transform: CGAffineTransform) -> CIImage {
        guard !transform.isIdentity else { return image }
        // A origem do Core Image fica embaixo. A transformação do vídeo usa a origem de cima.
        let flip = CGAffineTransform(scaleX: 1, y: -1)
        let result = image.transformed(by: flip.concatenating(transform).concatenating(flip))
        return result.transformed(by: CGAffineTransform(translationX: -result.extent.minX, y: -result.extent.minY))
    }
}
