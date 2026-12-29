import AVFoundation
import Synchronization

// CONTRATO usado pelo editor: nomes e assinaturas ficam; a implementação é da renderização.

/// O vídeo editado, pronto para tocar ou exportar: cortes, áudio misturado e cada frame montado
/// com fundo, zoom, cursor e câmera. O editor toca com AVPlayer e a exportação usa o mesmo objeto,
/// então o preview sai igual ao arquivo.
final class EditedVideo: @unchecked Sendable {  // lets nunca mexidos depois do init (a composition inclusive); o que muda (preview, face, mixagem) fica em Mutex
    let composition: AVComposition
    /// A composição de vídeo do preview. Muda quando `update` troca a proporção ou a resolução; nesse
    /// caso o editor precisa de um `playerItem()` novo para ver o tamanho novo.
    var videoComposition: AVVideoComposition { preview.withLock { $0 } }
    /// A mixagem de áudio atual: o player e o Exporter leem daqui, então o arquivo sai com o volume que se ouve.
    var audioMix: AVAudioMix? { mixed.withLock { $0 } }

    let state: RenderStateBox
    /// As edições do estado de agora (a última `update`).
    var edits: Edits { latest.withLock { $0 } }
    let timeline: Timeline
    private let info: RecordingInfo
    private let events: [InputEvent]
    private let sprites: [String: CursorSprite]
    private let packs: [URL]  // onde achar o pacote de cursor escolhido: a cópia do projeto e, no estilo de outro vídeo, a biblioteca
    private let clickPacks: [URL]  // o mesmo para o pacote de efeito de clique
    private let screenTrack: CMPersistentTrackID
    private let cameraTrack: CMPersistentTrackID?
    private let presenterTrack: PresenterTrack?
    private let backgroundTrack: (id: CMPersistentTrackID, transform: CGAffineTransform)?
    private let transitionTrack: (id: CMPersistentTrackID, ranges: [TimeRange])?
    private let inputs: [AudioInput]
    private let made: Edits  // as edições com que a composição foi montada: os índices de `inputs` valem para elas
    private let latest: Mutex<Edits>
    private let mixed: Mutex<AVAudioMix?>
    private let face: Mutex<FacePath?>  // pode chegar depois de montado: a análise da câmera roda em segundo plano
    private let voice: Mutex<VoicePulse?>  // a voz medida para o orbe; lida em segundo plano na primeira vez que o orbe liga
    private let voiceURL: URL?  // o microfone gravado; nil sem microfone
    private let voiceAsked = Atomic(false)
    private let preview: Mutex<AVVideoComposition>
    /// Pedidos de estado novo: o último ainda não montado, se há uma montagem em segundo plano rodando, e a ordem de cada
    /// pedido, para um estado velho que terminou depois nunca tomar o lugar de um mais novo.
    private let building = Mutex(Building())
    private struct Building { var running = false; var pending: (edits: Edits, order: Int)?; var order = 0; var applied = 0 }
    private let previewKey: Mutex<PreviewKey>
    private struct PreviewKey: Equatable { var aspect: FrameStyle.Aspect; var resolution: Int; var fps: Int }

    /// Uma entrada da mixagem: a trilha da composição e de onde o volume dela vem em `Edits` (sound = índice em
    /// `edits.sounds`).
    struct AudioInput: Sendable {
        var track: CMPersistentTrackID
        var source: Source
        var start = 0.0
        var end: Double
        enum Source: Sendable { case system, voice, sound(Int) }
    }

