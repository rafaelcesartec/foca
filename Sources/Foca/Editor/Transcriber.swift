import AVFoundation
import Speech

/// Transcreve a fala da gravação no próprio Mac (macOS 26+), sem internet nem serviço externo, em frases
/// curtas com o tempo de cada uma.
enum Transcriber {
    /// Idiomas da fala oferecidos no editor, com o nome mostrado.
    static let languages: [(id: String, name: String)] = [("pt-BR", String(localized: "Português")), ("en-US", String(localized: "Inglês")), ("es-ES", String(localized: "Espanhol"))]

    /// O idioma do Mac, se for um dos oferecidos; senão, português.
    static var defaultLanguage: String {
        languages.first { Locale.current.identifier.hasPrefix($0.id.prefix(2)) }?.id ?? "pt-BR"
    }

    static func name(of language: String) -> String {
        languages.first { $0.id == language || $0.id.hasPrefix(language + "-") }?.name
            ?? Locale.current.localizedString(forIdentifier: language)?.capitalized ?? language
    }

    /// `progress` vai de 0 a 1 pelo trecho da fala já reconhecido. Cancelar a tarefa para a leitura e o reconhecimento.
    @available(macOS 26, *)
    @concurrent
    static func transcribe(_ project: Project, info: RecordingInfo, language: String,
                           progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> [Caption] {
        let sources = try recordingSources(project, info: info)
        guard sources.count == 2 else {
            return await tagSources(try await transcribe(sources: sources, duration: info.duration, language: language, progress: progress),
                                    project: project, info: info)
        }
        // As duas fontes, uma de cada vez: a transcrição da mistura engoliria uma fala sob a outra. Uma sem fala não
        // derruba a outra.
        let microphone = try await speech([sources[0]], duration: info.duration, language: language) { progress($0 / 2) }
        let system = try await speech([sources[1]], duration: info.duration, language: language) { progress(0.5 + $0 / 2) }
        guard !microphone.isEmpty || !system.isEmpty else { throw noSpeech(language) }
        return Captions.merged(microphone: microphone, system: system)
    }

    private static func noSpeech(_ language: String) -> FocaError {
        FocaError.message(String(localized: "Nenhuma fala encontrada em \(name(of: language))."))
    }

    /// Marca cada frase com a fonte mais alta durante ela (a transcrição é da mistura). Só com uma fonte, é ela. Se ler o
    /// volume falhar, as frases ficam sem fonte: a transcrição não falha por isso.
    static func tagSources(_ lines: [Caption], project: Project, info: RecordingInfo) async -> [Caption] {
        guard info.hasMicrophone || info.hasSystemAudio else { return lines }
        var tagged = lines
        if !(info.hasMicrophone && info.hasSystemAudio) {
            for i in tagged.indices { tagged[i].source = info.hasMicrophone ? .microphone : .system }
            return tagged
        }
        let window = 0.05
        guard let microphone = try? await AudioLevels.rms(of: project.microphone(denoised: true), window: window),
              let system = try? await AudioLevels.rms(of: project.screenURL, window: window) else { return lines }
        for i in tagged.indices {
            tagged[i].source = Caption.louder(start: tagged[i].start, end: tagged[i].end, microphone: microphone, system: system, window: window)
        }
        return tagged
    }

    /// Transcreve os áudios `sources`, que começam no segundo 0 da gravação.
    @available(macOS 26, *)
    @concurrent
    static func transcribe(sources: [URL], duration: Double, language: String,
                           progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> [Caption] {
        let lines = try await speech(sources, duration: duration, language: language, progress: progress)
        guard !lines.isEmpty else { throw noSpeech(language) }
        return lines
    }

    /// As frases dos áudios `sources`, vazias se não há fala.
    @available(macOS 26, *)
    @concurrent
    private static func speech(_ sources: [URL], duration: Double, language: String,
                               progress: @escaping @Sendable (Double) -> Void) async throws -> [Caption] {
        let locale = try await supportedLocale(language)
        let audio = try await speechAudio(sources)
        defer { try? FileManager.default.removeItem(at: audio) }
        return lines(from: try await recognize(audio, locale: locale, language: language, duration: duration, progress: progress).words)
    }

    @available(macOS 26, *)
    private static func supportedLocale(_ language: String) async throws -> Locale {
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: language)) else {
            throw FocaError.message(String(localized: "O Mac não transcreve \(name(of: language))."))
        }
        return locale
    }

