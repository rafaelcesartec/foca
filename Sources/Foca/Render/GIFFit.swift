import AVFoundation
import CoreImage

/// O GIF sempre cabe em 10 MB, o limite do GitHub (o mais apertado dos lugares onde se publica GIF), sem a pessoa
/// escolher tamanho nem fps: vale a primeira das `options` cujo peso estimado cabe. O peso se estima gravando de verdade
/// uma amostra do trecho com o `GIFWriter` e estendendo o que ela pesou para o trecho todo.
enum GIFFit {
    static let limit = 10_000_000
    /// Mira abaixo do limite: a estimativa erra para os dois lados.
    static let margin = 0.9

    struct Option: Equatable, Sendable {
        let shortSide: Int  // o lado menor, em pixels
        let fps: Int
    }

    struct Choice: Equatable, Sendable {
        let option: Option
        let bytes: Int  // o peso estimado
        let fits: Bool
    }

    /// Um pedaço da amostra: o arquivo todo, o cabeçalho com o primeiro quadro (o inteiro) e os quadros.
    struct Piece: Equatable, Sendable {
        let bytes: Int
        let whole: Int
        let frames: Int
    }

    /// Da melhor qualidade para a mais leve.
    static let options = [Option(shortSide: 720, fps: 15), Option(shortSide: 720, fps: 10), Option(shortSide: 480, fps: 10)]

    static func fits(_ bytes: Int) -> Bool { Double(bytes) <= Double(limit) * margin }

