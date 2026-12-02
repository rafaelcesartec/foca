import AVFoundation

/// Volume (RMS) de um áudio em janelas de tempo: o corte de silêncios procura a fala por ele, a linha do tempo
/// desenha a forma da onda e o orbe pulsa com a voz.
enum AudioLevels {
    /// Uma medida por janela de `window` segundos do primeiro áudio de `url`, do começo ao fim do arquivo. Lido fora
    /// da thread principal: numa gravação longa leva alguns segundos.
    @concurrent
    static func rms(of url: URL, window: Double) async throws -> [Float] {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { return [] }
        let rate = 16_000.0
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false,
        ])
        reader.add(output)
        guard reader.startReading() else { throw FocaError.message(String(localized: "Não foi possível ler o áudio de \(url.lastPathComponent).")) }
        let perWindow = max(1, Int(rate * window))
        var sums: [Float] = [], counts: [Int] = []
        var index = 0
        while let sample = output.copyNextSampleBuffer() {
            guard let block = sample.dataBuffer else { continue }
            if Task.isCancelled {
                reader.cancelReading()
                throw CancellationError()
            }
            // Um bloco em pedaços leria só o primeiro e atrasaria todas as janelas seguintes.
            var flat: CMBlockBuffer?
            guard CMBlockBufferCreateContiguous(allocator: nil, sourceBuffer: block, blockAllocator: nil, customBlockSource: nil,
                                                offsetToData: 0, dataLength: 0, flags: 0, blockBufferOut: &flat) == noErr, let flat else { continue }
            var length = 0
            var pointer: UnsafeMutablePointer<CChar>?
            guard CMBlockBufferGetDataPointer(flat, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length,
                                              dataPointerOut: &pointer) == noErr, let pointer else { continue }
            pointer.withMemoryRebound(to: Float.self, capacity: length / 4) { values in
                for k in 0..<(length / 4) {
                    let w = index / perWindow
                    if w == sums.count { sums.append(0); counts.append(0) }
                    sums[w] += values[k] * values[k]
                    counts[w] += 1
                    index += 1
                }
            }
        }
        // Uma leitura que falha no meio devolveria só o começo, e o corte de silêncios tiraria o resto da gravação.
        guard reader.status == .completed else {
            throw FocaError.message(String(localized: "Não foi possível ler o áudio de \(url.lastPathComponent): \(reader.error?.localizedDescription ?? String(localized: "erro desconhecido"))."))
        }
        return zip(sums, counts).map { $1 > 0 ? sqrt($0 / Float($1)) : 0 }
    }
}