    /// As palavras do arquivo de áudio (PCM) e a confiança média do reconhecimento, de 0 a 1.
    @available(macOS 26, *)
    private static func recognize(_ audio: URL, locale: Locale, language: String, duration: Double,
                                  progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> (words: [Word], confidence: Double) {
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [],
                                            attributeOptions: [.audioTimeRange, .transcriptionConfidence])
        do {
            // O modelo do idioma vem do sistema; na primeira vez, o macOS baixa.
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await request.downloadAndInstall()
            }
        } catch {
            throw FocaError.message(String(localized: "Não foi possível baixar o reconhecimento de \(name(of: language)): \(error.localizedDescription)"))
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        async let result = collect(transcriber, duration: duration, progress: progress)
        let file = try AVAudioFile(forReading: audio)
        try await withTaskCancellationHandler {
            if let end = try await analyzer.analyzeSequence(from: file) {
                try await analyzer.finalizeAndFinish(through: end)
            } else {
                await analyzer.cancelAndFinishNow()
            }
        } onCancel: {
            Task { await analyzer.cancelAndFinishNow() }
        }
        let collected = try await result
        try Task.checkCancellation()
        return collected
    }

    @available(macOS 26, *)
    private static func collect(_ transcriber: SpeechTranscriber, duration: Double,
                                progress: @Sendable (Double) -> Void) async throws -> (words: [Word], confidence: Double) {
        var words: [Word] = []
        var confidences: [Double] = []
        for try await result in transcriber.results {
            try Task.checkCancellation()
            for run in result.text.runs {
                guard let range = run[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self] else { continue }
                let text = String(result.text[run.range].characters).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { words.append(Word(text: text, start: range.start.seconds, end: range.end.seconds)) }
                if let confidence = run[AttributeScopes.SpeechAttributes.ConfidenceAttribute.self] { confidences.append(confidence) }
            }
            if let end = words.last?.end, duration > 0 { progress(min(end / duration, 1)) }
        }
        return (words, confidences.isEmpty ? 0 : confidences.reduce(0, +) / Double(confidences.count))
    }

    // MARK: Idioma da fala

    /// Os idiomas candidatos: os preferidos do Mac que o transcritor suporta (`supported`, na mesma ordem: o locale
    /// suportado de cada um, ou nil), sem repetir a língua (en-US e en-GB são uma só), no máximo 3.
    static func candidates(from supported: [String?]) -> [String] {
        var seen = Set<String>(), result: [String] = []
        for id in supported.compactMap({ $0 }) where seen.insert(String(id.prefix { $0 != "-" })).inserted { result.append(id) }
        return Array(result.prefix(3))
    }

    /// O idioma de maior confiança; no empate, o primeiro (o preferido do Mac).
    static func best(_ scores: [(language: String, confidence: Double)]) -> String? {
        scores.max { $0.confidence < $1.confidence }?.language
    }