    /// As `options` sem passar do lado menor da gravação, sem repetir uma que o limite igualou à anterior.
    static func candidates(recordingShortSide: Int) -> [Option] {
        options.map { Option(shortSide: min($0.shortSide, recordingShortSide), fps: $0.fps) }
            .reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    /// A primeira opção que cabe; se nenhuma cabe, a última (a mais leve), com `fits` falso. `estimate` dá o peso de uma.
    static func choose(_ candidates: [Option], estimate: (Option) async throws -> Int) async throws -> Choice {
        var choice = Choice(option: candidates[0], bytes: 0, fits: false)
        for option in candidates {
            let bytes = try await estimate(option)
            choice = Choice(option: option, bytes: bytes, fits: fits(bytes))
            if choice.fits { break }
        }
        return choice
    }

    /// O peso do GIF de `totalFrames` quadros pelos pedaços da amostra. O primeiro quadro de um GIF é inteiro (caro) e os
    /// outros só têm o que mudou: pesa um quadro inteiro (com o cabeçalho) mais o peso médio de um quadro que só muda,
    /// medido na amostra sem os quadros inteiros dela, vezes os quadros que faltam.
    static func extrapolate(_ pieces: [Piece], totalFrames: Int) -> Int {
        guard !pieces.isEmpty else { return 0 }
        let whole = Double(pieces.reduce(0) { $0 + $1.whole }) / Double(pieces.count)
        let changing = pieces.reduce(0) { $0 + $1.frames - 1 }
        let perFrame = changing > 0 ? Double(pieces.reduce(0) { $0 + $1.bytes - $1.whole }) / Double(changing) : 0
        return Int(whole + perFrame * Double(max(totalFrames - 1, 0)))
    }

    /// Os quadros da amostra: seis pedaços de ~0,5 s espalhados do começo ao fim do trecho; num trecho curto, um sexto dele
    /// cada, sem se sobrepor. Seis curtos e não três de 1 s (o mesmo total): um pedaço caindo num zoom, que muda a tela
    /// toda, pesava como um terço do trecho e a estimativa saía 45% acima do real; com seis ficou a ±10%.
    static func samplePlan(totalFrames: Int, fps: Int) -> [Range<Int>] {
        let length = max(1, min(fps / 2, totalFrames / 6))
        return (0..<6).map { i in
            let start = (totalFrames - length) * i / 5
            return start..<(start + length)
        }
    }

    /// Escolhe tamanho e fps do GIF do trecho de `start` a `end` (segundos do vídeo editado). A amostra se lê uma vez só, em
    /// sequência, na maior opção (pedir quadro a quadro ao gerador de imagens, de novo para cada opção, levava ~11 s); as
    /// opções menores saem dela, pulando quadros e reduzindo a imagem, e a paleta também.
    @concurrent static func choose(_ video: EditedVideo, from start: Double, to end: Double) async throws -> Choice {
        await video.prepareVoice()
        let original = video.originalSize
        let candidates = candidates(recordingShortSide: Int(min(original.width, original.height)))
        let fps = candidates.map(\.fps).max() ?? 15
        let size = video.outputSize(resolution: candidates[0].shortSide)
        let total = max(1, Int(((end - start) * Double(fps)).rounded()))
        let plan = samplePlan(totalFrames: total, fps: fps)
        let pieces = try await sample(video, size: size, fps: fps,
                                      times: plan.map { start + Double($0.lowerBound) / Double(fps)..<start + Double($0.upperBound) / Double(fps) })
        let palette = GIFPalette(pieces.compactMap(\.first) + pieces.compactMap(\.last))
        return try await choose(candidates) { option in
            let scale = Double(option.shortSide) / Double(candidates[0].shortSide)
            let measured = try pieces.map { frames in
                try measure(Self.frames(frames, from: fps, to: option.fps).map { scale < 1 ? try reduce($0, by: scale) : $0 },
                            fps: option.fps, palette: palette)
            }
            return extrapolate(measured, totalFrames: max(1, Int(((end - start) * Double(option.fps)).rounded())))
        }
    }

    /// Os quadros de `fps` que caem num pedaço lido a `base` quadros por segundo: o mais perto de cada instante.
    static func frames<T>(_ frames: [T], from base: Int, to fps: Int) -> [T] {
        guard fps < base, !frames.isEmpty else { return frames }
        let count = max(1, Int((Double(frames.count) * Double(fps) / Double(base)).rounded()))
        return (0..<count).map { frames[min(frames.count - 1, Int((Double($0) * Double(base) / Double(fps)).rounded()))] }
    }

    /// Grava os quadros de um pedaço num GIF temporário e diz quanto ele pesou.
    private static func measure(_ frames: [CGImage], fps: Int, palette: GIFPalette) throws -> Piece {
        let url = FileManager.default.temporaryDirectory.appending(path: "foca-gif-\(UUID().uuidString).gif")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try GIFWriter(to: url, loops: false, palette: palette)
        do {
            for frame in frames {
                try Task.checkCancellation()
                try writer.add(frame, delay: Int((100 / Double(fps)).rounded()))
            }
            try writer.finish()
        } catch {
            writer.cancel()
            throw error
        }
        return Piece(bytes: writer.bytesWritten, whole: writer.firstFrameBytes, frames: frames.count)
    }

    /// Os quadros de cada intervalo do vídeo editado, lidos em sequência como na exportação.
    @concurrent private static func sample(_ video: EditedVideo, size: CGSize, fps: Int, times: [Range<Double>]) async throws -> [[CGImage]] {
        let tracks = try await video.composition.loadTracks(withMediaType: .video)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CIContext(options: [.workingColorSpace: space, .outputColorSpace: space])
        var pieces: [[CGImage]] = []
        for range in times {
            try Task.checkCancellation()
            let reader = try AVAssetReader(asset: video.composition)
            reader.timeRange = CMTimeRange(start: CMTime(seconds: range.lowerBound, preferredTimescale: 600),
                                           end: CMTime(seconds: range.upperBound, preferredTimescale: 600))
            let output = AVAssetReaderVideoCompositionOutput(videoTracks: tracks, videoSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
            ])
            output.videoComposition = video.exportVideoComposition(size: size, fps: fps)
            reader.add(output)
            guard reader.startReading() else {
                throw FocaError.message(String(localized: "Não foi possível ler o vídeo para estimar o GIF: \(reader.error?.localizedDescription ?? String(localized: "erro desconhecido"))."))
            }
            var frames: [CGImage] = []
            while let sampleBuffer = output.copyNextSampleBuffer() {
                guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer),
                      let image = context.createCGImage(CIImage(cvPixelBuffer: buffer, options: [.colorSpace: space]),
                                                        from: CGRect(origin: .zero, size: size), format: .RGBA8, colorSpace: space) else { continue }
                frames.append(image)
            }
            reader.cancelReading()
            pieces.append(frames)
        }
        return pieces
    }

    /// A imagem reduzida por `scale`, para medir uma opção menor sem ler o vídeo de novo.
    private static func reduce(_ image: CGImage, by scale: Double) throws -> CGImage {
        let width = max(1, Int((Double(image.width) * scale).rounded())), height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw FocaError.message(String(localized: "Não foi possível reduzir um quadro para estimar o GIF."))
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let reduced = context.makeImage() else { throw FocaError.message(String(localized: "Não foi possível reduzir um quadro para estimar o GIF.")) }
        return reduced
    }
}
