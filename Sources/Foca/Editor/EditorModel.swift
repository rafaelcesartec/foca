import AVFoundation
import Observation
import SwiftUI
import Synchronization

/// Estado de uma janela de editor: as edições, o vídeo montado a partir delas e o player.
@MainActor @Observable
final class EditorModel {
    enum State {
        case loading
        case failed(String)
        case ready(RecordingInfo)
        /// A aba fechou. O SwiftUI pode segurar a janela fechada; com a tela vazia, ele ao menos solta as vistas dela.
        case closed
    }

    let project: Project
    private(set) var title: String  // o título dado, ou a data da gravação
    // O arquivo é local: sem esperar encher o buffer, trocar a velocidade vale na hora em vez de engasgar.
    let player = { let player = AVPlayer(); player.automaticallyWaitsToMinimizeStalling = false; return player }()
    let clock = PlayheadClock()
    private(set) var state = State.loading
    private(set) var events: [InputEvent] = []
    private(set) var video: EditedVideo?
    private(set) var isRebuilding = false
    private(set) var rebuildError: String?  // a última remontagem falhou: o vídeo montado está velho
    /// Erros que não impedem de continuar editando (salvar, remontar o vídeo), do mais antigo ao mais novo.
    private(set) var problems: [EditorNotice] = []
    var selected: Set<EditorSelection> = [] {
        didSet {
            guard selected != oldValue else { return }
            pickingFocus = false
            if !selected.isEmpty { rangeTool = false }
            if !selected.isEmpty, range != nil { range = nil }  // escolher um item limpa o intervalo
            inspected = InspectorItem.following(inspected, selected: selected)
            tabChosen = false
        }
    }
    /// O item selecionado quando há um só (nil com nenhum ou vários); atribuir troca a seleção inteira.
    var selection: EditorSelection? {
        get { selected.count == 1 ? selected.first : nil }
        set { selected = newValue.map { [$0] } ?? [] }
    }
    var pickingFocus = false
    var previewTrim: EditorShortcut?
    var exporting = false  // balão de exportação (popover do botão Exportar); fica aqui para o menu também abri-lo
    let exportJob = ExportJob()  // em segundo plano: a sheet só escolhe e começa
    var importingPresenter = false
    var importing: MediaKind?  // seletor de arquivo de áudio ou vídeo; idem
    var showingShortcuts = false  // folha de atalhos (⌘/); idem
    var editingCaptions = false  // folha de corrigir o texto das legendas; idem
    var cuttingByText = false  // a mesma folha no modo "Cortar pelo texto"
    var transcribing: Double?  // andamento da transcrição, 0 a 1; nil quando não está transcrevendo
    var transcription: Task<Void, Never>?
    var silenceProgress: Double?  // de 0 a 1 enquanto procura os silêncios; nil parado
    var silenceMeasure: SilenceCuts.Measure?  // a medição da gravação, feita uma vez por editor aberto
    var sparedSilences: [Double] = []  // instantes da gravação dos silêncios que a pessoa manteve na linha do tempo
    @ObservationIgnored var silenceTask: Task<Void, Never>?
    var lastSilenceCut: (count: Int, saved: Double)?
    var stillProgress: Double?  // de 0 a 1 enquanto procura a tela parada para a câmera automática; nil parado
    @ObservationIgnored var stillTask: Task<Void, Never>?
    /// Onde a tela ficou parada (tempos da gravação), para a câmera automática marcar os trechos; vazio até a análise terminar.
    @ObservationIgnored private var still: [TimeRange] = []
    @ObservationIgnored private var stillLoaded = false
    /// O papel de parede do Mac que a foto da mesa da gravação mostra, que a galeria da Cena compara uma vez por gravação
    /// aberta: nil antes de comparar, `.some(nil)` quando nenhum bateu.
    var desktopWallpaper: WallpaperMatch.Found??
    /// Uma opção das teclas acabou de mudar com o vídeo parado: o preview (nunca a exportação) mostra a amostra das teclas
    /// onde a gravação não tem nenhuma à vista.
    var sampleKeys = false {
        didSet {
            guard oldValue != sampleKeys else { return }
            video?.state.sampleKeys = sampleKeys
            redrawIfPaused()
        }
    }
    var edits = Edits(keep: [], zoom: []) {
        didSet { editsChanged(from: oldValue) }
    }

    // Linha do tempo e reprodução (estado da janela).
    var timelineZoom = 1.0      // 1 = o vídeo inteiro na largura da linha do tempo
    var timelineMaxZoom = 1.0   // a linha do tempo informa: até 400 pontos por segundo
    var timelineLanes = 1       // a linha do tempo informa: as faixas que ela mostra além da de Gravação
    var namingMarker: Double?   // o marcador (tempo editado) com o campo do nome aberto na régua
    var timelineFocus: TimeRange?  // "Ampliar até a seleção": a linha do tempo, que sabe a largura dela, amplia e zera
    @ObservationIgnored var timelineVisible: TimeRange?  // a linha do tempo informa o trecho à vista (tempo editado); ninguém redesenha por isso
    var loops = false           // no fim, volta ao começo e continua tocando
    @ObservationIgnored var playsUntil: Double?  // tocando o intervalo uma vez (`playRange`): para aqui
    var clipboard: EditorClipboard?  // o que ⌘C e ⌘X guardaram (`EditorClipboard.swift`)
    var rangeTool = false
    var showsCameraStrip = false
    var pickingBlur = false
    var previewingCut = false
    var history: [(name: String, before: Edits)] = []
    var range: TimeRange? {
        get { ranges.first }
        set { ranges = newValue.map { [$0] } ?? [] }
    }
    /// Intervalos em ordem no vídeo editado. A seleção de itens e a de tempo se excluem.
    var ranges: [TimeRange] = [] {
        didSet {
            guard ranges != oldValue else { return }
            pickingBlur = false
            previewingCut = false
            playsUntil = nil
            if range != nil, !selected.isEmpty { selected = [] }
            if (range != nil) != hasRange { hasRange = range != nil }
        }
    }
    /// Se há intervalo: os menus leem isto, e não `range`, para não se refazerem a cada passo do arrasto.
    private(set) var hasRange = false
    var muted = false { didSet { player.isMuted = muted } }
    var volume = 1.0 { didSet { player.volume = Float(volume) } }  // só a prévia; o volume exportado é o dos trechos
    var importingMedia = false
    var videoOnly = false       // tela cheia só com o vídeo
    @ObservationIgnored var ownsFullScreen = false  // a janela entrou em tela cheia por causa do vídeo
    @ObservationIgnored weak var window: NSWindow?  // a janela deste editor (a aba), não a que estiver na frente
    var playbackRate = 1.0 {
        didSet {
            player.defaultRate = Float(playbackRate)
            if player.rate > 0 { player.rate = Float(playbackRate) }
            clock.rate = player.rate
        }
    }
    /// Ímã: a linha de reprodução e os blocos arrastados grudam nos pontos de edição.
    var snapping = UserDefaults.standard.object(forKey: "editor.snapping") as? Bool ?? true {
        didSet { UserDefaults.standard.set(snapping, forKey: "editor.snapping") }
    }
    /// Passar o mouse na linha do tempo mostra o quadro na prévia (o skimming do Final Cut).
    var skimming = UserDefaults.standard.object(forKey: "editor.skimming") as? Bool ?? true {
        didSet { UserDefaults.standard.set(skimming, forKey: "editor.skimming"); if !skimming { skim(to: nil) } }
    }

