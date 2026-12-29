import AVFoundation
import CoreImage
import os
import ScreenCaptureKit
import VideoToolbox

private let log = Logger(subsystem: "app.foca.Foca", category: "gravacao")

/// Os arquivos de mídia de uma gravação: `screen.mov` (tela + áudio do sistema), `microphone.m4a` e `camera.mov`.
/// Todas as amostras chegam pela mesma fila serial e todos os métodos rodam nela, por isso não há travas.
/// Todos os arquivos começam no PTS do primeiro frame completo da tela (relógio do host).
final class RecordingWriters: @unchecked Sendable {
    struct Summary: Sendable {
        var start: CMTime?  // PTS do primeiro frame; nil se nenhum frame chegou
        var systemAudio = false
        var microphone = false
        var camera = false
        var error: String?  // o escritor do `screen.mov` não fechou direito: o arquivo ainda vale se abrir (ver `save`)
        var pauses: [Range<Double>] = []  // pausas fechadas, em segundos do relógio do host (a aberta fecha ao parar)
    }

    /// Chamados na fila de gravação: o primeiro quadro da tela chegou (seu PTS) e o escritor da tela caiu no meio.
    var onStart: (@Sendable (CMTime) -> Void)?
    var onFailure: (@Sendable (String) -> Void)?

    private let project: Project
    private let queue: DispatchQueue
    private var screen: MovieWriter!  // só a câmera: nasce no primeiro quadro, com o tamanho que o aparelho entrega
    private let hasAudioTrack: Bool
    private var microphone: MovieWriter?
    private var camera: MovieWriter?
    private var microphoneFailed = false
    private var cameraFailed = false
    private var start: CMTime?
    private var lastFrame: CMSampleBuffer?
    private var cameraBefore: CMSampleBuffer?  // o último quadro da câmera antes do primeiro da tela
    private var audioWritten = false
    private var ended = false
    private var failureReported = false
    /// O último instante (relógio do host) com som acima de `silenceFloor` no microfone; nil se ainda não houve.
    private(set) var lastMicrophoneSound: Double?
    private(set) var lastCameraImage: Double?  // o mesmo, para o último quadro da câmera que foi para o arquivo
    private var spans = PausedSpans()
    private var heldFrame: CMSampleBuffer?  // o quadro mais novo da tela que caiu numa pausa

    /// Sem `width` e `height`, o vídeo da tela só é criado no primeiro quadro (gravação só da câmera).
    init(project: Project, width: Int?, height: Int?, alpha: Bool = false, maximumQuality: Bool = false, systemAudio: Bool, queue: DispatchQueue) throws {
        self.project = project
        self.queue = queue
        hasAudioTrack = systemAudio
        if let width, let height { try openScreen(width: width, height: height, alpha: alpha, maximumQuality: maximumQuality) }
    }

    private func openScreen(width: Int, height: Int, alpha: Bool, maximumQuality: Bool = false) throws {
        var inputs = [AVAssetWriterInput(mediaType: .video, outputSettings: Self.screenSettings(width: width, height: height, alpha: alpha, maximumQuality: maximumQuality))]
        if hasAudioTrack {
            inputs.append(AVAssetWriterInput(mediaType: .audio, outputSettings: Self.aacSettings(sampleRate: 48_000, channels: 2)))
        }
        screen = try MovieWriter(url: project.screenURL, type: .mov, inputs: inputs)
    }

    /// Avisa uma vez que a gravação não segue; quem recebe para e salva o que existe.
    private func fail(_ message: String) {
        guard !failureReported, !ended else { return }
        failureReported = true
        onFailure?(message)
    }

    /// Um escritor que deixa de aceitar amostras, em geral por disco cheio.
    private func checkScreenFailure() {
        guard screen.writer.status == .failed else { return }
        fail(String(localized: "provavelmente falta espaço no disco: \(screen.writer.error?.localizedDescription ?? String(localized: "erro desconhecido"))"))
    }

    // MARK: - Amostras (fila de gravação)

    func appendScreen(_ buffer: CMSampleBuffer) {
        // Frames ociosos ou incompletos não têm imagem nova; o anterior continua valendo.
        guard Self.isComplete(buffer) else { return }
        appendFrame(buffer)
    }

