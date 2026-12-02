import AVFoundation
import CoreImage
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Foca

// Renderiza frames e exporta uma gravação real para olhar o resultado. Só roda com
// FOCA_SAMPLE=<pasta com .mov e .json da gravação> e FOCA_SAMPLE_OUT=<pasta de saída>.
private let environment = ProcessInfo.processInfo.environment

@Suite(.enabled(if: environment["FOCA_SAMPLE"] != nil && environment["FOCA_SAMPLE_OUT"] != nil), .serialized)
struct RenderSampleTests {
    /// Monta um projeto temporário apontando para a gravação de exemplo, sem alterá-la.
    static func sampleProject() async throws -> (Project, RecordingInfo, [InputEvent]) {
        let movie = URL(fileURLWithPath: environment["FOCA_SAMPLE"]!)
        let json = movie.deletingPathExtension().appendingPathExtension("json")
        let folder = URL(fileURLWithPath: environment["FOCA_SAMPLE_OUT"]!).appending(path: "sample.foca")
        try? FileManager.default.removeItem(at: folder)
        let project = Project(folder: folder)
        try FileManager.default.createDirectory(at: project.cursorsFolder, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: project.screenURL, withDestinationURL: movie)
        try FileManager.default.copyItem(at: json, to: project.eventsURL)
        // Sem câmera de verdade na amostra: a própria tela faz o papel, só para ver a bolha.
        try FileManager.default.createSymbolicLink(at: project.cameraURL, withDestinationURL: movie)
        let asset = AVURLAsset(url: movie)
        let track = try await asset.loadTracks(withMediaType: .video)[0]
        let size = try await track.load(.naturalSize)
        let info = RecordingInfo(createdAt: .now, duration: try await asset.load(.duration).seconds,
                                 pixelWidth: Int(size.width), pixelHeight: Int(size.height), pixelsPerPoint: 2,
                                 hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
        try project.save(info)
        return (project, info, try project.loadEvents())
    }

    static func write(_ image: CGImage, _ name: String) throws {
        let url = URL(fileURLWithPath: environment["FOCA_SAMPLE_OUT"]!).appending(path: "\(name).png")
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    @Test func renderizaFrames() async throws {
        let (project, info, events) = try await Self.sampleProject()
        var edits = Edits.initial(info: info, events: events)
        print("zoom:", edits.zoom)
        let looks: [(String, Background, FrameStyle.Aspect, Bool)] = [
            ("padrao", .gradient("default"), .auto, false),
            ("aurora", .wallpaper("aurora"), .vertical, true),
        ]
        let times = (environment["FOCA_SAMPLE_TIMES"] ?? "1,2.4,3.5,6,8.3,9.5,11.5,14,18")
            .split(separator: ",").compactMap { Double($0) }
        for (name, background, aspect, camera) in looks {
            edits.frame.background = background
            edits.frame.aspect = aspect
            if !camera { edits.shown.remove(.camera) }
            let video = try await EditedVideo.make(project: project, info: info, events: events, edits: edits)
            let generator = AVAssetImageGenerator(asset: video.composition)
            generator.videoComposition = video.videoComposition
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            for t in times {
                let (image, _) = try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600))
                try Self.write(image, "\(name)-\(String(format: "%05.2f", t))")
            }
        }
    }

    @Test func exporta() async throws {
        let (project, info, events) = try await Self.sampleProject()
        let edits = Edits.initial(info: info, events: events)
        let video = try await EditedVideo.make(project: project, info: info, events: events, edits: edits)
        for codec in [ExportSettings.Codec.h264, .hevc] {
            var settings = ExportSettings()
            settings.codec = codec
            let url = URL(fileURLWithPath: environment["FOCA_SAMPLE_OUT"]!).appending(path: "export-\(codec.rawValue).mp4")
            let start = Date()
            try await Exporter.export(video, settings: settings, to: url) { _ in }
            let elapsed = Date().timeIntervalSince(start)
            print("exportação \(codec): \(elapsed) s para \(info.duration) s de vídeo = \(info.duration / elapsed)x")
        }
    }

    @Test func medeDesempenho() async throws {
        // Uma hora de gravação: movimento a cada 16 ms e um clique a cada 6 s.
        var events: [InputEvent] = []
        for i in 0..<(3600 * 60) {
            let t = Double(i) / 60
            events.append(InputEvent(t: t, x: 0.5 + 0.3 * sin(t), y: 0.5 + 0.3 * cos(t * 0.7), kind: i % 360 == 0 ? .down : .move))
        }
        let info = RecordingInfo(createdAt: .now, duration: 3600, pixelWidth: 2560, pixelHeight: 1600, pixelsPerPoint: 2,
                                 hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
        var edits = Edits.initial(info: info, events: events)
        edits.frame.background = .wallpaper("aurora")
        var start = Date()
        let state = RenderState(info: info, events: events, edits: edits, sprites: [:])
        print("estado de 1 h (\(edits.zoom.count) zooms): \(Date().timeIntervalSince(start) * 1000) ms")

        var source: CVPixelBuffer?
        CVPixelBufferCreate(nil, 2560, 1600, kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferIOSurfacePropertiesKey as String: [:]] as CFDictionary, &source)
        var output: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1728, 1080, kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferIOSurfacePropertiesKey as String: [:]] as CFDictionary, &output)
        let screen = CIImage(cvPixelBuffer: source!)
        let size = CGSize(width: 1728, height: 1080)
        _ = state.scene(size, state.shot(atEdited: 0))
        start = Date()
        let frames = 600
        for i in 0..<frames {
            let image = FrameRenderer.image(screen: screen, camera: nil, at: Double(i) / 60, size: size, state: state)
            RenderContext.shared.render(image, to: output!, bounds: CGRect(origin: .zero, size: size), colorSpace: RenderContext.colorSpace)
        }
        print("frame 1080p: \(Date().timeIntervalSince(start) * 1000 / Double(frames)) ms")
    }
}