    @ObservationIgnored weak var undoManager: UndoManager? { didSet { watchUndo() } }
    @ObservationIgnored private var undoWatch: [NSObjectProtocol] = []
    @ObservationIgnored private var gestureOrigin: Edits?
    /// As edições mudaram por fora no meio de um arrasto (`dropGesture`): o resto dele é ignorado até soltar o mouse.
    @ObservationIgnored private var gestureDropped = false
    @ObservationIgnored private var lastCoalesce: (key: AnyKeyPath, at: Date)?
    @ObservationIgnored private var rebuildTask: Task<Void, Never>?
    @ObservationIgnored private var faceTask: Task<Void, Never>?
    @ObservationIgnored private(set) var findingFace = false
    private var voiceTask: Task<Void, Never>?
    var isPreparingVoice: Bool { voiceTask != nil }
    @ObservationIgnored private var voiceFailed = false  // o Remover ruído falhou: não tenta de novo a cada corte
    @ObservationIgnored private var warnedMissing: Set<String> = []  // o aviso de mídia sumida não reabre a cada corte
    private(set) var cleanVoiceReady = false  // o microphone-clean.m4a existe (a onda da faixa passa a ser a dele)
    @ObservationIgnored private var face: FacePath?  // o rosto achado na câmera; os vídeos montados depois já nascem com ele
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var unsaved = false
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var itemStatus: NSKeyValueObservation?  // avisa quando o item do player falha
    @ObservationIgnored private(set) var seeking = false
    @ObservationIgnored private var pendingSeek: Double?
    @ObservationIgnored private(set) var scrubbing = false
    @ObservationIgnored private let scrubAudio = AudioScrubber()
    @ObservationIgnored private var watcher: DispatchSourceFileSystemObject?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var lastWritten: Edits?  // o que está no disco por nossa conta
    /// A data do edits.json que lemos ou gravamos por último (outra data é alguém de fora: o agente, um `foca`) e o erro
    /// da última gravação. Dividido com a fila que grava, que roda fora do thread principal.
    @ObservationIgnored private let disk = DiskState()
    private final class DiskState: Sendable {
        let date = Mutex<Date?>(nil)
        let error = Mutex<String?>(nil)
    }
    /// As gravações do edits.json, uma por vez e na ordem: codificar e gravar até 330 KB travava a tela a cada salvar.
    private static let writes = DispatchQueue(label: "app.foca.edits", qos: .userInitiated)
    @ObservationIgnored private var editsRevision = 0  // muda a cada edição: invalida o que é guardado a partir dela
    @ObservationIgnored private var snapCache: (key: SnapKey, points: [Double])?
    private struct SnapKey: Equatable { var revision: Int; var item: EditorSelection? }
    @ObservationIgnored private var contextObserver: NSObjectProtocol?
    @ObservationIgnored var focusedAt = Date.distantPast  // última vez que a janela ficou ativa: o `foca context` põe a mais recente primeiro

    init(project: Project) {
        self.project = project
        title = project.displayTitle()
    }

    var info: RecordingInfo? {
        if case .ready(let info) = state { info } else { nil }
    }

    /// Duração do vídeo editado.
    var duration: Double { Timeline(keep: edits.keep).duration }

    // MARK: Janela do GIF (as funções ficam em EditorGIF.swift)

    @ObservationIgnored private var rangesBeforeGIF: [TimeRange] = []
    /// O modo de exportar uma animação: a janela (tempo editado) que a pessoa escolhe na linha do tempo e que toca em repetição.
    /// nil fora do modo; não é salva. Mexer nela descarta o cálculo do GIF (`fitGIF`) que ainda rodava.
    var gifWindow: ClosedRange<Double>? {
        didSet {
            guard oldValue != gifWindow else { return }
            if oldValue == nil {
                rangesBeforeGIF = ranges
                range = nil
            } else if gifWindow == nil {
                if range == nil, selected.isEmpty { ranges = rangesBeforeGIF }
                rangesBeforeGIF = []
            }
            gifFitTask?.cancel()
            gifFitTask = nil
        }
    }
    /// Tamanho, fps e peso do GIF calculados para uma janela; só valem enquanto a janela é a mesma (`gifChoice`).
    var gifFit: (window: ClosedRange<Double>, choice: GIFFit.Choice)?
    @ObservationIgnored var gifFitTask: Task<Void, Never>?
    /// A janela da última animação exportada: o "Tentar de novo" do cartão reabre o modo nela.
    @ObservationIgnored var gifExported: ClosedRange<Double>?

    // MARK: Abrir e fechar