    /// Um quadro do vídeo principal. Na gravação só da câmera, os quadros dela vêm direto para cá,
    /// sem o status que o ScreenCaptureKit anexa.
    func appendFrame(_ buffer: CMSampleBuffer) {
        guard !ended, buffer.imageBuffer != nil else { return }
        guard let offset = spans.offset(for: buffer.presentationTimeStamp) else {
            heldFrame = buffer
            return
        }
        guard let frame = Self.shifted(buffer, by: offset) else { return }
        write(frame)
    }

    private func write(_ frame: CMSampleBuffer) {
        // PTS repetido ou para trás derruba o AVAssetWriter e perde o arquivo todo; o quadro da emenda pode empatar com o seguinte.
        if let last = lastFrame, frame.presentationTimeStamp <= last.presentationTimeStamp { return }
        if start == nil {
            if screen == nil {
                guard !failureReported, let image = frame.imageBuffer else { return }
                do {
                    try openScreen(width: CVPixelBufferGetWidth(image) & ~1, height: CVPixelBufferGetHeight(image) & ~1, alpha: false)
                } catch {
                    return fail(error.localizedDescription)
                }
            }
            start = frame.presentationTimeStamp
            screen.writer.startSession(atSourceTime: frame.presentationTimeStamp)
        }
        guard screen.append(frame) else { return checkScreenFailure() }
        if lastFrame == nil, let start { onStart?(start) }
        lastFrame = frame
    }

    /// O quadro retido já desconta as pausas. A imagem mantém o buffer vivo até o fim da leitura.
    func preview() -> (image: CIImage, time: Double)? {
        guard let start, let lastFrame, let pixels = lastFrame.imageBuffer else { return nil }
        return (CIImage(cvPixelBuffer: pixels), (lastFrame.presentationTimeStamp - start).seconds)
    }

    /// Pausa: tudo que a captura mandar com PTS daqui em diante é descartado. A captura e a câmera seguem ligadas,
    /// assim continuar é instantâneo. `time` só muda nos testes.
    func pause(at time: CMTime = RecordingSession.hostNow()) {
        if !ended { spans.pause(at: time) }
    }

    /// A tela parada não manda frame novo ao continuar: o último que caiu na pausa entra no ponto da emenda, para o vídeo
    /// não mostrar a tela de antes da pausa até algo mudar.
    func resume(at time: CMTime = RecordingSession.hostNow()) {
        guard !ended, spans.open != nil else { return }
        spans.resume(at: time)
        if let held = heldFrame, let frame = Self.retimed(held, at: time - spans.total) { write(frame) }
        heldFrame = nil
    }

    /// `buffer` com o PTS deslocado pelas pausas; nil se cai numa pausa ou a cópia falhou. O áudio também cai se o
    /// fim dele passa do início de uma pausa: escrito inteiro, ele se sobreporia ao primeiro áudio depois da emenda.
    private func shift(_ buffer: CMSampleBuffer, audio: Bool = false) -> CMSampleBuffer? {
        let pts = buffer.presentationTimeStamp
        let end = audio && buffer.duration.isValid ? pts + buffer.duration : nil
        return spans.offset(for: pts, end: end).flatMap { Self.shifted(buffer, by: $0) }
    }

    // shortcut: áudio que chega antes do primeiro frame é descartado (no máximo ~20 ms no começo);
    // guardar a última amostra pendente se isso for audível.
    func appendSystemAudio(_ buffer: CMSampleBuffer) {
        guard !ended, hasAudioTrack, start != nil, let buffer = shift(buffer, audio: true) else { return }
        if screen.append(buffer, to: 1) { audioWritten = true } else { checkScreenFailure() }
    }

    /// O formato do microfone é o nativo do dispositivo, por isso o arquivo nasce com a primeira amostra.
    func appendMicrophone(_ buffer: CMSampleBuffer) {
        guard !ended, let start, !microphoneFailed, let buffer = shift(buffer, audio: true) else { return }
        if microphone == nil {
            do {
                let format = buffer.formatDescription.flatMap { CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee }
                let settings = Self.aacSettings(sampleRate: format?.mSampleRate ?? 48_000,
                                                channels: min(Int(format?.mChannelsPerFrame ?? 1), 2))
                let writer = try MovieWriter(url: project.microphoneURL, type: .m4a,
                                             inputs: [AVAssetWriterInput(mediaType: .audio, outputSettings: settings)])
                writer.writer.startSession(atSourceTime: start)
                microphone = writer
            } catch {
                log.error("microfone: \(error.localizedDescription, privacy: .public)")
                microphoneFailed = true
                return
            }
        }
        // Só o som que foi para o arquivo conta: se o escritor cair, o microfone passa a mudo e a barra de menus avisa.
        guard microphone?.append(buffer) == true, Self.peak(buffer) > Self.silenceFloor else { return }
        lastMicrophoneSound = RecordingSession.hostNow().seconds
    }

