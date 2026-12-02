import AVFoundation
import Vision

/// Acha o rosto na câmera gravada com o Vision do macOS, 5 vezes por segundo, e guarda o resultado ao lado da
/// gravação: a primeira abertura analisa (em segundo plano), as próximas só leem.
enum FaceDetector {
    static let interval = 0.2

    /// O caminho do rosto da gravação, do `faces.json` ou analisado agora. nil sem câmera ou se a análise falhar.
    @concurrent
    static func load(_ project: Project) async -> FaceTrack? {
        if let data = try? Data(contentsOf: project.facesURL), let track = try? JSONDecoder().decode(FaceTrack.self, from: data) {
            return track
        }
        guard FileManager.default.fileExists(atPath: project.cameraURL.path),
              let track = try? await detect(project.cameraURL) else { return nil }
        try? JSONEncoder().encode(track).write(to: project.facesURL, options: .atomic)
        return track
    }

    private static func detect(_ url: URL) async throws -> FaceTrack {
        let asset = AVURLAsset(url: url)
        guard let video = try await asset.loadTracks(withMediaType: .video).first else { return FaceTrack(points: []) }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: video, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw FocaError.message(String(localized: "Não foi possível ler a câmera para achar o rosto.")) }
        var points: [FaceTrack.Point] = []
        var next = 0.0
        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            let t = sample.presentationTimeStamp.seconds
            guard t >= next, let buffer = sample.imageBuffer else { continue }
            next = t + interval
            let request = VNDetectFaceRectanglesRequest()
            try VNImageRequestHandler(cvPixelBuffer: buffer).perform([request])
            // O maior rosto é o de quem grava; o Vision mede com a origem embaixo.
            if let face = request.results?.max(by: { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height }) {
                points.append(FaceTrack.Point(t: t, x: face.boundingBox.midX, y: 1 - face.boundingBox.midY))
            }
        }
        return FaceTrack(points: points)
    }
}