    private init(composition: AVComposition, inputs: [AudioInput], info: RecordingInfo, events: [InputEvent],
                 edits: Edits, sprites: [String: CursorSprite], packs: [URL], clickPacks: [URL], screenTrack: CMPersistentTrackID,
                 cameraTrack: CMPersistentTrackID?, presenterTrack: PresenterTrack?, backgroundTrack: (id: CMPersistentTrackID, transform: CGAffineTransform)?,
                 transitionTrack: (id: CMPersistentTrackID, ranges: [TimeRange])?,
                 face: FacePath?, voiceURL: URL?, previous: RenderState?) {
        self.composition = composition
        self.inputs = inputs
        made = edits
        latest = Mutex(edits)
        mixed = Mutex(Self.mix(inputs, edits: edits, hasCamera: info.hasCamera))
        self.info = info
        self.events = events
        self.sprites = sprites
        self.packs = packs
        self.clickPacks = clickPacks
        self.screenTrack = screenTrack
        self.cameraTrack = cameraTrack
        self.presenterTrack = presenterTrack
        self.backgroundTrack = backgroundTrack
        self.transitionTrack = transitionTrack
        self.face = Mutex(face)
        self.voiceURL = voiceURL
        voice = Mutex(previous?.voice)
        timeline = Timeline(keep: edits.keep)
        // `previous`: o estado do vídeo de antes de um corte. Cursor, câmera e cenas estão em tempo da gravação e não
        // mudam com os cortes: vêm prontos, em vez de simular o vídeo inteiro de novo.
        state = RenderStateBox(RenderState(info: info, events: events, edits: edits, sprites: sprites, packs: packs, clickPacks: clickPacks,
                                           previous: previous, face: face, voice: previous?.voice))
        let key = PreviewKey(aspect: edits.frame.aspect, resolution: edits.export.resolution.rawValue, fps: edits.export.fps)
        previewKey = Mutex(key)
        preview = Mutex(AVVideoComposition())
        preview.withLock { $0 = makeVideoComposition(previewSize(key), fps: key.fps, state: state) }
        askVoice(edits)
    }

    /// Volume de um trecho de `start` a `end` (tempo editado): sobe do zero nos primeiros `fadeIn` segundos, desce
    /// até o zero nos últimos `fadeOut` e fica mudo em `muted` (a fonte desligada naqueles trechos).
    static func fade(_ parameters: AVMutableAudioMixInputParameters, volume: Double, start: Double, end: Double,
                     in fadeIn: Double, out fadeOut: Double, muted: [TimeRange] = [], steps: [(start: Double, volume: Double)] = []) {
        let t = { (seconds: Double) in CMTime(seconds: seconds, preferredTimescale: 60000) }
        let points = volumeCurve(volume: volume, start: start, end: end, fadeIn: fadeIn, fadeOut: fadeOut, muted: muted, steps: steps)
        parameters.setVolume(points.first?.v ?? Float(volume), at: .zero)
        for (a, b) in zip(points, points.dropFirst()) where a.v != b.v {
            parameters.setVolumeRamp(fromStartVolume: a.v, toEndVolume: b.v, timeRange: CMTimeRange(start: t(a.t), end: t(b.t)))
        }
    }

    /// Os pontos da curva de volume, em ordem de tempo; entre dois pontos o volume vai em linha reta. Os mudos entram
    /// e saem em `ramp` segundos, para o som não estalar. `steps`: o volume de cada trecho a partir de onde ele começa
    /// (tempo editado), no lugar de `volume`; muda numa rampa de `ramp` segundos antes da emenda.
    static func volumeCurve(volume: Double, start: Double, end: Double, fadeIn: Double, fadeOut: Double,
                            muted: [TimeRange], steps: [(start: Double, volume: Double)] = [], ramp: Double = 0.03) -> [(t: Double, v: Float)] {
        let fadeIn = min(fadeIn, end - start), fadeOut = min(fadeOut, end - start - fadeIn)
        func base(_ t: Double) -> Double {
            var v = steps.last { $0.start <= t + 1e-9 }?.volume ?? volume
            if fadeIn > 0, t < start + fadeIn { v *= (t - start) / fadeIn }
            if fadeOut > 0, t > end - fadeOut { v *= (end - t) / fadeOut }
            return max(0, v)
        }
        func gate(_ t: Double) -> Double {
            muted.map { r in r.contains(t) || t == r.end ? 0 : min(1, min(abs(t - r.start), abs(t - r.end)) / ramp) }.min() ?? 1
        }
        var times = [start, start + fadeIn, end - fadeOut, end]
        for r in muted { times += [r.start - ramp, r.start, r.end, r.end + ramp] }
        for step in steps.dropFirst() { times += [step.start - ramp, step.start] }
        let sorted = Set(times.map { min(max($0, start), end) }).sorted()
        return sorted.map { (t: $0, v: Float(base($0) * gate($0))) }
    }