    /// `buffer` já com o PTS no relógio do host. Dos frames de antes do início da tela fica só o último, que vira o
    /// quadro do instante 0: a câmera já roda desde a contagem, e sem ele o arquivo começa vazio até o próximo chegar.
    func appendCamera(_ buffer: CMSampleBuffer) {
        guard !ended, !cameraFailed, let image = buffer.imageBuffer, let buffer = shift(buffer) else { return }
        guard let start, buffer.presentationTimeStamp >= start else {
            if camera == nil { cameraBefore = buffer }
            return
        }
        if camera == nil {
            do {
                let settings = Self.cameraSettings(width: CVPixelBufferGetWidth(image), height: CVPixelBufferGetHeight(image))
                let writer = try MovieWriter(url: project.cameraURL, type: .mov,
                                             inputs: [AVAssetWriterInput(mediaType: .video, outputSettings: settings)])
                writer.writer.startSession(atSourceTime: start)
                if let before = cameraBefore, buffer.presentationTimeStamp > start, let first = Self.retimed(before, at: start) {
                    writer.append(first)
                }
                cameraBefore = nil
                camera = writer
            } catch {
                log.error("câmera: \(error.localizedDescription, privacy: .public)")
                cameraFailed = true
                return
            }
        }
        if camera?.append(buffer) == true { lastCameraImage = RecordingSession.hostNow().seconds }
    }

    /// Fecha os arquivos terminando em `hostEnd` (relógio do host) e chama `completion` na fila de gravação.
    func finish(at hostEnd: CMTime, completion: @escaping @Sendable (Summary) -> Void) {
        ended = true
        guard let start else {
            screen?.writer.cancelWriting()
            try? FileManager.default.removeItem(at: project.screenURL)
            completion(Summary(error: String(localized: "Nenhum quadro da tela foi capturado.")))
            return
        }
        // Parou pausada: o vídeo termina onde a pausa começou, e a pausa fecha aqui para os eventos dela também saírem.
        let stopped = spans.open ?? hostEnd
        let end = CMTimeMaximum(stopped - spans.total, start + CMTime(value: 1, timescale: 60))
        spans.resume(at: CMTimeMaximum(hostEnd, stopped))
        // A tela parada não gera frames: repete o último no fim para o vídeo durar até o clique em parar.
        if let lastFrame, lastFrame.presentationTimeStamp < end, let copy = Self.retimed(lastFrame, at: end) {
            screen.appendLast(copy)
        }
        self.lastFrame = nil
        let group = DispatchGroup()
        for writer in [screen, microphone, camera].compactMap({ $0 }) {
            writer.finish(at: end, group: group)
        }
        group.notify(queue: queue) { [self] in
            var summary = Summary(start: start)
            summary.pauses = spans.closed.map { $0.lowerBound.seconds..<$0.upperBound.seconds }
            if screen.writer.status != .completed {
                summary.error = screen.writer.error?.localizedDescription ?? String(localized: "o arquivo não foi fechado")
            }
            summary.systemAudio = audioWritten
            summary.microphone = Self.completed(microphone, url: project.microphoneURL)
            summary.camera = Self.completed(camera, url: project.cameraURL)
            completion(summary)
        }
    }

    // MARK: - Auxiliares

    /// Um arquivo opcional que não fechou fica no disco: fragmentado, pode abrir até onde chegou (quem decide é `save`).
    private static func completed(_ writer: MovieWriter?, url: URL) -> Bool {
        guard let writer else { return false }
        if writer.writer.status == .completed { return true }
        log.error("\(url.lastPathComponent, privacy: .public): \(writer.writer.error?.localizedDescription ?? "-", privacy: .public)")
        return false
    }

    /// −80 dBFS: um microfone vivo tem sempre ruído acima disso; só mudo, aparelho errado ou interface sem sinal ficam abaixo.
    static let silenceFloor: Float = 0.0001

