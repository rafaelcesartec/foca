import Accelerate
import AVFoundation

/// Deixa a voz no mesmo volume do começo ao fim, uma vez por arquivo: mede o volume a cada `block` segundos, leva a fala
/// toda a uns −16 LUFS e iguala os trechos mais baixos e mais altos, e escreve a voz assim ao lado da original
/// (`Project.normalizedURL`), que o vídeo usa no lugar dela. O original não muda.
enum AudioNormalizer {
    static let target = -16.0      // LUFS, o volume de referência de vídeo na internet
    static let block = 0.4         // segundos de cada medida, como o bloco do LUFS
    static let reach = 7           // blocos de cada lado (~3 s) que formam o volume do momento
    static let maxBoost = 20.0     // dB que a voz pode subir ou descer para chegar ao alvo
    static let maxEven = 6.0       // dB que um trecho pode subir ou descer em relação ao resto da fala
    static let ceiling: Float = 0.89  // −1 dBFS: o pico mais alto depois do ganho, para não estourar

    /// Faz a voz normalizada de `voice`, se ainda não existe. Leva menos de 1 s por minuto de gravação.
    @concurrent
    static func prepare(_ voice: URL, in project: Project) async throws {
        let files = FileManager.default
        let destination = project.normalizedURL(of: voice)
        guard files.fileExists(atPath: voice.path), !files.fileExists(atPath: destination.path) else { return }
        // Escreve noutro nome e só depois troca: um arquivo pela metade nunca toma o lugar da voz.
        let partial = project.folder.appending(path: "\(destination.deletingPathExtension().lastPathComponent).\(UUID().uuidString).partial.m4a")
        do {
            try normalize(voice, to: partial)
            // O editor e o `foca` (outro processo) podem normalizar ao mesmo tempo: o outro terminar antes conta como sucesso.
            do { try files.moveItem(at: partial, to: destination) } catch where files.fileExists(atPath: destination.path) {
                try? files.removeItem(at: partial)
            }
        } catch {
            try? files.removeItem(at: partial)
            throw error
        }
    }

    /// O AAC das vozes tratadas (esta e a do `VoiceCleaner`).
    static func voiceSettings(_ format: AVAudioFormat) -> [String: Any] {
        var settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: format.sampleRate,
                                       AVNumberOfChannelsKey: format.channelCount]
        // Abaixo disto o AAC recusa 192 kbps em mono e o arquivo não abre para escrita: vale a taxa do codificador.
        if format.sampleRate >= 44_100 { settings[AVEncoderBitRateKey] = 192_000 }
        return settings
    }

    static func normalize(_ source: URL, to destination: URL) throws {
        let input = try AVAudioFile(forReading: source)
        let format = input.processingFormat
        let frames = AVAudioFrameCount(format.sampleRate * block)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let mono = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1)!,
                                          frameCapacity: frames) else {
            throw FocaError.message(String(localized: "Não foi possível preparar o áudio para normalizar."))
        }
        let channels = Int(format.channelCount)
        // 1ª passada: o volume (da voz somada dos canais) e o pico de cada bloco.
        var squares: [Double] = [], peaks: [Float] = []
        while input.framePosition < input.length {
            try Task.checkCancellation()
            try input.read(into: buffer, frameCount: frames)
            let n = vDSP_Length(buffer.frameLength)
            guard n > 0, let data = buffer.floatChannelData, let sum = mono.floatChannelData?[0] else { break }
            var peak: Float = 0, square: Float = 0, scale = 1 / Float(channels)
            vDSP_vsmul(data[0], 1, &scale, sum, 1, n)
            for c in 0..<channels {
                var p: Float = 0
                vDSP_maxmgv(data[c], 1, &p, n)
                peak = max(peak, p)
                if c > 0 { vDSP_vsma(data[c], 1, &scale, sum, 1, sum, 1, n) }
            }
            vDSP_measqv(sum, 1, &square, n)
            squares.append(Double(square))
            peaks.append(peak)
        }
        let gains = Self.gains(meanSquares: squares, peaks: peaks)

        // 2ª passada: o ganho de cada bloco, em rampa do meio de um bloco ao do outro, para não estalar.
        input.framePosition = 0
        let output = try AVAudioFile(forWriting: destination, settings: voiceSettings(format))
        defer { output.close() }
        for k in gains.indices {
            try Task.checkCancellation()
            try input.read(into: buffer, frameCount: frames)
            let n = vDSP_Length(buffer.frameLength)
            guard n > 0, let data = buffer.floatChannelData else { break }
            let start = (gains[max(k - 1, 0)] + gains[k]) / 2, end = (gains[k] + gains[min(k + 1, gains.count - 1)]) / 2
            var step = (end - start) / Float(n)
            for c in 0..<channels {
                var from = start
                vDSP_vrampmul(data[c], 1, &from, &step, data[c], 1, n)
            }
            try output.write(from: buffer)
        }
    }

    /// O volume de um bloco em LUFS, tocado nos dois lados (a voz mono sai igual na esquerda e na direita).
    // shortcut: sem o filtro K do LUFS (o volume é o RMS puro), ~1 dB de diferença na voz; pôr o filtro se o alvo precisar ser exato.
    static func loudness(_ meanSquare: Double) -> Double { -0.691 + 10 * log10(max(2 * meanSquare, 1e-12)) }

    /// O ganho (linear) de cada bloco: a fala toda vai ao `target` e cada momento se aproxima do volume da fala toda, até
    /// `maxEven` dB. Fala é o bloco que passa nos portões do LUFS (−70 e 10 dB abaixo da média); no silêncio, o ganho segue o
    /// da última fala em vez de subir o ruído. O ganho nunca leva o pico do bloco e dos vizinhos acima de `ceiling`.
    static func gains(meanSquares: [Double], peaks: [Float]) -> [Float] {
        let levels = meanSquares.map(loudness)
        func average(_ values: [Double]) -> Double? {
            values.isEmpty ? nil : loudness(values.map { pow(10, ($0 + 0.691) / 10) / 2 }.reduce(0, +) / Double(values.count))
        }
        guard let loud = average(levels.filter { $0 > -70 }) else { return levels.map { _ in 1 } }
        let speech = levels.map { $0 > -70 && $0 > loud - 10 }
        guard let whole = average(levels.indices.filter { speech[$0] }.map { levels[$0] }) else { return levels.map { _ in 1 } }
        let base = min(max(target - whole, -maxBoost), maxBoost)
        var moment = whole
        let wanted = levels.indices.map { i -> Double in
            let near = max(0, i - reach)...min(levels.count - 1, i + reach)
            moment = average(near.filter { speech[$0] }.map { levels[$0] }) ?? moment
            return pow(10, (base + min(max(whole - moment, -maxEven), maxEven)) / 20)
        }
        return levels.indices.map { i in
            let peak = peaks[max(0, i - 1)...min(peaks.count - 1, i + 1)].max() ?? 0
            return min(Float(wanted[i]), peak > 0 ? ceiling / peak : Float(wanted[i]))
        }
    }
}
