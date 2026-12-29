import AVFoundation
import CoreImage
import Synchronization
import VideoToolbox

// CONTRATO usado pelo editor: nome e assinatura ficam; a implementação é da renderização.

enum Exporter {
    /// Exporta o vídeo editado para `url` (.mp4, .gif ou .jxl, pelo `format`) com a resolução, fps e codec de `settings`.
    /// No GIF, tamanho e fps vêm de `gif`, a opção que o `GIFFit` já escolheu para este vídeo; sem ela, escolhe aqui.
    /// `progress` recebe valores de 0 a 1, de qualquer thread. Cancelável pela Task.
    static func export(_ video: EditedVideo, range: TimeRange? = nil, settings: ExportSettings, gif: GIFFit.Option? = nil, to url: URL,
                       progress: @escaping @Sendable (Double) -> Void) async throws {
        try video.validatePresenters()
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
            throw FocaError.message(String(localized: "\(url.path) é uma pasta; diga o arquivo .\(settings.format.rawValue)."), expected: true)
        }
        // Sair no meio ou falhar não deixa arquivo quebrado nem apaga o anterior: só o fim troca o destino.
        let files = FileManager.default
        let folder: URL
        do {
            folder = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        } catch {
            throw FocaError.message(String(localized: "Não foi possível começar a exportação: \(error.localizedDescription)"), cause: error)
        }
        defer { try? files.removeItem(at: folder) }
        await video.prepareVoice()  // o orbe pulsa com a voz desde o primeiro quadro
        let temp = folder.appending(path: url.lastPathComponent)
        // Ler a composição no tempo original preserva a música, as transições e o movimento nas duas pontas.
        let total = video.composition.duration
        let span = range.map { CMTimeRange(start: CMTime(seconds: $0.start, preferredTimescale: 60000),
                                           end: min(total, CMTime(seconds: $0.end, preferredTimescale: 60000))) }
            ?? CMTimeRange(start: .zero, duration: total)
        guard span.start >= .zero, span.duration > .zero else {
            throw FocaError.message(String(localized: "O intervalo é curto demais."), expected: true)
        }
        let option: GIFFit.Option?
        switch settings.format {
        case .mp4: option = nil
        case .jxl: option = JXLWriter.option(for: video)
        case .gif:
            if let gif { option = gif }
            else { option = try await GIFFit.choose(video, from: span.start.seconds, to: span.end.seconds).option }
        }
        let size = option.map { video.outputSize(resolution: $0.shortSide) } ?? video.outputSize(settings)
        defer { video.state.current.forgetScenes(width: Int(size.width)) }  // as cenas em 4K não ficam presas no editor
        if let option {
            try await writeAnimation(video, span: span, settings: settings, option: option, size: size, to: temp, progress: progress)
        } else {
            try await writeMP4(video, span: span, settings: settings, size: size, to: temp, progress: progress)
        }
        try Task.checkCancellation()
        do {
            if files.fileExists(atPath: url.path) { _ = try files.replaceItemAt(url, withItemAt: temp) } else { try files.moveItem(at: temp, to: url) }
        } catch {
            throw FocaError.message(String(localized: "Não foi possível salvar o arquivo exportado: \(error.localizedDescription)"), cause: error)
        }
        progress(1)
    }

    private static func writeMP4(_ video: EditedVideo, span: CMTimeRange, settings: ExportSettings, size: CGSize, to temp: URL,
                                 progress: @escaping @Sendable (Double) -> Void) async throws {
        let fps = max(settings.fps, 1)
        let composition = video.composition

        let reader: AVAssetReader
        let writer: AVAssetWriter
        do {
            reader = try AVAssetReader(asset: composition)
            reader.timeRange = span
            writer = try AVAssetWriter(outputURL: temp, fileType: .mp4)
        } catch {
            throw FocaError.message(String(localized: "Não foi possível começar a exportação: \(error.localizedDescription)"), cause: error)
        }
        writer.shouldOptimizeForNetworkUse = true

        let videoOutput = AVAssetReaderVideoCompositionOutput(
            videoTracks: try await composition.loadTracks(withMediaType: .video),
            videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()])
        videoOutput.videoComposition = video.exportVideoComposition(size: size, fps: fps, maximumQuality: settings.maximumQuality)
        videoOutput.alwaysCopiesSampleData = false
        reader.add(videoOutput)
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings(settings, size: size, fps: fps))
        videoInput.expectsMediaDataInRealTime = false
        writer.add(videoInput)
        var pumps = [Pump(output: videoOutput, input: videoInput, span: span, progress: progress)]

        let audioTracks = try await composition.loadTracks(withMediaType: .audio)
        if !audioTracks.isEmpty {
            let audioOutput = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
            ])
            audioOutput.audioMix = video.audioMix
            audioOutput.audioTimePitchAlgorithm = .timeDomain  // o mesmo do player: o trecho acelerado soa no arquivo como no editor, com o tom preservado
            reader.add(audioOutput)
            let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 192_000,
            ])
            audioInput.expectsMediaDataInRealTime = false
            writer.add(audioInput)
            pumps.append(Pump(output: audioOutput, input: audioInput, span: nil, progress: nil))
        }

        guard reader.startReading(), writer.startWriting() else {
            let error = writer.error ?? reader.error
            reader.cancelReading()
            writer.cancelWriting()
            throw FocaError.message(String(localized: "Não foi possível começar a exportação: \(error?.localizedDescription ?? String(localized: "erro desconhecido"))."), cause: error)
        }
        writer.startSession(atSourceTime: span.start)
        progress(0)

        // Cancelar o leitor ou o escritor de outra fila, no meio de um quadro, derrubava o app: quem cancela só pede
        // para as bombas pararem, cada uma na fila dela, e eles só são cancelados quando nenhuma mexe mais neles.
        let session = Session(reader: reader, writer: writer)
        await withTaskCancellationHandler {
            await withTaskGroup(of: Void.self) { group in
                for pump in pumps { group.addTask { await pump.run() } }
                for await _ in group where session.reader.status == .failed || session.writer.status == .failed {
                    pumps.forEach { $0.stop() }  // uma falhou: a outra ficaria esperando um pedido que não vem
                }
            }
        } onCancel: {
            pumps.forEach { $0.stop() }
        }

        if Task.isCancelled || reader.status != .completed || writer.status != .writing {
            let failure = writer.error ?? reader.error
            reader.cancelReading()
            writer.cancelWriting()
            if Task.isCancelled { throw CancellationError() }
            throw FocaError.message(String(localized: "A exportação falhou: \(failure?.localizedDescription ?? String(localized: "erro desconhecido"))."), cause: failure)
        }
        writer.endSession(atSourceTime: span.end)
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw FocaError.message(String(localized: "Não foi possível terminar o arquivo: \(writer.error?.localizedDescription ?? String(localized: "erro desconhecido"))."), cause: writer.error)
        }
    }

    /// A paleta única do GIF, de 12 quadros espalhados de `start` a `end` (segundos do vídeo editado); sem nenhum quadro
    /// (falhou ao gerar), o `GIFWriter` usa a do primeiro que gravar.
    @concurrent static func gifPalette(_ video: EditedVideo, size: CGSize, from start: Double, to end: Double) async -> GIFPalette? {
        let generator = AVAssetImageGenerator(asset: video.composition)
        generator.videoComposition = video.exportVideoComposition(size: size, fps: 30)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        var images: [CGImage] = []
        for i in 0..<12 {
            let t = start + max(0, end - start - 1.0 / 60) * Double(i) / 11  // do primeiro ao último quadro
            if let image = try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image { images.append(image) }
        }
        return images.isEmpty ? nil : GIFPalette(images)
    }

    /// Uma leitura da composição, sem som e sem guardar a animação inteira na memória.
    @concurrent private static func writeAnimation(_ video: EditedVideo, span: CMTimeRange, settings: ExportSettings,
                                                   option: GIFFit.Option, size: CGSize, to temp: URL,
                                                   progress: @escaping @Sendable (Double) -> Void) async throws {
        let fps = max(option.fps, 1)
        let composition = video.composition
        let reader: AVAssetReader
        let gif: GIFWriter?, jxl: JXLWriter?
        do {
            reader = try AVAssetReader(asset: composition)
            reader.timeRange = span
            if settings.format == .jxl {
                jxl = try JXLWriter(to: temp, size: size, fps: fps, loops: settings.gif.loops)
                gif = nil
            } else {
                let palette = await gifPalette(video, size: size, from: span.start.seconds, to: span.end.seconds)
                gif = try GIFWriter(to: temp, loops: settings.gif.loops, palette: palette)
                jxl = nil
            }
        } catch let error as FocaError {
            throw error
        } catch {
            throw FocaError.message(String(localized: "Não foi possível começar a exportação: \(error.localizedDescription)"), cause: error)
        }
        let output = AVAssetReaderVideoCompositionOutput(
            videoTracks: try await composition.loadTracks(withMediaType: .video),
            videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()])
        output.videoComposition = video.exportVideoComposition(size: size, fps: fps)
        reader.add(output)
        guard reader.startReading() else {
            gif?.cancel()
            throw FocaError.message(String(localized: "Não foi possível começar a exportação: \(reader.error?.localizedDescription ?? String(localized: "erro desconhecido"))."), cause: reader.error)
        }
        progress(0)
        // Os pixels do compositor já são sRGB: sem conversão de cor, o GIF sai como o vídeo.
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CIContext(options: [.workingColorSpace: space, .outputColorSpace: space])
        let rect = CGRect(origin: .zero, size: size)
        var frames = 0
        while !Task.isCancelled, let sample = output.copyNextSampleBuffer() {
            do {
                guard let buffer = CMSampleBufferGetImageBuffer(sample) else {
                    throw FocaError.message(String(localized: "nenhum quadro foi gerado"))
                }
                if let jxl {
                    try jxl.add(buffer)
                } else if let gif {
                    guard let image = context.createCGImage(CIImage(cvPixelBuffer: buffer, options: [.colorSpace: space]), from: rect,
                                                            format: .RGBA8, colorSpace: space) else {
                        throw FocaError.message(String(localized: "Não foi possível ler um quadro do GIF."))
                    }
                    // O GIF conta centésimos. Arredondar o atraso de cada quadro acumularia erro.
                    let delay = Int((Double(frames + 1) * 100 / Double(fps)).rounded()) - Int((Double(frames) * 100 / Double(fps)).rounded())
                    try gif.add(image, delay: delay)
                }
            } catch {
                reader.cancelReading()
                gif?.cancel()
                if error is CancellationError { throw CancellationError() }
                throw FocaError.message(String(localized: "A exportação falhou: \(error.localizedDescription)"), cause: error)
            }
            frames += 1
            progress(min(max((sample.presentationTimeStamp - span.start).seconds / span.duration.seconds, 0), 0.999))
        }
        if Task.isCancelled || reader.status != .completed || frames == 0 {
            let failure = reader.error
            reader.cancelReading()
            gif?.cancel()
            if Task.isCancelled { throw CancellationError() }
            throw FocaError.message(String(localized: "A exportação falhou: \(failure?.localizedDescription ?? String(localized: "nenhum quadro foi gerado"))."), cause: failure)
        }
        if let jxl {
            do { try jxl.finish() } catch is CancellationError { throw CancellationError() }
            catch { throw FocaError.message(String(localized: "A exportação falhou: \(error.localizedDescription)"), cause: error) }
        }
        do { try gif?.finish() } catch { throw FocaError.message(String(localized: "Não foi possível terminar o GIF: \(error.localizedDescription)"), cause: error) }
    }

    /// O teto do peso do MP4, para a interface mostrar: o bitrate pedido é um limite, e tela parada sai com um terço dele ou
    /// menos. Medir uma amostra não acertou (o peso vem em picos e o codificador começa econômico). O do GIF é o `GIFFit.choose`.
    static func estimatedBytes(_ settings: ExportSettings, size: CGSize, duration: Double) -> Double {
        Double(bitrate(settings, size: size, fps: settings.fps)) / 8 * duration
    }

    /// Bits por pixel por frame, como no Screen Studio: 0,1 deixa o texto de tela nítido (~12 Mbps em
    /// 1080p60 com H.264); HEVC chega na mesma qualidade com menos.
    static func bitrate(_ settings: ExportSettings, size: CGSize, fps: Int) -> Int {
        let bpp = settings.codec(at: size) == .hevc ? 0.07 : 0.1
        return Int(size.width * size.height * Double(fps) * bpp) * (settings.maximumQuality ? 3 : 1)
    }

    private static func videoSettings(_ settings: ExportSettings, size: CGSize, fps: Int) -> [String: Any] {
        let hevc = settings.codec(at: size) == .hevc
        return [
            AVVideoCodecKey: hevc ? AVVideoCodecType.hevc : AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                // Os pixels são sRGB (os da tela); marcados 709, o Mac clareia os escuros e o vídeo sai apagado.
                AVVideoTransferFunctionKey: AVVideoTransferFunction_IEC_sRGB,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrate(settings, size: size, fps: fps),
                AVVideoProfileLevelKey: hevc ? kVTProfileLevel_HEVC_Main_AutoLevel as String : AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalKey: fps * 2,
                AVVideoMaxKeyFrameIntervalDurationKey: 2,
                AVVideoExpectedSourceFrameRateKey: fps,
            ],
        ]
    }
}

