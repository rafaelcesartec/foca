import AVFoundation

/// Toca, enquanto a agulha é arrastada, grãos curtos do som já editado (cortes, velocidade e volumes do preview),
/// para frente e para trás, como o Final Cut. O AVPlayer não toca ao contrário nem solta som a tempo de um arrasto.
@MainActor
final class AudioScrubber {
    /// Amostras a 48 kHz de `start` em diante, lidas da composição do vídeo montado.
    struct Chunk: Sendable { let start: Double; let left: [Float]; let right: [Float] }

    nonisolated static let sampleRate = 48_000.0
    nonisolated static let grainLength = 0.08
    nonisolated static let fade = 0.005
    private static let reach = 2.0  // segundos lidos para cada lado do ponto pedido

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: AudioScrubber.sampleRate, channels: 2)!
    private var previous: Double?  // o tempo do evento anterior do mesmo arrasto
    private var queued = 0  // grãos agendados que ainda não acabaram de tocar
    private var epoch = 0  // muda a cada `stop`: o fim de um grão de um arrasto velho não conta no novo

    /// O pedaço lido vale para uma composição e uma mixagem: cortar ou mudar volume troca uma delas e ele é descartado.
    private struct Loaded {
        let composition: AVComposition
        let mix: AVAudioMix?
        let range: ClosedRange<Double>
        let chunk: Chunk?  // nil: sem áudio (ou leitura que falhou), fica em silêncio até sair de `range`
    }
    private var loaded: Loaded?
    private var reading = false

    init() {
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
    }

    /// Um evento do arrasto em `t`: toca o grão ali, para frente se `t` cresceu e para trás se diminuiu.
    func scrub(to t: Double, video: EditedVideo?, volume: Float) {
        defer { previous = t }
        guard t != previous, let video else { return }
        let forward = previous.map { t > $0 } ?? true
        let mix = video.audioMix
        let duration = video.composition.duration.seconds
        guard let loaded, loaded.composition === video.composition, loaded.mix === mix,
              loaded.range.contains(max(0, t - Self.grainLength)), loaded.range.contains(min(duration, t + Self.grainLength))
        else { return load(video, around: t) }
        guard queued < 2, let chunk = loaded.chunk,
              let grain = Self.grain(from: chunk, at: t, forward: forward),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(grain.left.count))
        else { return }  // com 2 na fila, descarta: o próximo evento pega a posição mais recente
        if !engine.isRunning {  // parado no fim do arrasto anterior, ou por uma troca de saída de som
            do { try engine.start() } catch { return }
        }
        buffer.frameLength = buffer.frameCapacity
        for (channel, samples) in [grain.left, grain.right].enumerated() {
            samples.withUnsafeBufferPointer { buffer.floatChannelData![channel].update(from: $0.baseAddress!, count: samples.count) }
        }
        engine.mainMixerNode.outputVolume = volume
        queued += 1
        let epoch = epoch
        node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in
                if let self, self.epoch == epoch { self.queued -= 1 }
            }
        }
        if !node.isPlaying { node.play() }
    }

    /// Fim do arrasto: silencia e desliga o engine, que parado não gasta CPU. O pedaço lido fica para o próximo arrasto.
    func stop() {
        epoch += 1
        queued = 0
        previous = nil
        node.stop()
        engine.stop()
    }

    /// Lê o pedaço em volta de `t`, uma leitura por vez: pedido durante a leitura é ignorado e o próximo evento pede de novo.
    private func load(_ video: EditedVideo, around t: Double) {
        guard !reading else { return }
        reading = true
        let composition = video.composition, mix = video.audioMix
        let range = max(0, t - Self.reach)...min(composition.duration.seconds, t + Self.reach)
        Task {
            let chunk = await Self.read(video, range)
            loaded = Loaded(composition: composition, mix: mix, range: range, chunk: chunk)
            reading = false
        }
    }

    /// As amostras do grão de `Self.grainLength` que termina em `t` (para trás, invertidas) ou começa nele (para frente),
    /// com 5 ms de fade nas pontas para não estalar. nil quando o grão não cabe no pedaço.
    nonisolated static func grain(from chunk: Chunk, at t: Double, forward: Bool) -> (left: [Float], right: [Float])? {
        let count = Int((grainLength * sampleRate).rounded())
        let first = Int((((forward ? t : t - grainLength) - chunk.start) * sampleRate).rounded())
        guard first >= 0, first + count <= chunk.left.count, chunk.left.count == chunk.right.count else { return nil }
        var left = Array(chunk.left[first..<first + count]), right = Array(chunk.right[first..<first + count])
        if !forward {
            left.reverse()
            right.reverse()
        }
        let ramp = Int(fade * sampleRate)
        for i in 0..<ramp {
            let gain = Float(i) / Float(ramp)
            left[i] *= gain
            right[i] *= gain
            left[count - 1 - i] *= gain
            right[count - 1 - i] *= gain
        }
        return (left, right)
    }

    /// Lê o som editado de `range` fora da thread principal: PCM float 48 kHz estéreo, com a mixagem e o tom do preview.
    @concurrent
    private nonisolated static func read(_ video: EditedVideo, _ range: ClosedRange<Double>) async -> Chunk? {
        let composition = video.composition
        guard let tracks = try? await composition.loadTracks(withMediaType: .audio), !tracks.isEmpty,
              let reader = try? AVAssetReader(asset: composition) else { return nil }
        reader.timeRange = CMTimeRange(start: CMTime(seconds: range.lowerBound, preferredTimescale: 48_000),
                                       end: CMTime(seconds: range.upperBound, preferredTimescale: 48_000))
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ])
        output.audioMix = video.audioMix
        output.audioTimePitchAlgorithm = .timeDomain  // o mesmo do player e do Exporter
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        guard reader.startReading() else { return nil }
        var start: Double?
        var left: [Float] = [], right: [Float] = []
        while let sample = output.copyNextSampleBuffer() {
            guard let block = sample.dataBuffer else { continue }
            start = start ?? sample.presentationTimeStamp.seconds  // o primeiro som pode vir depois do começo pedido
            var values = [Float](repeating: 0, count: CMBlockBufferGetDataLength(block) / 4)
            guard CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: values.count * 4, destination: &values) == noErr
            else { return nil }
            for k in stride(from: 0, to: values.count - 1, by: 2) {  // intercalado: esquerda, direita, esquerda...
                left.append(values[k])
                right.append(values[k + 1])
            }
        }
        guard reader.status == .completed, let start else { return nil }
        return Chunk(start: start, left: left, right: right)
    }
}