    /// Descobre o idioma falado: com mais de um idioma preferido no Mac, transcreve uns 20 s a partir da primeira fala
    /// em cada um e fica com o de maior confiança média; com um só, não testa. Qualquer falha cai no padrão do Mac.
    @available(macOS 26, *)
    @concurrent
    static func detectLanguage(_ project: Project, info: RecordingInfo) async -> String {
        var supported: [String?] = []
        for id in Locale.preferredLanguages {
            supported.append(await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: id))?.identifier(.bcp47))
        }
        // Testar baixaria o modelo de cada candidato: só os já instalados entram; com menos de dois, vale o primeiro preferido.
        let installed = Set(await SpeechTranscriber.installedLocales.map { $0.identifier(.bcp47) })
        let candidates = candidates(from: supported.map { $0.flatMap { installed.contains($0) ? $0 : nil } })
        guard candidates.count > 1 else { return Self.candidates(from: supported).first ?? defaultLanguage }
        do {
            let sources = try recordingSources(project, info: info)
            // shortcut: procura a primeira fala só nos 5 primeiros minutos; se não achar, testa do começo.
            let head = try await speechAudio(sources, length: 300)
            defer { try? FileManager.default.removeItem(at: head) }
            let start = try await AudioLevels.rms(of: head, window: SilenceCuts.step)
            let first = Double(SilenceCuts.speech(start).firstIndex(of: true) ?? 0) * SilenceCuts.step
            let sample = try await speechAudio(sources, from: first, length: 20)
            defer { try? FileManager.default.removeItem(at: sample) }
            var scores: [(language: String, confidence: Double)] = []
            for language in candidates {
                let result = try await recognize(sample, locale: supportedLocale(language), language: language, duration: 20)
                scores.append((language, result.confidence))
            }
            return best(scores) ?? candidates[0]
        } catch {
            return candidates[0]
        }
    }

    /// A voz do microfone (a sem ruído, se já feita) e o áudio do sistema (um vídeo que toca na tela, uma chamada).
    private static func recordingSources(_ project: Project, info: RecordingInfo) throws -> [URL] {
        let sources = (info.hasMicrophone ? [project.microphone(denoised: true)] : []) + (info.hasSystemAudio ? [project.screenURL] : [])
        guard !sources.isEmpty else { throw FocaError.message(String(localized: "Esta gravação não tem áudio para transcrever.")) }
        return sources
    }

    /// Os áudios `sources` misturados: tudo o que se ouve vira legenda. Vira PCM mono num arquivo temporário, que o
    /// SpeechAnalyzer lê direto. Todos começam no primeiro quadro da gravação. `from` e `length` (segundos) pegam só um pedaço.
    @concurrent
    private static func speechAudio(_ sources: [URL], from: Double = 0, length: Double? = nil) async throws -> URL {
        let mix = AVMutableComposition()
        for url in sources {
            let asset = AVURLAsset(url: url)
            let length = try await asset.load(.duration)
            for track in try await asset.loadTracks(withMediaType: .audio) {
                try mix.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)?
                    .insertTimeRange(CMTimeRange(start: .zero, duration: length), of: track, at: .zero)
            }
        }
        let tracks = try await mix.loadTracks(withMediaType: .audio)
        guard !tracks.isEmpty else { throw FocaError.message(String(localized: "Não foi possível ler o áudio da gravação.")) }
        let reader = try AVAssetReader(asset: mix)
        if let length { reader.timeRange = CMTimeRange(start: CMTime(seconds: from, preferredTimescale: 600), duration: CMTime(seconds: length, preferredTimescale: 600)) }
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: true,
        ])
        reader.add(output)
        guard reader.startReading(),
              let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)
        else { throw FocaError.message(String(localized: "Não foi possível ler o áudio da gravação.")) }
        let url = FileManager.default.temporaryDirectory.appending(path: "foca-fala-\(UUID().uuidString).caf")
        let file = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        while let sample = output.copyNextSampleBuffer() {
            if Task.isCancelled {
                reader.cancelReading()
                try? FileManager.default.removeItem(at: url)
                throw CancellationError()
            }
            let frames = CMSampleBufferGetNumSamples(sample)
            guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else { continue }
            buffer.frameLength = AVAudioFrameCount(frames)
            guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(frames),
                                                               into: buffer.mutableAudioBufferList) == noErr else { continue }
            try file.write(from: buffer)
        }
        guard reader.status == .completed else {
            try? FileManager.default.removeItem(at: url)
            throw FocaError.message(String(localized: "Não foi possível ler o áudio da gravação: \(reader.error?.localizedDescription ?? String(localized: "erro desconhecido"))."))
        }
        return url
    }

    /// Junta as palavras em frases curtas para a tela: quebra no fim de frase, numa pausa de mais de 0,6 s, numa
    /// vírgula com a frase já na metade do tamanho, ou antes de passar de `maxCharacters` ou de `maxDuration`
    /// segundos. A palavra que fecha a frase pode passar um pouco, para não ficar sozinha na tela. Cada frase fica
    /// até a próxima começar (no máximo 0,4 s depois da última palavra), para a legenda não piscar.
    static func lines(from words: [Word], maxCharacters: Int = 42, maxDuration: Double = 4) -> [Caption] {
        func ends(_ word: Word, with marks: [String]) -> Bool { marks.contains { word.text.hasSuffix($0) } }
        var groups: [[Word]] = []
        for word in words.sorted(by: { $0.start < $1.start }) {
            if let current = groups.last, let last = current.last, let first = current.first {
                let text = current.map(\.text).joined(separator: " ")
                let endsSentence = ends(last, with: [".", "!", "?", "…"])
                let comma = ends(last, with: [",", ";", ":"]) && text.count >= maxCharacters / 2
                let limit = ends(word, with: [".", "!", "?", "…"]) ? maxCharacters + 12 : maxCharacters
                if !endsSentence, !comma, word.start - last.end <= 0.6, text.count + 1 + word.text.count <= limit,
                   word.end - first.start <= maxDuration + 1 {
                    groups[groups.count - 1].append(word)
                    continue
                }
            }
            groups.append([word])
        }
        return groups.enumerated().map { i, group in
            let next = i + 1 < groups.count ? groups[i + 1][0].start : .infinity
            return Caption(start: group[0].start, end: min(next, group[group.count - 1].end + 0.4),
                           text: group.map(\.text).joined(separator: " "), words: group)
        }
    }
}