    /// A mixagem de `inputs` com o volume, o fade e o mudo de `edits`; nil sem nenhuma entrada.
    static func mix(_ inputs: [AudioInput], edits: Edits, hasCamera: Bool) -> AVAudioMix? {
        guard !inputs.isEmpty else { return nil }
        let narration = inputs.compactMap { input -> TimeRange? in
            guard case .sound(let i) = input.source, edits.sounds[i].presenter?.usesAudio == true else { return nil }
            return TimeRange(start: input.start, end: input.end)
        }
        let mixes = inputs.map { input in
            let parameters = AVMutableAudioMixInputParameters()
            parameters.trackID = input.track
            let a = edits.audio
            switch input.source {
            case .system:
                fade(parameters, volume: a.systemVolume, start: input.start, end: input.end, in: a.fadeIn, out: a.fadeOut,
                     muted: edits.offPieces(.system, hasCamera: hasCamera), steps: edits.volumeSteps(.system))
            case .voice:  // a dublagem toca nesta trilha: o mudo da voz cala as duas
                fade(parameters, volume: a.microphoneVolume, start: input.start, end: input.end, in: a.fadeIn, out: a.fadeOut,
                     muted: edits.offPieces(.microphone, hasCamera: hasCamera) + narration, steps: edits.volumeSteps(.microphone))
            case .sound(let i):
                let c = edits.sounds[i]
                // Uma fala gerada termina no último som da letra: sem um respiro, o bloco acaba num corte seco (ou estala).
                let voice = c.language == nil ? 0 : 1.0
                fade(parameters, volume: c.volume, start: input.start, end: input.end,
                     in: max(c.fadeIn, 0.01 * voice), out: max(c.fadeOut, 0.06 * voice), muted: c.language == nil ? [] : narration)
            }
            return parameters
        }
        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = mixes
        return audioMix
    }

    /// Volume, fade e o som desligado por trecho só mudam a mixagem. Da transição de cada emenda só pede trilha nova quem passa a misturar os dois trechos ou deixa de misturar.
    static func needsRebuild(from old: Edits, to new: Edits) -> Bool {
        func normalized(_ e: Edits) -> Edits {
            var e = e
            e.audio.systemVolume = 0; e.audio.microphoneVolume = 0; e.audio.fadeIn = 0; e.audio.fadeOut = 0
            for i in e.sounds.indices { e.sounds[i].volume = 0; e.sounds[i].fadeIn = 0; e.sounds[i].fadeOut = 0 }
            for i in e.keep.indices {
                e.keep[i].sources = [:]  // ligar ou desligar uma fonte num trecho só muda a mixagem e o plano
                e.keep[i].volumes = [:]  // idem o volume do trecho
                e.keep[i].still = false  // idem a marca de tela parada, quando o trecho já era inteiro dela
                e.keep[i].transition = e.keep[i].transition.blends ? .dissolve : .none
                e.keep[i].transitionDuration = 0
            }
            return e
        }
        let a = normalized(old), b = normalized(new)
        return a.keep != b.keep || a.audio != b.audio || a.sounds != b.sounds || a.backgroundVideo != b.backgroundVideo
    }

    /// Como o vídeo de fundo, de `length` segundos, preenche `total` segundos do vídeo editado: o começo dele a cada volta, e
    /// a última só até o fim. Tudo em tempo editado, então os cortes e as velocidades não o mexem: igual no editor e na exportação.
    static func loopPieces(length: Double, total: Double) -> [(at: Double, duration: Double)] {
        guard length > 0, total > 0 else { return [] }
        return stride(from: 0.0, to: total, by: length).map { (at: $0, duration: min(length, total - $0)) }
    }

    /// O rosto achado na câmera, para o corte ir atrás dele; vale a partir do próximo quadro.
    /// `edits`: as atuais de quem chama; sem elas, as mais novas que o vídeo recebeu (quem esperou uma análise longa
    /// teria uma cópia velha e desfaria o que mudou nesse meio-tempo).
    func setFace(_ path: FacePath?, edits: Edits? = nil) {
        face.withLock { $0 = path }
        update(edits ?? self.edits)
    }