    /// O maior valor absoluto da amostra, de 0 a 1, no formato nativo do aparelho (Float32 ou Int16). Formato que não
    /// sabemos ler vale 1: na dúvida, não acusa silêncio.
    static func peak(_ buffer: CMSampleBuffer) -> Float {
        guard let format = buffer.formatDescription.flatMap({ CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee })
        else { return 1 }
        let isFloat = format.mFormatFlags & kAudioFormatFlagIsFloat != 0
        let read = try? buffer.withAudioBufferList { list, _ -> Float in
            var peak: Float = 0
            for audio in list {
                guard let data = audio.mData else { continue }
                switch (isFloat, format.mBitsPerChannel) {
                case (true, 32):
                    let samples = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: Int(audio.mDataByteSize) / 4)
                    peak = max(peak, samples.reduce(0) { max($0, abs($1)) })
                case (false, 16):
                    let samples = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Int16.self), count: Int(audio.mDataByteSize) / 2)
                    peak = max(peak, samples.reduce(0) { max($0, Float(abs(Int32($1)))) } / 32_768)
                default:
                    return 1
                }
            }
            return peak
        }
        return read ?? 1
    }

    static func isComplete(_ buffer: CMSampleBuffer) -> Bool {
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let status = attachments.first?[.status] as? Int
        else { return false }
        return SCFrameStatus(rawValue: status) == .complete
    }

    /// Mesma amostra com outro PTS. Não copia pixels: a cópia aponta para o mesmo buffer de imagem.
    static func retimed(_ buffer: CMSampleBuffer, at time: CMTime) -> CMSampleBuffer? {
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: time, decodeTimeStamp: .invalid)
        var copy: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: buffer, sampleTimingEntryCount: 1,
                                              sampleTimingArray: &timing, sampleBufferOut: &copy)
        return copy
    }

    /// Mesma amostra com todos os PTS (e DTS) `offset` mais cedo. O áudio pode ter várias entradas de timing; todas andam.
    static func shifted(_ buffer: CMSampleBuffer, by offset: CMTime) -> CMSampleBuffer? {
        guard offset > .zero else { return buffer }
        var count: CMItemCount = 0
        CMSampleBufferGetSampleTimingInfoArray(buffer, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count)
        guard count > 0 else { return nil }
        var timings = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: count)
        guard CMSampleBufferGetSampleTimingInfoArray(buffer, entryCount: count, arrayToFill: &timings,
                                                     entriesNeededOut: &count) == noErr else { return nil }
        for i in timings.indices {
            timings[i].presentationTimeStamp = timings[i].presentationTimeStamp - offset
            if timings[i].decodeTimeStamp.isValid { timings[i].decodeTimeStamp = timings[i].decodeTimeStamp - offset }
        }
        var copy: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: buffer, sampleTimingEntryCount: count,
                                              sampleTimingArray: &timings, sampleBufferOut: &copy)
        return copy
    }

    /// HEVC no codificador de hardware. ~0,1 bit por pixel a 60 fps deixa texto nítido; tela parada gasta bem menos.
    /// Com `alpha`, HEVC com transparência (o lugar do papel de parede), também por hardware.
    static func screenSettings(width: Int, height: Int, alpha: Bool = false, maximumQuality: Bool = false) -> [String: Any] {
        var colors = colorProperties
        // O ScreenCaptureKit entrega a tela em sRGB. Conservar a curva evita alterar os tons nas bordas das letras.
        if maximumQuality { colors[AVVideoTransferFunctionKey] = AVVideoTransferFunction_IEC_sRGB }
        var compression: [String: Any] = [
            AVVideoAverageBitRateKey: max(width * height * 6, 2_000_000) * (maximumQuality ? 3 : 1),
            AVVideoExpectedSourceFrameRateKey: 60,
            AVVideoMaxKeyFrameIntervalDurationKey: 2,
            AVVideoAllowFrameReorderingKey: false,  // menos latência no codificador em tempo real
        ]
        if alpha { compression[kVTCompressionPropertyKey_TargetQualityForAlpha as String] = 0.75 }
        return [
            AVVideoCodecKey: alpha ? AVVideoCodecType.hevcWithAlpha : AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoEncoderSpecificationKey: [kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder as String: true],
            AVVideoCompressionPropertiesKey: compression,
            AVVideoColorPropertiesKey: colors,
        ]
    }

    /// ~4 bits por pixel por segundo a 30 fps, no mínimo 4 Mbps: 1080p não pode ficar com a taxa do 720p.
    static func cameraSettings(width: Int, height: Int) -> [String: Any] {
        [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: max(width * height * 4, 4_000_000), AVVideoExpectedSourceFrameRateKey: 30],
            AVVideoColorPropertiesKey: colorProperties,
        ]
    }

    static func aacSettings(sampleRate: Double, channels: Int) -> [String: Any] {
        var settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels,
        ]
        // Abaixo disto (fone Bluetooth em chamada) o AAC recusa esta taxa e a voz toda se perderia: vale a do codificador.
        if sampleRate >= 32_000 { settings[AVEncoderBitRateKey] = channels == 1 ? 96_000 : 192_000 }
        return settings
    }

    private static let colorProperties: [String: String] = [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
    ]
}