private final class Session: @unchecked Sendable {  // aqui só se lê o status; quem mexe no leitor e no escritor são as bombas, cada uma na sua fila, e o fechamento vem depois delas
    let reader: AVAssetReader
    let writer: AVAssetWriter
    init(reader: AVAssetReader, writer: AVAssetWriter) {
        self.reader = reader
        self.writer = writer
    }
}

/// Passa os samples de uma saída do leitor para uma entrada do escritor, no ritmo que o escritor pede.
private final class Pump: @unchecked Sendable {
    let output: AVAssetReaderOutput
    let input: AVAssetWriterInput
    let span: CMTimeRange?
    let progress: (@Sendable (Double) -> Void)?
    private let queue = DispatchQueue(label: "foca.export.pump")
    // O resto só muda na fila: a mesma que lê o leitor e escreve no escritor.
    private var finished = false
    private var done: CheckedContinuation<Void, Never>?
    private let stopping = Atomic(false)

    init(output: AVAssetReaderOutput, input: AVAssetWriterInput, span: CMTimeRange?, progress: (@Sendable (Double) -> Void)?) {
        self.output = output
        self.input = input
        self.span = span
        self.progress = progress
    }

    func run() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            // Na fila, para um `stop` não cair entre guardar a continuação e começar a pedir os samples.
            queue.sync {
                guard !finished else { return done.resume() }  // parada antes de começar
                self.done = done
                input.requestMediaDataWhenReady(on: queue) { [self] in
                    guard !finished else { return }
                    while input.isReadyForMoreMediaData {
                        guard !stopping.load(ordering: .relaxed), let sample = output.copyNextSampleBuffer(),
                              input.append(sample) else { return finish() }
                        if let span, let progress {
                            progress(min(max((sample.presentationTimeStamp - span.start).seconds / span.duration.seconds, 0), 0.999))
                        }
                    }
                }
            }
        }
    }

    /// Pede para parar, de qualquer fila: a bomba para antes do próximo sample, na fila dela.
    func stop() {
        stopping.store(true, ordering: .relaxed)
        queue.async { [self] in finish() }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        input.markAsFinished()
        done?.resume()
        done = nil
    }
}