    func load() async {
        guard case .loading = state else { return }
        do {
            let (info, events, edits) = try await Self.read(project, background: MacWallpapers.current(for: project).map(Background.image))
            title = project.displayTitle(info: info)
            self.events = events
            self.edits = edits
            lastWritten = edits
            disk.date.withLock { $0 = project.editsDate() }
            let video = try await EditedVideo.make(project: project, info: info, events: events, edits: edits)
            guard !Task.isCancelled, case .loading = state else { return }  // a aba fechou enquanto carregava
            state = .ready(info)
            Usage.editorOpened.post()
            install(video, at: 0)
            warnMissingMedia()
            if info.hasCamera { findFace(info) }
            findStill()
            cleanVoice()
            if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) {
                [weak self] time in
                MainActor.assumeIsolated { self?.tick(time.seconds) }
            }
            watchEditsFile()
            // No fim, a agulha encosta na ponta; em loop, volta ao começo e continua.
            endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil,
                                                                 queue: .main) { [weak self] note in
                let item = (note.object as AnyObject?).map(ObjectIdentifier.init)
                MainActor.assumeIsolated {
                    guard let self, let current = self.player.currentItem, item == ObjectIdentifier(current) else { return }
                    if let window = self.gifWindow {
                        self.seek(to: window.lowerBound)
                        self.player.play()
                        return
                    }
                    if self.playsUntil != nil {
                        self.playsUntil = nil
                        self.clock.time = self.duration
                        return
                    }
                    guard self.loops else { self.clock.time = self.player.currentTime().seconds; return }
                    self.seek(to: self.range?.start ?? 0)
                    self.player.play()
                }
            }
            contextObserver = answerContextRequests()
        } catch {
            if case .loading = state { state = .failed(error.localizedDescription) }
        }
    }

    @concurrent
    private static func read(_ project: Project, background: Background?) async throws -> (RecordingInfo, [InputEvent], Edits) {
        let files = FileManager.default
        guard files.fileExists(atPath: project.infoURL.path) else {
            throw FocaError.message(String(localized: "Esta gravação não tem o arquivo recording.json. Talvez ela não tenha terminado de salvar."))
        }
        guard files.fileExists(atPath: project.screenURL.path) else {
            throw FocaError.message(String(localized: "O vídeo da gravação (screen.mov) não foi encontrado em \(project.folder.path)."))
        }
        let info: RecordingInfo
        do {
            info = try project.loadInfo()
        } catch {
            throw FocaError.message(String(localized: "Não foi possível ler recording.json: \(error.localizedDescription)"))
        }
        // Sem eventos ainda dá para editar; só falta o zoom automático e o foco pelo mouse.
        let events = (try? project.loadEvents()) ?? []
        return try (info, events, project.loadEdits(info: info, events: events, background: background))
    }

    /// Ao fechar a janela: grava o que falta, para de tocar e para o agente e as tarefas desta gravação.
    func close() {
        watcher?.cancel()
        // Sem o observador, ninguém mais avisa que parou: fechada tocando, a agulha seguia redesenhando a 60 fps.
        clock.isPlaying = false
        clock.rate = 0
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        contextObserver.map(DistributedNotificationCenter.default().removeObserver)
        saveBeforeLeaving()
        undoManager?.removeAllActions(withTarget: self)  // o Desfazer da janela não pode chamar este modelo depois de solto
        player.pause()
        itemStatus = nil
        exportJob.cancel()
        rebuildTask?.cancel()
        faceTask?.cancel()
        voiceTask?.cancel()
        scrubbing = false
        scrubAudio.stop()
        transcription?.cancel()
        silenceTask?.cancel()
        stillTask?.cancel()
        history.removeAll()
        undoManager = nil
        // O decodificador do player e o vídeo montado (com as cenas na GPU) são o grosso da memória de um editor: soltos
        // aqui, não dependem de o modelo inteiro ser liberado.
        player.replaceCurrentItem(with: nil)
        video = nil
        state = .closed
    }

    // MARK: Reprodução

    /// Vai para `t` do vídeo editado, com precisão de frame. Arrastando o cursor, chegam dezenas de pedidos por
    /// segundo e cada um monta um quadro: um de cada vez, e quando um termina vai direto para o mais recente.
    func seek(to t: Double) {
        let t = min(max(0, t), duration)
        clock.time = t
        clock.skim = nil  // procurar é escolher um ponto: o skim velho não pode continuar no relógio
        seekPlayer(t)
    }

    /// Arrastando a agulha com o vídeo parado, ouve o som de cada ponto, para frente e para trás, como o Final Cut.
    func scrub(to t: Double) {
        if !clock.isPlaying {
            scrubbing = true
            scrubAudio.scrub(to: min(max(0, t), duration), video: video, volume: muted ? 0 : Float(volume))
        }
        seek(to: t)
    }

    /// Arrastando a agulha ou a régua: leva a agulha a `t` grudada pelo ímã, com a guia dele e o tempo à vista.
    func scrubSnapped(_ t: Double, pps: Double) {
        if !draggingPlayhead { draggingPlayhead = true }
        scrub(to: snapped(t, pps: pps))
    }

    /// Solta a agulha: para o som e refaz o quadro no ponto dela.
    func endScrub() {
        // Antes do guard: tocando, o arrasto não liga `scrubbing`, e a guia ficaria na tela.
        if draggingPlayhead { draggingPlayhead = false }
        if snapGuide != nil { snapGuide = nil }
        guard scrubbing else { return }
        scrubbing = false
        scrubAudio.stop()
        seek(to: clock.time)
    }

    private func seekPlayer(_ t: Double) {
        guard !seeking else {
            pendingSeek = t
            return
        }
        seeking = true
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.seeking = false
                if let next = self.pendingSeek {
                    self.pendingSeek = nil
                    self.seekPlayer(next)
                } else if self.scrubbing {
                    guard NSEvent.pressedMouseButtons != 0 else { return self.endScrub() }  // gesto cancelado sem onEnded
                }
            }
        }
    }

    /// Ao soltar a ponta, volta ao quadro da agulha sem deslocá-la.
    var rangeFrame: Double? {
        didSet { if rangeFrame != oldValue { seekPlayer(rangeFrame ?? clock.time) } }
    }

    /// Mostra na prévia o quadro de `t` (nil: o da agulha) sem mexer a agulha; só com o vídeo parado.
    func skim(to t: Double?) {
        if let t {
            guard skimming, !pickingBlur, player.rate == 0, gestureOrigin == nil else { return }
            let new = min(max(0, t), duration)
            guard clock.skim != new else { return }  // mexer o mouse na vertical não pede quadro
            clock.skim = new
            seekPlayer(new)
        } else {
            guard clock.skim != nil else { return }  // o nil não passa pelos guards: o skim nunca fica preso
            clock.skim = nil
            seekPlayer(clock.time)
        }
    }

    /// `t` (tempo editado) grudado num ponto de edição a até 8 pontos de tela, com o ímã ligado.
    func snapped(_ t: Double, pps: Double, excluding item: EditorSelection? = nil, playhead: Bool = false) -> Double {
        guard snapping, pps > 0 else { return t }
        let result = Edits.snap(t, to: editPoints(excluding: item) + (playhead ? [clock.time] : []), within: 8 / pps)
        showGuide(result == t ? nil : result)
        return result
    }

    /// Os pontos do ímã, guardados: calcular passa por todas as legendas e trechos, e o arrasto pede a cada passo do
    /// mouse. No gesto valem os do começo dele (só o item arrastado muda, e ele fica de fora); fora, até a próxima edição.
    private func editPoints(excluding item: EditorSelection?) -> [Double] {
        let key = SnapKey(revision: gestureOrigin == nil ? editsRevision : -1, item: item)
        if let snapCache, snapCache.key == key { return snapCache.points }
        let source = gestureOrigin ?? edits
        // Marcadores atraem o ímã sem mudar os saltos entre cortes com ↑ e ↓.
        let points = source.editPoints(excluding: item) + source.editedMarkers
        snapCache = (key, points)
        return points
    }

    /// O quanto mover a mais um bloco arrastado (tempo editado) para encostar num ponto de edição ou na linha.
    func snapShift(start: Double, end: Double, pps: Double, excluding item: EditorSelection) -> Double {
        guard snapping, pps > 0 else { return 0 }
        let points = editPoints(excluding: item) + [clock.time]
        let shift = Edits.snapShift(start: start, end: end, to: points, within: 8 / pps)
        showGuide(shift == 0 ? nil : Edits.snap(start, to: points, within: 8 / pps) == start + shift ? start + shift : end + shift)
        return shift
    }

    /// A guia do ímã só durante um gesto ou um arrasto da agulha (que a tira ao soltar): fora deles, nada a mostrar.
    private func showGuide(_ t: Double?) {
        if gestureOrigin != nil || draggingPlayhead, snapGuide != t { snapGuide = t }
    }

    private func tick(_ seconds: Double) {
        let playing = player.rate != 0
        if clock.isPlaying != playing { clock.isPlaying = playing }
        if playing, sampleKeys { sampleKeys = false }  // tocando, valem as teclas da gravação: a amostra é só para o vídeo parado
        if clock.rate != player.rate { clock.rate = player.rate }  // zera sozinho no fim do vídeo
        // Pausado, o tempo é o que a pessoa escolheu; o player ainda pode reportar seeks antigos. Arrastando com o
        // vídeo tocando também: o tempo do player ainda é o de antes do seek e puxaria a linha de volta.
        if playing, !seeking, seconds.isFinite {
            // Com a janela do GIF, passou do fim dela: volta ao começo e continua tocando.
            if let window = gifWindow, seconds >= window.upperBound { return seek(to: window.lowerBound) }
            // Repetir com um intervalo marcado: passou do fim dele, volta ao começo.
            if let end = playsUntil, seconds >= end, let next = ranges.first(where: { $0.start >= end }) {
                playsUntil = next.end
                return seek(to: next.start)
            }
            if playsUntil == nil, loops, let current = ranges.first(where: { $0.contains(clock.time) }), seconds >= current.end {
                return seek(to: ranges.first(where: { $0.start >= current.end })?.start ?? ranges[0].start)
            }
            if let end = playsUntil, seconds >= end {
                playsUntil = nil
                player.pause()
                return seek(to: end)
            }
            clock.time = seconds
        }
    }

    private func install(_ video: EditedVideo, at time: Double) {
        self.video = video
        video.state.sampleKeys = sampleKeys  // um vídeo remontado (corte) nasce sem a amostra
        let item = video.playerItem()
        itemStatus = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .failed else { return }
            let text = String(localized: "Não foi possível mostrar o vídeo: \(item.error?.localizedDescription ?? String(localized: "erro desconhecido")).")
            Task { @MainActor in self?.report(text, sticky: true) }
        }
        player.replaceCurrentItem(with: item)
        seek(to: time)
    }

    // MARK: Avisos

    /// O aviso mais recente. Atribuir um texto mostra um aviso que some sozinho; nil tira todos.
    var problem: String? {
        get { problems.last?.text }
        set { if let newValue { report(newValue) } else { problems.removeAll() } }
    }

    /// Mostra um aviso em cima do vídeo. `sticky`: fica até a pessoa fechar, para um erro que pode perder trabalho.
    func report(_ text: String, sticky: Bool = false) {
        problems = EditorNotice.adding(text, sticky: sticky, to: problems, at: .now)
        guard !sticky else { return }
        Task {
            try? await Task.sleep(for: .seconds(EditorNotice.lifetime))
            problems = EditorNotice.current(problems, at: .now)
        }
    }

    func dismissProblem(_ id: UUID) {
        problems.removeAll { $0.id == id }
    }

    // MARK: Mudanças

    /// Toda edição passa por aqui: registra o desfazer (um passo por gesto) e aplica. `named`: o nome no Desfazer;
    /// sem ele, o nome sai do que mudou.
    @discardableResult
    func change<R>(coalescing key: AnyKeyPath? = nil, named name: LocalizedStringResource? = nil, _ mutate: (inout Edits) -> R) -> R {
        var new = edits
        let result = mutate(&new)
        new = marked(new)  // ligar a câmera automática já traz os trechos dela, no mesmo passo de desfazer
        guard new != edits else { return result }
        // Seletor de cor não avisa quando termina: mudanças seguidas no mesmo campo viram um passo só.
        let now = Date.now
        let merged = key != nil && lastCoalesce?.key == key && now.timeIntervalSince(lastCoalesce!.at) < 1
        lastCoalesce = key.map { ($0, now) }
        if gestureOrigin == nil, !merged { registerUndo(restoring: edits, named: name.map { String(localized: $0) } ?? new.actionName(from: edits)) }
        edits = new
        return result
    }

    /// Arrastos (sliders, linha do tempo) viram um passo só de desfazer, do começo ao fim do gesto.
    func beginGesture() {
        skim(to: nil)  // arrastar um item não pode mostrar o quadro de onde o mouse entrou
        if gestureOrigin == nil {
            snapCache = nil
            gestureOrigin = edits
            gestureDuration = duration
        }
    }

    func endGesture() {
        gestureDropped = false
        gestureDuration = nil
        snapGuide = nil
        edgeFrame = nil
        if rangeFrame != nil { rangeFrame = nil }
        guard let origin = gestureOrigin else { return }
        gestureOrigin = nil
        edits = marked(edits)  // a tela parada que chegou no meio do arrasto
        snapCache = nil
        lastCoalesce = nil  // o gesto já virou um passo próprio
        if origin != edits { registerUndo(restoring: origin, named: edits.actionName(from: origin)) }
        if rebuildAfterGesture {
            rebuildAfterGesture = false
            scheduleRebuild()
        }
    }

    /// Antes de aplicar o que não é do arrasto (o agente, uma legenda ou um áudio que ficou pronto): ele para onde está. O arrasto
    /// recalcula a partir do começo do gesto e, seguindo, apagaria a mudança; e é por índice, que pode já ser de outro item.
    func dropGesture() {
        guard gestureOrigin != nil else { return }
        endGesture()
        gestureDropped = true
    }

    /// Duração do vídeo no começo do gesto: a escala da linha do tempo fica parada enquanto se arrasta, senão a borda
    /// foge de baixo do ponteiro.
    private(set) var gestureDuration: Double?
    /// Onde o ímã grudou durante o gesto (tempo editado), para a linha do tempo mostrar a guia.
    private(set) var snapGuide: Double?
    /// A agulha está sendo arrastada (pela cabeça ou pela régua): a cabeça mostra o tempo.
    private(set) var draggingPlayhead = false
    /// Em quantos alvos de soltar da linha do tempo está o arquivo arrastado; com algum, aparece a linha da faixa nova.
    var fileDragTargets = 0
    var draggingFile: Bool { fileDragTargets > 0 }
    /// A borda do trecho sendo aparado: o instante da gravação, para o quadro que o preview mostra enquanto o vídeo
    /// não é remontado, e o tempo editado dela, para a etiqueta.
    private(set) var edgeFrame: (source: Double, edited: Double)?
    /// Cortes e mídia mexidos no meio de um gesto: o vídeo só é remontado ao soltar, e não a cada pausa do mouse.
    private var rebuildAfterGesture = false

    /// Arrasto de uma borda do trecho `i` (`dx` pontos desde o começo do gesto). Com o ímã, a borda gruda nas bordas
    /// dos outros trechos (e, na borda final, no cursor), para fechar um buraco sem sobra nem repetição.
    func dragClipEdge(_ i: Int, start: Bool, by dx: Double, pps: Double) {
        guard let info, pps > 0 else { return }
        drag { edits in
            guard edits.keep.indices.contains(i) else { return }
            let speed = edits.keep[i].speed  // o arrasto é em tempo editado; a gravação anda `speed` vezes mais
            let t = (start ? edits.keep[i].start : edits.keep[i].end) + dx / pps * speed
            let at = edits.clipEditedStarts[i]
            // O cursor só vale para a borda final (o começo editado não se move ao aparar o fim), em tempo da gravação.
            let others = edits.keep.indices.filter { $0 != i }.flatMap { [edits.keep[$0].start, edits.keep[$0].end] }
                + (!start && clock.time > at ? [edits.keep[i].start + (clock.time - at) * speed] : [])
            let snapped = snapping ? Edits.snap(t, to: others, within: 8 / pps * speed) : t
            if start { edits.trimClip(i, start: snapped, duration: info.duration) } else { edits.trimClip(i, end: snapped, duration: info.duration) }
            snapGuide = snapped == t ? nil : start ? at : at + edits.keep[i].editedDuration
            edgeFrame = (start ? edits.keep[i].start : max(edits.keep[i].start, edits.keep[i].end - frameDuration),
                         start ? at : at + edits.keep[i].editedDuration)
        }
    }

    /// Um tick de arrasto: recalcula a partir das edições do começo do gesto, não do tick anterior,
    /// para o deslocamento do mouse não se acumular.
    func drag(_ update: (inout Edits) -> Void) {
        guard !gestureDropped else { return }
        beginGesture()
        var new = gestureOrigin ?? edits
        update(&new)
        change { $0 = new }
    }

    /// Volume de um áudio ou vídeo importado. O clipe pode ter acabado de ser apagado com a barrinha ainda na tela:
    /// aí lê 0 e não muda nada, em vez de ler fora da lista (o que fechava o app).
    func volume(_ kind: MediaKind, _ i: Int) -> Binding<Double> {
        Binding(get: { self.edits[keyPath: kind.clips].indices.contains(i) ? self.edits[keyPath: kind.clips][i].volume : 0 },
                set: { value in
                    self.change(coalescing: kind.clips) { edits in
                        if edits[keyPath: kind.clips].indices.contains(i) { edits[keyPath: kind.clips][i].volume = value }
                    }
                })
    }

    func binding<T: Equatable>(_ path: WritableKeyPath<Edits, T>, coalescing: Bool = false) -> Binding<T> {
        Binding(get: { self.edits[keyPath: path] },
                set: { value in self.change(coalescing: coalescing ? path : nil) { $0[keyPath: path] = value } })
    }

    /// Muda a cada registro de desfazer, para os botões de desfazer/refazer reavaliarem `canUndo`.
    private(set) var undoVersion = 0

    var canUndo: Bool { _ = undoVersion; return undoManager?.canUndo == true }
    var canRedo: Bool { _ = undoVersion; return undoManager?.canRedo == true }
    /// "Desfazer Zoom", para a dica do botão.
    var undoTitle: LocalizedStringResource {
        _ = undoVersion
        guard let name = undoManager?.undoActionName, !name.isEmpty else { return "Desfazer" }
        return "Desfazer \(name)"
    }

    var redoTitle: LocalizedStringResource {
        _ = undoVersion
        guard let name = undoManager?.redoActionName, !name.isEmpty else { return "Refazer" }
        return "Refazer \(name)"
    }

    /// Desfazer e Refazer acendem e apagam com o que dá para desfazer: o ⌘Z do menu e os campos de texto usam o mesmo
    /// gerenciador sem passar por aqui, e o botão ficava aceso sem nada para desfazer.
    private func watchUndo() {
        undoWatch.forEach(NotificationCenter.default.removeObserver)
        undoWatch = []
        guard let undoManager else { return }
        let names: [Notification.Name] = [.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange, .NSUndoManagerDidCloseUndoGroup]
        undoWatch = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: undoManager, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.undoVersion += 1 }
            }
        }
        undoVersion += 1
    }

    func undo() {
        endGesture()
        undoManager?.undo()
    }

    func redo() {
        endGesture()  // senão o próximo passo do arrasto refaz a partir de antes e desmancha o Refazer
        undoManager?.redo()
    }

    private func registerUndo(restoring snapshot: Edits, named name: String) {
        if let undoManager, !undoManager.isUndoing, !undoManager.isRedoing {
            history.append((name, snapshot))
            if history.count > 30 { history.removeFirst() }
        }
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                // Desfazer registra o estado atual, e isso vira o refazer, com o mesmo nome.
                model.registerUndo(restoring: model.edits, named: name)
                model.lastCoalesce = nil  // a mudança logo depois do Desfazer é um passo novo
                model.edits = model.marked(snapshot)  // um estado de antes de a tela parada ser medida
            }
        }
        undoManager?.setActionName(name)
        undoVersion += 1
    }

    private func editsChanged(from old: Edits) {
        guard old != edits else { return }
        previewingCut = false
        if old.frame.aspect != edits.frame.aspect { pickingBlur = false }
        if old.keep != edits.keep, !edits.keepsTiming(of: old) {
            lastSilenceCut = nil
            range = nil
            rangesBeforeGIF = []
        }
        guard info != nil else { return }
        editsRevision += 1
        // Um corte que encurtou o vídeo: a janela do GIF não pode passar do fim.
        if edits.export.format == .mp4, old.export.format != .mp4 { gifWindow = nil }
        if let window = gifWindow, window.upperBound > duration { gifWindow = GIFWindow.initial(at: window.lowerBound, duration: duration) }
        if gifWindow != nil { fitGIF() }  // o peso do GIF acompanha o que mudou no vídeo
        inspected = inspected.flatMap { $0.following(edits, from: old) }  // antes da seleção, que o confere
        let kept = Set(selected.compactMap { edits.following($0, from: old) })
        if kept != selected { selected = kept }
        hovered = hovered.flatMap { edits.following($0, from: old) }
        scheduleSave()
        // Dissolver precisa da trilha com as sobras de cada emenda, montada junto com a composição.
        // O som desligado por trecho vira rampas da mixagem, que troca sem remontar o vídeo.
        let hasCamera = info?.hasCamera == true
        let mutes = { (e: Edits) in [e.offPieces(.system, hasCamera: hasCamera), e.offPieces(.microphone, hasCamera: hasCamera)] }
        if !old.autoCamera, edits.autoCamera { findStill() }
        if EditedVideo.needsRebuild(from: old, to: edits) {
            if old.audio.denoise != edits.audio.denoise || old.audio.normalize != edits.audio.normalize {
                voiceTask?.cancel()
                voiceTask = nil
                voiceFailed = false
            }
            cleanVoice()  // ligar o Remover ruído ou o Normalizar áudio numa gravação que ainda não tem essa voz
            if gestureOrigin != nil { rebuildAfterGesture = true } else { scheduleRebuild() }
        } else {
            // Todo o resto (estilo, zoom, legendas) vale no próximo quadro, e pausado o quadro atual é redesenhado. O
            // estado é montado fora do thread principal: arrastar um zoom simulava a câmera do vídeo inteiro a cada passo.
            let reshapes = old.frame.aspect != edits.frame.aspect || old.export.resolution != edits.export.resolution
                || old.export.fps != edits.export.fps
            if reshapes || old.keep.map(\.sources) != edits.keep.map(\.sources) || old.keep.map(\.blurAreas) != edits.keep.map(\.blurAreas) {
                // Uma exportação imediata já precisa usar a câmera oculta e os desfoques novos.
                video?.update(edits)
                if !reshapes { redrawIfPaused() }
            } else { video?.updateSoon(edits) { [weak self] in self?.redrawIfPaused() } }
            // Só a mixagem: o vídeo segue tocando sem piscar nem cortar o som.
            if old.audio != edits.audio || old.sounds != edits.sounds || mutes(old) != mutes(edits)
                || old.keep.map(\.volumes) != edits.keep.map(\.volumes) {
                player.currentItem?.audioMix = video?.audioMix
            }
            if let video, reshapes {
                // Proporção, resolução e fps mudam o tamanho do preview: só um item novo do player o pega.
                let wasPlaying = player.rate != 0
                install(video, at: clock.time)
                if wasPlaying { player.play() }
            }
        }
    }

    /// Pausado, o AVPlayer não pede quadro novo, e um seek para o mesmo instante é ignorado. Trocar a
    /// composição de vídeo do item faz ele desenhar de novo o quadro atual com o estado novo.
    private func redrawIfPaused() {
        guard player.rate == 0, let video, let item = player.currentItem,
              let copy = video.videoComposition.mutableCopy() as? AVVideoComposition else { return }
        item.videoComposition = copy
    }

    /// Acha o rosto na câmera em segundo plano (na primeira abertura analisa; depois lê o `faces.json`) e passa para o
    /// vídeo: no Só eu vertical, o corte vai atrás dele.
    private func findFace(_ info: RecordingInfo) {
        findingFace = true
        faceTask = Task(priority: .utility) { [project] in  // abaixo do vídeo, que a pessoa já pode estar tocando
            defer { findingFace = false }
            guard let track = await FaceDetector.load(project), !Task.isCancelled else { return }
            face = FacePath(track, duration: info.duration)
            video?.setFace(face, edits: edits)
        }
    }

    /// As edições com a câmera automática já nos trechos (`Edits.markStill`), quando a tela parada já foi medida. No meio
    /// de um arrasto fica para o fim dele (`endGesture`): dividir trechos mudaria os índices debaixo do gesto.
    private func marked(_ edits: Edits) -> Edits {
        guard stillLoaded, gestureOrigin == nil else { return edits }
        var edits = edits
        edits.markStill(still)
        return edits
    }

    /// Procura a tela parada em segundo plano (na primeira vez analisa; depois lê o `still.json`), só com câmera e a
    /// câmera automática ligada, e marca os trechos: ali a câmera ocupa o vídeo. Não é um passo de desfazer.
    private func findStill() {
        guard let info, info.hasCamera, edits.autoCamera, !stillLoaded, stillTask == nil else { return }
        stillProgress = 0
        stillTask = Task(priority: .utility) { [project, events] in
            defer {
                stillProgress = nil
                stillTask = nil
            }
            do {
                let ranges = try await StillScreen.load(project, info: info, events: events) { value in
                    Task { @MainActor in
                        // Só a cada 1%: chegam milhares de avisos, e cada um redesenhava o inspetor.
                        if let current = self.stillProgress, value - current >= 0.01 || value >= 1 { self.stillProgress = value }
                    }
                }
                try Task.checkCancellation()
                still = ranges
                stillLoaded = true
                edits = marked(edits)
            } catch is CancellationError {
            } catch {
                stillLoaded = true  // não tenta de novo a cada vez que ligam a câmera automática
                problem = String(localized: "Câmera automática: \(error.localizedDescription)")
            }
        }
    }

    /// A voz sem ruído e a normalizada são feitas em segundo plano na primeira vez que são pedidas (primeiro a limpa,
    /// que a normalizada sai dela); prontas, o vídeo é montado de novo com elas.
    private func cleanVoice() {
        guard let info, info.hasMicrophone, voiceTask == nil, !voiceFailed else { return }
        let files = FileManager.default
        if files.fileExists(atPath: project.cleanMicrophoneURL.path) { cleanVoiceReady = true }
        let cleans = edits.audio.denoise && !cleanVoiceReady
        let voice = edits.audio.denoise ? project.cleanMicrophoneURL : project.microphoneURL
        let normalizes = edits.audio.normalize && !files.fileExists(atPath: project.normalizedURL(of: voice).path)
        guard cleans || normalizes else { return }
        voiceTask = Task(priority: .utility) { [project] in
            do {
                if cleans {
                    do { try await VoiceCleaner.prepare(project) } catch let error where !(error is CancellationError) {
                        throw FocaError.message(String(localized: "Não foi possível remover o ruído do microfone (\(error.localizedDescription)). O vídeo segue com a voz original."))
                    }
                    cleanVoiceReady = true
                }
                if normalizes {
                    do { try await AudioNormalizer.prepare(voice, in: project) } catch let error where !(error is CancellationError) {
                        throw FocaError.message(String(localized: "Não foi possível normalizar o áudio (\(error.localizedDescription)). O vídeo segue com a voz como foi gravada."))
                    }
                }
                try Task.checkCancellation()
                scheduleRebuild()
            } catch {
                guard !Task.isCancelled else { return }
                voiceFailed = true
                problem = error.localizedDescription
            }
            voiceTask = nil
        }
    }

    /// Avisa uma vez por arquivo: o clipe cujo arquivo sumiu de media/ fica na linha do tempo, mas não toca nem é exportado.
    private func warnMissingMedia() {
        let missing = Set(edits.sounds.map(\.file).filter {
            !FileManager.default.fileExists(atPath: project.mediaFolder.appending(path: $0).path)
        }).subtracting(warnedMissing)
        guard !missing.isEmpty else { return }
        warnedMissing.formUnion(missing)
        report(String(localized: "Não achei na pasta media da gravação: \(missing.sorted().joined(separator: ", ")). Esses clipes não tocam nem entram no vídeo exportado."), sticky: true)
    }

    /// Cortes e mídia mudam a composição: monta outra depois que a pessoa para de mexer.
    private func scheduleRebuild() {
        rebuildTask?.cancel()
        isRebuilding = true
        rebuildTask = Task {
            // Junta edições em sequência (o agente, um atalho repetido); arrastar já espera o soltar.
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled, let info else { return }
            do {
                let made = edits, madeFace = face != nil
                // O rosto e o estado de agora entram na montagem: nada de refazer tudo depois dela.
                let video = try await EditedVideo.make(project: project, info: info, events: events, edits: made,
                                                       face: face, previous: self.video?.state.current)
                guard !Task.isCancelled else { return }
                // Cortes mexidos enquanto montava (um arrasto, o agente): este vídeo já nasceu velho.
                if EditedVideo.needsRebuild(from: made, to: edits) {
                    if gestureOrigin == nil { scheduleRebuild() }  // no arrasto, o soltar remonta
                    return
                }
                // Só o que mudou enquanto montava (estilo, ou o rosto achado agora) pede o estado de novo.
                if (face != nil) != madeFace { video.setFace(face, edits: edits) } else if edits != made { video.update(edits) }
                let wasPlaying = player.rate != 0
                install(video, at: clock.time)
                rebuildError = nil  // não dentro de install: editsChanged reinstala o vídeo velho sem remontar
                warnMissingMedia()
                if wasPlaying { player.play() }
            } catch {
                guard !Task.isCancelled else { return }
                let text = String(localized: "Não foi possível montar o vídeo: \(error.localizedDescription)")
                rebuildError = text
                problem = text
            }
            isRebuilding = false
        }
    }

    // shortcut: com o agente pelo terminal, a janela de 500 ms continua; salvar sempre na hora se incomodar
    private func scheduleSave() {
        unsaved = true
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            saveNow()
        }
    }

    /// Ao sair (fechar a aba ou o app): grava o que falta; se não der, avisa num alerta, porque o aviso da janela some com ela.
    func saveBeforeLeaving() {
        saveNow()
        Self.writes.sync {}  // a aba vai fechar: espera a gravação terminar para saber se deu certo
        if let error = disk.error.withLock({ $0 }) {
            unsaved = true
            report(String(localized: "Não foi possível salvar as edições: \(error)"), sticky: true)
        }
        guard unsaved, FileManager.default.fileExists(atPath: project.folder.path) else { return }
        unsaved = false  // um alerta só, mesmo com o willTerminate e o onDisappear
        let alert = NSAlert()
        alert.messageText = String(localized: "Não foi possível salvar as últimas edições")
        alert.informativeText = "\(problem ?? "")\n\n\(project.editsURL.path)"
        _ = Usage.modal(alert.runModal)
    }

    func saveNow() {
        saveTask?.cancel()
        guard unsaved else { return }
        let snapshot = edits, project = project, disk = disk
        // Já conta como gravado: o aviso de mudança no arquivo que chega depois reconhece a nossa versão e não relê.
        lastWritten = snapshot
        unsaved = false
        disk.error.withLock { $0 = nil }
        Self.writes.async { [weak self] in
            let saved = project.lockingEdits { () -> Bool? in
                // O agente gravou depois da nossa última leitura: gravar agora apagaria o que ele fez.
                // Sem o arquivo (alguém o apagou) não há o que perder: grava de novo.
                let date = project.editsDate()
                guard date == nil || date == disk.date.withLock({ $0 }) else {
                    disk.error.withLock { $0 = String(localized: "o edits.json foi mudado fora do editor. Corrija ou apague o arquivo") }
                    return false
                }
                do {
                    try project.save(snapshot)
                    disk.date.withLock { $0 = project.editsDate() }
                    return true
                } catch {
                    disk.error.withLock { $0 = error.localizedDescription }
                    return nil
                }
            }
            guard saved != true else { return }
            Task { @MainActor in
                guard let self else { return }
                if saved == false, self.reloadIfChangedOutside() {  // fica a versão dele; a nossa, no Desfazer
                    disk.error.withLock { $0 = nil }
                    return
                }
                self.unsaved = true
                self.report(String(localized: "Não foi possível salvar as edições: \(disk.error.withLock { $0 } ?? "")"), sticky: true)
            }
        }
    }

    // MARK: Estilos

    /// Os estilos salvos (fundo, moldura, cursor, câmera e exportação para reaproveitar em outros vídeos).
    private(set) var styleBook = StyleBook()  // o painel de estilos carrega do disco ao abrir (reloadStyles)

    func reloadStyles() { styleBook = StyleBook.load() }

    func updateStyles(_ change: (inout StyleBook) throws -> Void) {
        do {
            styleBook = try StyleBook.update(change)
        } catch {
            report(String(localized: "Não foi possível salvar os estilos: \(error.localizedDescription)"), sticky: true)
        }
    }

    // MARK: Agentes

    /// Um agente (Claude Code, Codex) edita pelo comando `foca`, que grava o edits.json: a mudança aparece aqui na
    /// hora, como uma edição que o Desfazer volta. O arquivo é trocado inteiro (escrita atômica), então quem avisa é a pasta.
    private func watchEditsFile() {
        let fd = Darwin.open(project.folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.reloadIfChangedOutside() } }
        source.setCancelHandler { Darwin.close(fd) }
        source.resume()
        watcher = source
    }

    /// Falso só quando o arquivo mudou e não dá para ler: o que está aberto aqui não está salvo em lugar nenhum.
    @discardableResult
    private func reloadIfChangedOutside() -> Bool {
        title = project.displayTitle(info: info)  // renomeado na biblioteca ou pelo `foca rename`
        // A mesma data: é a nossa gravação (ou outro arquivo da pasta); nada de ler e decodificar o edits.json de novo.
        let date = project.editsDate()
        guard info != nil, date != disk.date.withLock({ $0 }) else { return true }
        if date == nil, unsaved { scheduleSave() }  // apagado para destravar o salvar (ver `saveNow`)
        // JSON quebrado no meio da escrita de alguém: espera a próxima, sem perder o que está aberto.
        guard let data = try? Data(contentsOf: project.editsURL),
              let disk = try? JSONDecoder().decode(Edits.self, from: data) else { return false }
        self.disk.date.withLock { $0 = date }
        guard disk != lastWritten else { return true }
        lastWritten = disk
        if gestureOrigin != nil {
            edits = disk
            dropGesture()
        }
        change(named: "Agente: \(disk.actionName(from: edits))") { $0 = disk }
        saveTask?.cancel()  // já está no disco
        unsaved = false
        return true
    }

    // MARK: Comandos

    /// Copia o quadro da agulha como ele sai na exportação (zoom, fundo, legenda), para colar em outro app.
    func copyFrame() {
        guard let video else { return }
        let t = clock.time, resolution = edits.export.resolution.rawValue
        Task {
            do {
                let image = NSBitmapImageRep(cgImage: try await video.still(atEdited: t, resolution: resolution))
                let board = NSPasteboard.general
                board.clearContents()
                // PNG para apps e sites que colam imagem; TIFF para os do Mac que só leem ele.
                board.declareTypes([.png, .tiff], owner: nil)
                board.setData(image.representation(using: .png, properties: [:]), forType: .png)
                board.setData(image.tiffRepresentation, forType: .tiff)
            } catch {
                report(String(localized: "Não foi possível copiar o quadro: \(error.localizedDescription)"))
            }
        }
    }

    /// Onde o arquivo escolhido no seletor vai entrar.
    @ObservationIgnored var mediaPlacement: (kind: MediaKind, time: Double, lane: Int?)?

    /// O item da linha do tempo sob o mouse: é o que o botão direito pega. Ninguém desenha a partir dele.
    @ObservationIgnored var hovered: EditorSelection?
    /// O último item escolhido por clique simples ou com ⌘: de onde o ⇧ + clique estende a seleção.
    @ObservationIgnored var selectionAnchor: EditorSelection?

    // MARK: Inspetor

    /// A aba aberta no inspetor. O painel de um item (`inspectorItem`) toma o lugar dela enquanto ele está à mostra.
    var inspectorTab = InspectorGroup.scene
    /// O item cujas opções foram pedidas (duplo clique, Return, Opções…, o botão da emenda); segue a seleção.
    private(set) var inspected: InspectorItem?
    /// A pessoa foi para uma aba com o item escolhido: o painel dele sai até a seleção mudar.
    var tabChosen = false
    /// Pedido para levar o cursor ao texto da frase no painel dela (o duplo clique, Editar texto, uma frase nova).
    var focusCaptionText = false

    /// O painel de item que o inspetor mostra agora; nil mostra a aba (`InspectorItem.shown`).
    var inspectorItem: InspectorItem? { InspectorItem.shown(requested: inspected, selected: selected, tabChosen: tabChosen) }

    /// Mostra as opções do item no inspetor, e o abre se estava recolhido. `editing`: na frase, com o cursor no texto.
    func openOptions(_ item: EditorSelection, editing: Bool = false) {
        if !selected.contains(item) { selection = item }
        show(.item(item))
        if editing, case .caption = item { focusCaptionText = true }
    }

    /// A transição da emenda onde o trecho `clip` começa, no inspetor (o botão da emenda).
    func openTransition(clip: Int) {
        selection = nil
        show(.seam(clip))
    }

    private func show(_ item: InspectorItem) {
        inspected = item
        tabChosen = false
        UserDefaults.standard.set(true, forKey: EditorInspector.shownKey)
    }

    /// Um ícone da coluna: a aba no lugar do painel do item, que continua escolhido.
    func showTab(_ tab: InspectorGroup) {
        Usage.inspectorTabOpened.post(["tab": .name(tab)])
        inspectorTab = tab
        inspected = nil
        tabChosen = true
    }

    /// Esc ou clique no vazio: nada escolhido, e o inspetor volta à aba.
    func deselect() {
        selection = nil
        inspected = nil
        range = nil
    }
}
