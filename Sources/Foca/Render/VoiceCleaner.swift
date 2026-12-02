import AVFoundation
import AudioToolbox

/// Tira o ruído de fundo da voz com o isolamento de voz do macOS (o mesmo do FaceTime), uma vez por gravação: lê o
/// `microphone.m4a` e escreve o `microphone-clean.m4a` ao lado, que o vídeo usa no lugar dele. O original não muda.
enum VoiceCleaner {
    /// Faz a voz limpa, se ainda não existe. Leva uns 3 s por minuto de gravação.
    @concurrent
    static func prepare(_ project: Project) async throws {
        let files = FileManager.default
        guard files.fileExists(atPath: project.microphoneURL.path),
              !files.fileExists(atPath: project.cleanMicrophoneURL.path) else { return }
        // Escreve noutro nome e só depois troca: um arquivo pela metade nunca toma o lugar da voz.
        let partial = project.folder.appending(path: "microphone-clean.\(UUID().uuidString).partial.m4a")
        do {
            try clean(project.microphoneURL, to: partial)
            // O editor e o `foca` (outro processo) podem limpar ao mesmo tempo: o outro terminar antes conta como sucesso.
            do { try files.moveItem(at: partial, to: project.cleanMicrophoneURL) } catch where files.fileExists(atPath: project.cleanMicrophoneURL.path) {
                try? files.removeItem(at: partial)
            }
        } catch {
            try? files.removeItem(at: partial)
            throw error
        }
    }

    static func clean(_ source: URL, to destination: URL) throws {
        let input = try AVAudioFile(forReading: source)
        let format = input.processingFormat
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let isolation = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_AUSoundIsolation,
            componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
        engine.attach(player)
        engine.attach(isolation)
        engine.connect(player, to: isolation, format: format)
        engine.connect(isolation, to: engine.mainMixerNode, format: format)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        let unit = isolation.audioUnit
        AudioUnitSetParameter(unit, AudioUnitParameterID(kAUSoundIsolationParam_SoundToIsolate), kAudioUnitScope_Global, 0,
                              AudioUnitParameterValue(kAUSoundIsolationSoundType_HighQualityVoice), 0)
        AudioUnitSetParameter(unit, AudioUnitParameterID(kAUSoundIsolationParam_WetDryMixPercent), kAudioUnitScope_Global, 0, 100, 0)
        try engine.start()
        defer { engine.stop() }
        player.scheduleFile(input, at: nil)
        player.play()

        let output = try AVAudioFile(forWriting: destination, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount, AVEncoderBitRateKey: 192_000,
        ])
        defer { output.close() }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat,
                                            frameCapacity: engine.manualRenderingMaximumFrameCount) else {
            throw FocaError.message(String(localized: "Não foi possível preparar o áudio para remover o ruído."))
        }
        // O filtro atrasa o som (uns 0,13 s): renderiza esse tanto a mais e joga fora o começo, para a voz continuar
        // em sincronia com a boca.
        let lag = AVAudioFramePosition((isolation.auAudioUnit.latency * format.sampleRate).rounded())
        let total = input.length + lag
        while engine.manualRenderingSampleTime < total {
            try Task.checkCancellation()
            let at = engine.manualRenderingSampleTime
            let status = try engine.renderOffline(min(AVAudioFrameCount(total - at), buffer.frameCapacity), to: buffer)
            guard status == .success || status == .insufficientDataFromInputNode else {
                throw FocaError.message(String(localized: "O macOS não conseguiu remover o ruído do microfone."))
            }
            let skip = Int(min(max(0, lag - at), AVAudioFramePosition(buffer.frameLength)))
            guard skip < buffer.frameLength else { continue }
            if skip > 0, let channels = buffer.floatChannelData {
                let kept = Int(buffer.frameLength) - skip
                for c in 0..<Int(format.channelCount) { channels[c].update(from: channels[c] + skip, count: kept) }
                buffer.frameLength = AVAudioFrameCount(kept)
            }
            try output.write(from: buffer)
        }
    }
}