    /// Com o orbe escolhido, a voz medida antes de seguir (a exportação espera por ela); vale a partir do próximo quadro.
    func prepareVoice() async {
        guard edits.presenter(info) == .orb, let voiceURL, voice.withLock({ $0 == nil }) else { return }
        let pulse = await VoicePulse.load(voiceURL)
        voice.withLock { $0 = pulse }
        // Remonta com as edições mais novas, sem escrevê-las: `update` com uma cópia lida antes desfaria uma edição feita
        // enquanto a voz carregava. Com cortes à espera da remontagem, ela traz a voz; com um pedido na fila, ele também.
        guard !Self.needsRebuild(from: made, to: edits) else { return }
        guard let order = building.withLock({ b -> Int? in
            guard b.pending == nil else { return nil }
            b.order += 1
            return b.order
        }) else { return }
        install(makeState(edits), order: order)
    }

    /// Pede a voz em segundo plano, uma vez, quando o orbe é escolhido: o editor não espera por ela.
    private func askVoice(_ edits: Edits) {
        guard edits.presenter(info) == .orb, voiceURL != nil, voice.withLock({ $0 == nil }),
              !voiceAsked.exchange(true, ordering: .relaxed) else { return }
        Task.detached(priority: .utility) { [self] in
            AudioOrb.warmUp()  // compila o shader antes: senão o primeiro quadro com o orbe travava
            await prepareVoice()
        }
    }

    /// Os arquivos já abertos, pelo caminho e a data: remontar depois de um corte reaproveita o que o AVFoundation já
    /// leu (trilhas, duração) em vez de abrir e analisar de novo a tela, a câmera e os áudios. Outra data é arquivo novo
    /// (a voz limpa refeita, uma dublagem trocada).
    private static let assets = Mutex<[String: AVURLAsset]>([:])

    /// Fecha os arquivos guardados (o Foca voltou para a barra de menus, sem janelas).
    static func dropOpenedFiles() { assets.withLock { $0.removeAll() } }

    private static func opened(_ url: URL) -> AVURLAsset {
        let date = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let key = "\(url.path)|\(date)"
        return assets.withLock { cache in
            if let known = cache[key] { return known }
            if cache.count >= 32 { cache = [:] }  // abas de várias gravações: não cresce sem fim
            let asset = AVURLAsset(url: url)
            cache[key] = asset
            return asset
        }
    }

    /// O vídeo com outras edições, com `face` ou o rosto que este já tem.
    func making(_ edits: Edits, project: Project, face new: FacePath? = nil) async throws -> EditedVideo {
        try await Self.make(project: project, info: info, events: events, edits: edits, face: new ?? face.withLock { $0 }, previous: state.current)
    }