/// Os intervalos pausados, no relógio do host. O que cai dentro de um é descartado; o que vem depois anda para trás
/// pela soma dos anteriores, e o vídeo sai emendado.
struct PausedSpans: Sendable {
    private(set) var closed: [Range<CMTime>] = []
    private(set) var open: CMTime?  // início da pausa em andamento

    /// A soma dos intervalos fechados.
    var total: CMTime { closed.reduce(CMTime.zero) { $0 + $1.upperBound - $1.lowerBound } }

    mutating func pause(at time: CMTime) {
        if open == nil { open = time }
    }

    mutating func resume(at time: CMTime) {
        guard let start = open else { return }
        closed.append(start..<CMTimeMaximum(start, time))
        open = nil
    }

    /// Quanto uma amostra com este PTS anda para trás; nil se ela cai numa pausa (a aberta vale dali em diante).
    /// Com `end` (o fim de um buffer de áudio), nil também se o buffer entra numa pausa que começa depois dele.
    func offset(for time: CMTime, end: CMTime? = nil) -> CMTime? {
        if let open, time >= open || end.map({ $0 > open }) == true { return nil }
        var offset = CMTime.zero
        for span in closed {
            if span.contains(time) || time < span.lowerBound && end.map({ $0 > span.lowerBound }) == true { return nil }
            if span.upperBound <= time { offset = offset + span.upperBound - span.lowerBound }
        }
        return offset
    }
}

/// Um arquivo escrito em tempo real com AVAssetWriter. Usado só na fila de gravação.
final class MovieWriter {
    let writer: AVAssetWriter
    private let inputs: [AVAssetWriterInput]

    init(url: URL, type: AVFileType, inputs: [AVAssetWriterInput]) throws {
        writer = try AVAssetWriter(outputURL: url, fileType: type)
        // Um arquivo cortado no meio (app caiu, disco cheio) abre até o último fragmento; sem isto fica sem o índice e não abre.
        writer.movieFragmentInterval = CMTime(seconds: 2, preferredTimescale: 600)
        self.inputs = inputs
        for input in inputs {
            input.expectsMediaDataInRealTime = true
            guard writer.canAdd(input) else {
                throw FocaError.message(String(localized: "Formato não suportado em \(url.lastPathComponent)."))
            }
            writer.add(input)
        }
        guard writer.startWriting() else {
            throw FocaError.message(String(localized: "Não foi possível criar \(url.lastPathComponent): \(writer.error?.localizedDescription ?? String(localized: "erro desconhecido"))."), cause: writer.error)
        }
    }

    /// Descarta a amostra se o codificador está atrasado: em tempo real, esperar atrasaria a captura toda.
    @discardableResult
    func append(_ buffer: CMSampleBuffer, to input: Int = 0) -> Bool {
        guard writer.status == .writing, inputs[input].isReadyForMoreMediaData else { return false }
        return inputs[input].append(buffer)
    }

    /// No fim não há captura para atrasar: espera o codificador ocupado em vez de descartar, senão o vídeo perde a cauda parada.
    // shortcut: passado 1 s o quadro ainda cai e o vídeo encurta, trocar por requestMediaDataWhenReady se acontecer.
    func appendLast(_ buffer: CMSampleBuffer) {
        let deadline = Date.now + 1
        while writer.status == .writing, !inputs[0].isReadyForMoreMediaData, Date.now < deadline {
            Thread.sleep(forTimeInterval: 0.005)
        }
        append(buffer)
    }

    func finish(at end: CMTime, group: DispatchGroup) {
        guard writer.status == .writing else { return }
        writer.endSession(atSourceTime: end)
        inputs.forEach { $0.markAsFinished() }
        group.enter()
        writer.finishWriting { group.leave() }
    }
}
