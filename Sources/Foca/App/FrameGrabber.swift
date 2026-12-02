import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// Quadros em PNG para um agente ver o resultado: o vídeo final num instante da gravação, ou a tela gravada crua.
enum FrameGrabber {
    static func write(project: Project, video: EditedVideo?, at t: Double, to url: URL) async throws {
        let image: CGImage
        if let video {
            guard let edited = video.timeline.editedTime(t) else {
                throw FocaError.message("O segundo \(t) foi cortado; ele não aparece no vídeo final.")
            }
            image = try await video.still(atEdited: edited, resolution: 1080)
        } else {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: project.screenURL))
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            image = try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image
        }
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw FocaError.message("Não foi possível criar \(url.path).")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw FocaError.message("Não foi possível gravar \(url.path).") }
    }
}