    static func make(project: Project, info: RecordingInfo, events: [InputEvent], edits: Edits,
                     face: FacePath? = nil, previous: RenderState? = nil) async throws -> EditedVideo {
        let timeline = Timeline(keep: edits.keep)
        guard timeline.duration > 0 else { throw FocaError.message(String(localized: "Não sobrou nenhum trecho do vídeo depois dos cortes.")) }
        let composition = AVMutableComposition()
        let screen = opened(project.screenURL)
        guard let screenVideo = try await screen.loadTracks(withMediaType: .video).first else {
            throw FocaError.message(String(localized: "A gravação da tela não tem vídeo."))
        }

        /// Escala o que acabou de entrar em `at` (duração `source`, na gravação) para tocar em `speed`×. O fim é calculado e
        /// subtraído, em vez de arredondar a duração sozinha, para o pedaço seguinte começar exatamente onde este termina.
        func retime(_ target: AVMutableCompositionTrack, at: Double, source: CMTime, speed: Double) {
            guard speed != 1 else { return }
            let start = CMTime(seconds: at, preferredTimescale: 60000)
            let end = CMTime(seconds: at + source.seconds / speed, preferredTimescale: 60000)
            target.scaleTimeRange(CMTimeRange(start: start, duration: source), toDuration: end - start)
        }

        /// Copia os trechos mantidos de `track` para uma trilha nova da composição, na mesma ordem. `delay`: o
        /// arquivo começa esses segundos depois da gravação (a dublagem ajustada à mão).
        func insert(_ track: AVAssetTrack, of asset: AVAsset, delay: Double = 0) async throws -> AVMutableCompositionTrack? {
            let length = try await asset.load(.duration)
            guard let target = composition.addMutableTrack(withMediaType: track.mediaType,
                                                           preferredTrackID: kCMPersistentTrackID_Invalid)
            else { return nil }
            do {
                for (file, at) in timeline.segments(delay: delay) {
                    let start = CMTime(seconds: file.start, preferredTimescale: 60000)
                    let duration = CMTime(seconds: file.duration, preferredTimescale: 60000)
                    // Câmera e microfone podem terminar um pouco antes da tela: o que falta fica vazio.
                    let available = CMTimeMinimum(duration, CMTimeMaximum(.zero, length - start))
                    if available > .zero {
                        try target.insertTimeRange(CMTimeRange(start: start, duration: available), of: track,
                                                   at: CMTime(seconds: at, preferredTimescale: 60000))
                        // Só o que acabou de entrar: os pedaços seguem em ordem, nada que já estava se desloca.
                        retime(target, at: at, source: available, speed: file.speed)
                    }
                }
            } catch {
                composition.removeTrack(target)  // sem sobrar trilha vazia
                throw error
            }
            return target
        }

        guard let video = try await insert(screenVideo, of: screen) else {
            throw FocaError.message(String(localized: "Não foi possível montar o vídeo editado."))
        }
        // Efeitos que misturam os dois trechos (`Transition.blends`): uma 2ª trilha da tela com as sobras de cada emenda: o fim do trecho de antes continua depois dela e
        // o começo do de depois começa antes, meia transição longa de cada lado (até o meio do caminho para a emenda
        // vizinha). Sem sobra de um dos lados (ponta da gravação), fica vazio e o compositor escurece. A duração do vídeo não muda.
        var transitionTrack: (id: CMPersistentTrackID, ranges: [TimeRange])?
        let seams = timeline.seams
        if seams.contains(where: \.transition.blends),
           let target = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let length = try await screen.load(.duration).seconds, half = TimeRange.longestTransition / 2
            let t = { (seconds: Double) in CMTime(seconds: seconds, preferredTimescale: 60000) }
            var ranges: [TimeRange] = []
            for (i, seam) in seams.enumerated() where seam.transition.blends {
                let lo = max(seam.at - half, i > 0 ? (seams[i - 1].at + seam.at) / 2 : 0)
                let hi = min(seam.at + half, i + 1 < seams.count ? (seam.at + seams[i + 1].at) / 2 : timeline.duration)
                // As sobras tocam na velocidade do trecho a que pertencem: a fonte vai de `edited × velocidade`.
                let pieces = [(at: lo, from: seam.start - (seam.at - lo) * seam.speedAfter, to: seam.start, speed: seam.speedAfter, edited: seam.at - lo),
                              (at: seam.at, from: seam.end, to: seam.end + (hi - seam.at) * seam.speedBefore, speed: seam.speedBefore, edited: hi - seam.at)]
                // Sem sobra de um dos lados, a emenda inteira escurece: metade misturando e metade no preto dá um salto.
                guard pieces.allSatisfy({ $0.from >= 0 && $0.to <= length && $0.to > $0.from }) else { continue }
                for piece in pieces {
                    let source = CMTimeRange(start: t(piece.from), end: t(piece.to))
                    try target.insertTimeRange(source, of: screenVideo, at: t(piece.at))
                    retime(target, at: piece.at, source: source.duration, speed: piece.speed)
                    ranges.append(TimeRange(start: piece.at, end: piece.at + piece.edited))
                }
            }
            transitionTrack = (target.trackID, ranges)
        }
        // O vídeo de fundo: uma trilha só de vídeo (mudo: o áudio dele nunca entra), repetida até o fim do vídeo editado. Que
        // não abre, ou sem vídeo dentro, fica o fundo de reserva.
        var backgroundTrack: (id: CMPersistentTrackID, transform: CGAffineTransform)?
        if let url = edits.backgroundVideo, FileManager.default.fileExists(atPath: url.path) {
            let asset = opened(url)
            if let track = try? await asset.loadTracks(withMediaType: .video).first,
               // O tempo da imagem, não o do arquivo: um áudio mais longo deixaria um buraco a cada volta.
               let (range, transform) = try? await track.load(.timeRange, .preferredTransform), range.duration.seconds > 0.1,
               let target = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
                do {
                    for piece in Self.loopPieces(length: range.duration.seconds, total: timeline.duration) {
                        try target.insertTimeRange(CMTimeRange(start: range.start, duration: CMTime(seconds: piece.duration, preferredTimescale: 60000)),
                                                   of: track, at: CMTime(seconds: piece.at, preferredTimescale: 60000))
                    }
                    backgroundTrack = (target.trackID, transform)
                } catch {
                    composition.removeTrack(target)
                }
            }
        }
        var inputs: [AudioInput] = []
        for track in try await screen.loadTracks(withMediaType: .audio) {
            if let audio = try await insert(track, of: screen) {
                inputs.append(AudioInput(track: audio.trackID, source: .system, end: timeline.duration))
            }
        }
        var cameraTrack: CMPersistentTrackID?
        if FileManager.default.fileExists(atPath: project.cameraURL.path) {
            let camera = opened(project.cameraURL)
            if let track = try await camera.loadTracks(withMediaType: .video).first {
                cameraTrack = try await insert(track, of: camera)?.trackID
            }
        }
        // A voz: a dublagem escolhida (se o arquivo ainda existe) no lugar do microfone, no mesmo volume. Com blocos de
        // voz desse idioma na linha do tempo, a voz são eles (entram em `sounds`): nem microfone nem arquivo de `dubs/`.
        let voiceBlocks = edits.audio.voice.map(edits.voiceLanguages.contains) ?? false
        let dub = edits.audio.voice.flatMap { project.dubs()[$0] }
        let microphoneFile = project.microphone(denoised: edits.audio.denoise, normalized: edits.audio.normalize)
        func addVoice(_ voice: URL, delay: Double) async throws {
            guard FileManager.default.fileExists(atPath: voice.path) else { return }
            let microphone = opened(voice)
            for track in try await microphone.loadTracks(withMediaType: .audio) {
                if let audio = try await insert(track, of: microphone, delay: delay) {
                    inputs.append(AudioInput(track: audio.trackID, source: .voice, end: timeline.duration))
                }
            }
        }
        if !voiceBlocks {
            if let dub {
                // Dublagem ilegível: fica a voz original, sem atraso.
                do { try await addVoice(dub, delay: edits.audio.voiceOffset) } catch { try await addVoice(microphoneFile, delay: 0) }
            } else {
                try await addVoice(microphoneFile, delay: 0)
            }
        }
        let presenters = await PresenterTrack.make(edits, project: project, duration: timeline.duration, composition: composition)
        // Músicas e efeitos importados: no tempo do vídeo editado, cortados no fim dele.
        for (i, clip) in edits.sounds.enumerated() where edits.plays(clip) {
            if let presenter = clip.presenter {
                guard presenter.usesAudio, presenters?.pieces.contains(where: { $0.index == i }) == true else { continue }
            }
            let url = project.mediaFolder.appending(path: clip.file)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            // Um clipe ilegível some do vídeo em vez de impedir de abrir a gravação.
            do {
                let asset = opened(url)
                guard let track = try await asset.loadTracks(withMediaType: .audio).first else { continue }
                let length = min(clip.length, try await asset.load(.duration).seconds - clip.offset, timeline.duration - clip.start)
                guard length > 0,
                      let target = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
                else { continue }
                do {
                    try target.insertTimeRange(CMTimeRange(start: CMTime(seconds: clip.offset, preferredTimescale: 60000),
                                                           duration: CMTime(seconds: length, preferredTimescale: 60000)),
                                               of: track, at: CMTime(seconds: clip.start, preferredTimescale: 60000))
                } catch {
                    composition.removeTrack(target)
                    throw error
                }
                inputs.append(AudioInput(track: target.trackID, source: .sound(i), start: clip.start, end: clip.start + length))
            } catch { continue }
        }
        var sprites: [String: CursorSprite] = [:]
        for cursor in info.cursors {
            sprites[cursor.id] = CursorSprite.load(cursor, from: project.cursorsFolder)
        }
        return EditedVideo(composition: composition, inputs: inputs, info: info, events: events, edits: edits,
                           sprites: sprites,
                           packs: [project.cursorPacksFolder, CursorPack.folder()],
                           clickPacks: [project.clickPacksFolder, ClickPack.folder()], screenTrack: video.trackID, cameraTrack: cameraTrack,
                           presenterTrack: presenters, backgroundTrack: backgroundTrack, transitionTrack: transitionTrack, face: face,
                           voiceURL: info.hasMicrophone ? project.microphoneURL : nil, previous: previous)
    }

    /// Aplica mudanças de estilo, zoom, cursor e câmera sem refazer a composição; valem a partir
    /// do próximo frame. O que `needsRebuild` aponta (cortes, áudios, dissolver) pede `make` de novo; volume, fade e mudo
    /// só refazem a mixagem.
    /// Se a mixagem precisa ser refeita: volume, fade, sons, mudos ou trechos mudaram (num arrasto de zoom, não).
    private func remixes(from old: Edits, to new: Edits) -> Bool {
        old.audio != new.audio || old.sounds != new.sounds || old.keep != new.keep || old.shown != new.shown
    }

    func update(_ edits: Edits) {
        let old = latest.withLock { previous in defer { previous = edits }; return previous }
        askVoice(edits)
        // Comparar com `made` (não com a edição anterior) garante que os índices de `inputs` ainda são os mesmos clipes.
        // Com cortes pendentes, o estado novo teria outros trechos que a composição montada: legenda, troca de câmera e
        // dissolver cairiam fora do lugar até a remontagem, que traz tudo junto.
        guard !Self.needsRebuild(from: made, to: edits) else { return }
        if remixes(from: old, to: edits) { mixed.withLock { $0 = Self.mix(inputs, edits: edits, hasCamera: info.hasCamera) } }
        let order = building.withLock { b -> Int in
            b.order += 1
            b.pending = nil  // este é mais novo que qualquer pedido na fila
            return b.order
        }
        install(makeState(edits), order: order)
        let key = PreviewKey(aspect: edits.frame.aspect, resolution: edits.export.resolution.rawValue, fps: edits.export.fps)
        guard previewKey.withLock({ $0 }) != key else { return }
        previewKey.withLock { $0 = key }
        let video = makeVideoComposition(previewSize(key), fps: key.fps, state: state)
        preview.withLock { $0 = video }
    }

    /// Como `update`, para o editor enquanto a pessoa mexe: a mixagem vale na hora e o estado (câmera, cursor, bolha,
    /// que simulam o vídeo inteiro) é montado fora do thread principal. Arrastando, os pedidos se juntam: monta-se só o
    /// último. `ready` roda no thread principal quando o estado novo entra em vigor (para redesenhar o quadro parado).
    /// Proporção, resolução e fps mudam a composição de vídeo: para elas, `update`.
    func updateSoon(_ edits: Edits, ready: @escaping @MainActor @Sendable () -> Void) {
        let old = latest.withLock { previous in defer { previous = edits }; return previous }
        askVoice(edits)
        guard !Self.needsRebuild(from: made, to: edits) else { return }
        if remixes(from: old, to: edits) { mixed.withLock { $0 = Self.mix(inputs, edits: edits, hasCamera: info.hasCamera) } }
        let start = building.withLock { b -> Bool in
            b.order += 1
            b.pending = (edits, b.order)
            guard !b.running else { return false }
            b.running = true
            return true
        }
        guard start else { return }
        Task.detached(priority: .userInitiated) { [self] in
            while let next = building.withLock({ b -> (edits: Edits, order: Int)? in
                guard let pending = b.pending else { b.running = false; return nil }
                b.pending = nil
                return pending
            }) {
                if install(makeState(next.edits), order: next.order) { await ready() }
            }
        }
    }

    private func makeState(_ edits: Edits) -> RenderState {
        RenderState(info: info, events: events, edits: edits, sprites: sprites, packs: packs, clickPacks: clickPacks, previous: state.current,
                    face: face.withLock { $0 }, voice: voice.withLock { $0 })
    }

    /// Põe `new` em uso se nenhum pedido mais novo já entrou. Devolve se entrou.
    @discardableResult
    private func install(_ new: RenderState, order: Int) -> Bool {
        building.withLock { b in
            guard order > b.applied else { return false }
            b.applied = order
            state.current = new
            return true
        }
    }

    /// Um item novo para o AVPlayer do editor, já com a composição de vídeo e a mixagem de áudio.
    @MainActor
    func playerItem() -> AVPlayerItem {
        let item = AVPlayerItem(asset: composition)
        item.videoComposition = videoComposition
        item.audioMix = audioMix
        item.seekingWaitsForVideoCompositionRendering = true
        item.audioTimePitchAlgorithm = .timeDomain  // o mais leve para fala em 1,5× e 2×: a troca de velocidade não trava
        return item
    }

    /// Uma mídia inválida ainda pode ser trocada no editor. A exportação precisa da imagem e da voz escolhidas.
    func validatePresenters() throws {
        for (i, clip) in made.sounds.enumerated() {
            guard let presenter = clip.presenter else { continue }
            let audio = inputs.contains { if case .sound(let index) = $0.source { index == i } else { false } }
            guard presenterTrack?.pieces.contains(where: { $0.index == i }) == true,
                  clip.span.end <= timeline.duration + 0.001, !presenter.usesAudio || audio else {
                throw FocaError.message(String(localized: "Confira o arquivo e o intervalo do apresentador: \(clip.file)"))
            }
        }
    }

    /// O tamanho da gravação, em pixels.
    var originalSize: CGSize { info.originalSize }

    /// Tamanho do vídeo exportado com a resolução `resolution` e a proporção atual.
    func outputSize(resolution: Int) -> CGSize {
        RenderLayout.outputSize(resolution: resolution, aspect: state.current.frame.aspect, original: info.originalSize)
    }

    /// Tamanho do vídeo exportado com `settings` e a proporção atual (o do GIF vem do `GIFFit`).
    func outputSize(_ settings: ExportSettings) -> CGSize {
        RenderLayout.outputSize(settings, aspect: state.current.frame.aspect, original: info.originalSize)
    }

    /// Composição de vídeo para exportar: tamanho e fps próprios e uma cópia do estado atual, para
    /// mudanças no editor durante a exportação não entrarem no meio do arquivo.
    func exportVideoComposition(size: CGSize, fps: Int, maximumQuality: Bool = false) -> AVVideoComposition {
        makeVideoComposition(size, fps: fps, state: RenderStateBox(state.current, maximumQuality: maximumQuality))
    }

    /// O quadro final no instante `t` do vídeo editado, no tamanho da exportação em `resolution`: o que o editor copia
    /// e o `foca frame` salva.
    func still(atEdited t: Double, resolution: Int) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: composition)
        generator.videoComposition = exportVideoComposition(size: outputSize(resolution: resolution), fps: 30,
                                                            maximumQuality: state.current.maximumQuality)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        // No fim exato não há quadro: pega o último.
        let last = max(0, composition.duration.seconds - 1.0 / 60)
        return try await generator.image(at: CMTime(seconds: min(max(t, 0), last), preferredTimescale: 600)).image
    }

    // O preview não precisa passar de 1080p: o layout é o mesmo em qualquer resolução.
    private func previewSize(_ key: PreviewKey) -> CGSize {
        RenderLayout.outputSize(resolution: key.resolution == 0 ? 1080 : min(key.resolution, 1080), aspect: key.aspect,
                                original: info.originalSize)
    }

    private func makeVideoComposition(_ size: CGSize, fps: Int, state: RenderStateBox) -> AVVideoComposition {
        let video = AVMutableVideoComposition()
        video.customVideoCompositorClass = info.hasAlpha ? FocaAlphaCompositor.self : FocaCompositor.self
        video.renderSize = size
        video.frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(fps, 1)))
        video.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        // A curva é a da captura, mesmo quando a pessoa escolhe outra qualidade para o MP4.
        video.colorTransferFunction = info.maximumQuality ? AVVideoTransferFunction_IEC_sRGB : AVVideoTransferFunction_ITU_R_709_2
        video.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        video.instructions = [RenderInstruction(timeRange: CMTimeRange(start: .zero, duration: composition.duration),
                                                screenTrack: screenTrack, cameraTrack: cameraTrack, presenterTrack: presenterTrack, backgroundTrack: backgroundTrack,
                                                transitionTrack: transitionTrack, timeline: timeline, state: state)]
        return video
    }
}
