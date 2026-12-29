import Foundation

/// Tudo que a pessoa muda no editor. Os arquivos brutos nunca são alterados.
/// Os tempos são da gravação original (segundos de `screen.mov`), não do vídeo editado.
struct Edits: Codable, Equatable, Sendable {
    /// Trechos que ficam, na ordem em que tocam (podem estar fora da ordem da gravação ou repetir). Cortar = abrir um
    /// buraco aqui.
    var keep: [TimeRange]
    /// A velocidade da faixa da gravação: vale para todo trecho que não teve a dele mudada à mão (`TimeRange.ownSpeed`).
    var speed = 1.0
    var zoom: [ZoomSegment]
    /// A ampliação da faixa de zoom: vale para todo zoom que não teve a dele mudada à mão (`ZoomSegment.ownScale`).
    var zoomScale = ZoomTuning.scale
    var frame = FrameStyle()
    var cursor = CursorStyle()
    var keystrokes = KeystrokeStyle()
    var camera = CameraStyle()
    var audio = AudioMix()
    var export = ExportSettings()
    var captions: Captions?  // nil até a pessoa gerar as legendas
    var sounds: [MediaClip] = []  // mídias trazidas para o projeto (áudio, apresentador), por cima do vídeo editado
    /// Fontes ligadas na faixa da gravação inteira (abas Apresentador e Som do inspetor). Um trecho liga ou desliga por cima
    /// (`TimeRange.sources`), e o trecho sempre ganha.
    var shown = Set(Source.allCases)
    /// Tela parada vira só a câmera (ver `isOn`). Vale para o vídeo todo; um trecho com tela ou câmera escolhida à mão
    /// não muda.
    var autoCamera = false
    var markers: [Double] = []  // instantes da gravação, para acompanharem cortes e mudanças de velocidade
    /// Os nomes dados no editor, pelo instante do marcador: ganham do texto que veio da gravação (`RecordingInfo.marks`).
    var markerNames: [RecordingMark] = []
    var removedSilences: [TimeRange] = []

    /// A aparência do apresentador que vale nesta gravação (`CameraStyle.look`). Gravada só a câmera, ela é o vídeo: o
    /// Padrão. Sem câmera gravada sobram o orbe e o Ocultar: Padrão e Desfoque viram o orbe, o que as gravações sem câmera
    /// sempre tiveram. Sem microfone, o orbe não tem o que pulsar e vira o Ocultar.
    func presenter(_ info: RecordingInfo) -> CameraStyle.Look {
        if info.kind == .camera { return .standard }
        var look = camera.look
        if !info.hasCamera, !hasPresenter, look != .hidden { look = .orb }
        return look == .orb && !info.hasMicrophone ? .hidden : look
    }

    /// O vídeo de fundo, quando o fundo é um (`Background.video`).
    var backgroundVideo: URL? { if case .video(let url) = frame.background { url } else { nil } }

    /// As quatro coisas que o Foca grava separadas, numa faixa só: ligam e desligam juntas na faixa ou num trecho.
    enum Source: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
        case screen, camera, system, microphone
    }

    /// Edições de uma gravação recém-aberta: inteira, com o zoom automático, na proporção original e com a câmera
    /// numa bolha quando ela foi gravada, que toma o vídeo quando a tela para.
    static func initial(info: RecordingInfo, events: [InputEvent]) -> Edits {
        var edits = Edits(keep: [TimeRange(start: 0, end: info.duration)], zoom: planZoom(events))
        edits.export.maximumQuality = info.maximumQuality
        edits.markers = info.marks.map(\.t)
        edits.autoCamera = info.hasCamera && info.kind != .camera
        if info.kind == .camera { edits.shown.remove(.screen) }  // a câmera é o vídeo; o screen.mov só repete os quadros dela
        // "Fundo" desligado em toda gravação nova (proporção Automático e sem espaçamento): o vídeo enche o quadro.
        // Ligar traz o espaçamento padrão de volta (`showBackground`).
        edits.frame.spacing = Sides()
        return edits
    }
}

extension Edits {
    private enum CodingKeys: String, CodingKey {
        case keep, speed, zoom, zoomScale, frame, cursor, keystrokes, camera, audio, export, captions, sounds, shown, autoCamera, markers, markerNames, removedSilences
    }

    // O `Set` codifica em ordem que muda de um objeto para outro: `shown` vai ordenado, para o edits.json não mudar à toa.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(keep, forKey: .keep)
        try c.encode(speed, forKey: .speed)
        try c.encode(zoom, forKey: .zoom)
        try c.encode(zoomScale, forKey: .zoomScale)
        try c.encode(frame, forKey: .frame)
        try c.encode(cursor, forKey: .cursor)
        try c.encode(keystrokes, forKey: .keystrokes)
        try c.encode(camera, forKey: .camera)
        try c.encode(audio, forKey: .audio)
        try c.encode(export, forKey: .export)
        try c.encodeIfPresent(captions, forKey: .captions)
        try c.encode(sounds, forKey: .sounds)
        try c.encode(shown.map(\.rawValue).sorted(), forKey: .shown)
        try c.encode(autoCamera, forKey: .autoCamera)
        try c.encode(markers, forKey: .markers)
        try c.encode(markerNames, forKey: .markerNames)
        try c.encode(removedSilences, forKey: .removedSilences)
    }

    // Campo que falta fica no padrão: edits.json de versões antigas e os escritos à mão por um agente continuam
    // abrindo, em vez de falhar e voltar às edições iniciais.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Edits(keep: [], zoom: [])
        keep = try c.decode([TimeRange].self, forKey: .keep)
        if let speed = try c.decodeIfPresent(Double.self, forKey: .speed) {
            self.speed = TimeRange.nearestSpeed(speed)
        } else {
            for i in keep.indices { keep[i].ownSpeed = keep[i].speed != 1 }  // antes da velocidade da faixa, só o trecho mudava a dele
        }
        zoom = try c.decodeIfPresent([ZoomSegment].self, forKey: .zoom) ?? []
        frame = try c.decodeIfPresent(FrameStyle.self, forKey: .frame) ?? d.frame
        cursor = try c.decodeIfPresent(CursorStyle.self, forKey: .cursor) ?? .legacy
        keystrokes = try c.decodeIfPresent(KeystrokeStyle.self, forKey: .keystrokes) ?? d.keystrokes
        camera = try c.decodeIfPresent(CameraStyle.self, forKey: .camera) ?? d.camera
        audio = try c.decodeIfPresent(AudioMix.self, forKey: .audio) ?? d.audio
        export = try c.decodeIfPresent(ExportSettings.self, forKey: .export) ?? d.export
        captions = try c.decodeIfPresent(Captions.self, forKey: .captions)
        sounds = try c.decodeIfPresent([MediaClip].self, forKey: .sounds) ?? []
        autoCamera = try c.decodeIfPresent(Bool.self, forKey: .autoCamera) ?? false  // antes, a câmera automática era um botão de uma vez
        markers = try c.decodeIfPresent([Double].self, forKey: .markers) ?? []
        markerNames = try c.decodeIfPresent([RecordingMark].self, forKey: .markerNames) ?? []
        removedSilences = try c.decodeIfPresent([TimeRange].self, forKey: .removedSilences) ?? []
        // Lido por nome: uma fonte que esta versão não conhece (escrita à mão) é ignorada, sem derrubar o arquivo.
        if let names = try c.decodeIfPresent([String].self, forKey: .shown) {
            shown = Set(names.compactMap(Source.init(rawValue:)))
        }
        if let scale = try c.decodeIfPresent(Double.self, forKey: .zoomScale) {
            zoomScale = scale
        } else {
            // Antes da ampliação da faixa, todo zoom nascia com 2x: o que tem outra foi mudado à mão e fica com a dele.
            zoomScale = ZoomTuning.legacyScale
            for i in zoom.indices { zoom[i].ownScale = zoom[i].scale != zoomScale }
        }
        // `off` (versões anteriores): onde cada fonte estava desligada, em tempo da gravação. Vira escolha dos trechos.
        enum Old: String, CodingKey { case off, transition, transitionDuration }
        let old = try decoder.container(keyedBy: Old.self)
        if let raw = try? old.decodeIfPresent([String: [TimeRange]].self, forKey: .off) {
            keep = Self.migrating(keep, off: Dictionary(uniqueKeysWithValues: raw.compactMap { key, value in
                Source(rawValue: key).map { ($0, value) }
            }))
        }
        // A transição era uma só para o vídeo (`frame.transition`): passa a valer em cada emenda, e não se grava mais.
        if let old = try? c.nestedContainer(keyedBy: Old.self, forKey: .frame),
           let transition = try? old.decodeIfPresent(TimeRange.Transition.self, forKey: .transition), transition != .none {
            let duration = (try? old.decodeIfPresent(Double.self, forKey: .transitionDuration)) ?? TimeRange.defaultTransitionDuration
            for i in keep.indices.dropFirst() where keep[i].jumps(from: keep[i - 1]) {
                keep[i].transition = transition
                keep[i].transitionDuration = duration
            }
        }
    }

    /// Os trechos com cada fonte de `off` (tempos da gravação) desligada onde ela estava: um trecho que a borda de um
    /// desligado corta vira dois, encostados (o vídeo não muda, só ganha um ponto de divisão).
    static func migrating(_ keep: [TimeRange], off: [Source: [TimeRange]]) -> [TimeRange] {
        let bounds = off.values.flatMap { $0.flatMap { [$0.start, $0.end] } }
        return keep.splitting(at: bounds).map { clip in
            var clip = clip
            for (source, ranges) in off where ranges.contains(where: { $0.start <= clip.start + 1e-9 && clip.end <= $0.end + 1e-9 }) {
                clip.sources[source] = false
            }
            return clip
        }
    }
}

extension [TimeRange] {
    /// Os trechos divididos nos tempos da gravação `bounds` que caem dentro deles (sem pedaço menor que 1 ms). Cada
    /// parte leva a velocidade e as fontes; a transição fica com a primeira, porque as outras só encostam.
    func splitting(at bounds: [Double]) -> [TimeRange] {
        flatMap { clip -> [TimeRange] in
            let cuts = Set(bounds.filter { $0 > clip.start + 1e-3 && $0 < clip.end - 1e-3 }).sorted()
            return zip([clip.start] + cuts, cuts + [clip.end]).enumerated().map { n, edge in
                var piece = clip
                (piece.start, piece.end) = edge
                if n > 0 { piece.transition = .none }
                return piece
            }
        }
    }
}

/// Um clipe trazido para o projeto (áudio, apresentador), em `media/`, no tempo do vídeo editado: cortar trechos antes dele
/// o puxa junto; reordenar não.
struct MediaClip: Codable, Equatable, Sendable {
    var file: String     // nome do arquivo em `media/`
    var start: Double    // instante do vídeo editado em que começa
    var offset = 0.0     // de que segundo do arquivo começa a tocar
    var length: Double   // segundos tocados
    var volume = 1.0
    var lane = 0         // faixa na linha do tempo; áudios em faixas diferentes podem tocar juntos
    var fadeIn = 0.0     // segundos em que o som sobe do zero no começo
    var fadeOut = 0.0    // segundos em que o som desce até o zero no fim
    var presenter: PresenterClip?
    var language: String?  // a voz dublada desse idioma (BCP 47): só toca com `audio.voice` nele; vem de um projeto de outra versão

    init(file: String, start: Double, offset: Double = 0, length: Double, volume: Double = 1, lane: Int = 0,
         language: String? = nil) {
        self.file = file
        self.start = start
        self.offset = offset
        self.length = length
        self.volume = volume
        self.lane = lane
        self.language = language
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        file = try c.decode(String.self, forKey: .file)
        start = try c.decodeIfPresent(Double.self, forKey: .start) ?? 0
        offset = try c.decodeIfPresent(Double.self, forKey: .offset) ?? 0
        length = try c.decode(Double.self, forKey: .length)
        volume = try c.decodeIfPresent(Double.self, forKey: .volume) ?? 1
        lane = try c.decodeIfPresent(Int.self, forKey: .lane) ?? 0
        fadeIn = try c.decodeIfPresent(Double.self, forKey: .fadeIn) ?? 0
        fadeOut = try c.decodeIfPresent(Double.self, forKey: .fadeOut) ?? 0
        presenter = try c.decodeIfPresent(PresenterClip.self, forKey: .presenter)
        language = try c.decodeIfPresent(String.self, forKey: .language)
    }
}

extension Edits {
    /// Os idiomas com blocos de voz dublada na linha do tempo (`MediaClip.language`).
    var voiceLanguages: Set<String> { Set(sounds.compactMap(\.language)) }

    /// Se o áudio toca: a voz dublada só toca quando `audio.voice` é o idioma dela.
    func plays(_ clip: MediaClip) -> Bool { clip.language == nil || clip.language == audio.voice }
}

struct TimeRange: Equatable, Hashable, Sendable {
    var start: Double
    var end: Double
    var speed = 1.0  // só vale num trecho de `keep`; 2 = toca no dobro, o trecho dura a metade
    var ownSpeed = false  // só num trecho de `keep`: velocidade mudada só nele; a da faixa (`Edits.speed`) não a troca
    var transition = Transition.none  // só vale num trecho de `keep`: o que acontece na emenda onde ele começa
    var transitionDuration = TimeRange.defaultTransitionDuration  // segundos, centrados na emenda; até `longestTransition`
    /// Só vale num trecho de `keep`: fontes ligadas (true) ou desligadas (false) à mão neste trecho, por cima da faixa
    /// (`Edits.shown`) e da câmera automática. A que falta segue a faixa.
    var sources: [Edits.Source: Bool] = [:]
    /// Só vale num trecho de `keep`: o volume do som da tela (`system`) e da voz (`microphone`) neste trecho, de 0 a 1,
    /// por cima do da faixa (`AudioMix`). O que falta segue a faixa.
    var volumes: [Edits.Source: Double] = [:]
    var blurAreas: [Sides] = []  // margens da área no quadro final, em frações
    /// Só vale num trecho de `keep`: a tela ficou parada aqui (`Edits.markStill`). Com a câmera automática ligada, o
    /// trecho mostra só a câmera; a escolha do trecho (`sources`) ganha, e desligar a regra não tira a marca.
    var still = false
    var duration: Double { end - start }
    /// Se o trecho escolheu algo por cima da faixa (fontes, volume ou velocidade).
    var hasOwnChoices: Bool { !sources.isEmpty || !volumes.isEmpty || ownSpeed }
    var editedDuration: Double { duration / speed }
    func contains(_ t: Double) -> Bool { t >= start && t < end }

    /// As velocidades do Final Cut Pro (menu Retime), mais 1,25× e 1,5×, as de quem acelera a fala sem perder o tom.
    static let speeds = [0.1, 0.25, 0.5, 1, 1.25, 1.5, 2, 4, 8, 20]

    /// A velocidade do menu mais próxima: 0, negativo ou fora da lista num edits.json escrito à mão (0 não divide).
    static func nearestSpeed(_ raw: Double) -> Double { speeds.min { abs($0 - raw) < abs($1 - raw) }! }

    /// A transição mais longa: o render guarda meia dela de sobra de cada lado da emenda.
    static let longestTransition = 1.0
    static let defaultTransitionDuration = 0.5
    /// As durações do painel da emenda. Um edits.json com outra (até `longestTransition`) continua valendo.
    static let transitionDurations = [0.3, 0.5, 1.0]
    static func nearestTransitionDuration(_ value: Double) -> Double { transitionDurations.min { abs($0 - value) < abs($1 - value) }! }

    /// Na ordem das peças do painel. O nome gravado não muda: arquivos antigos continuam abrindo.
    enum Transition: String, Codable, CaseIterable, Sendable {
        case none       // corte, sem efeito
        case dissolve   // um trecho se dissolve no outro
        case fadeBlack  // escurece até o preto na emenda e volta
        case fadeWhite  // clareia até o branco e volta
        case slide      // o de depois entra pela direita empurrando o de antes
        case wipe       // uma linha passa da esquerda para a direita revelando o de depois
        case zoom       // o de antes aproxima e some enquanto o de depois chega
        case blur       // desfoca, troca e volta ao foco

        /// Mistura as imagens dos dois trechos: o render monta o outro na trilha das sobras. Preto e branco só escurecem
        /// ou clareiam o trecho que está passando.
        var blends: Bool { ![.none, .fadeBlack, .fadeWhite].contains(self) }
    }

    /// Se a gravação salta entre o fim de `before` e o começo deste trecho: só isso é uma emenda (trechos encostados não).
    func jumps(from before: TimeRange) -> Bool { abs(start - before.end) >= 1e-9 }
}

// Na extensão para o init memberwise continuar sintetizado.
extension TimeRange: Codable {
    private enum CodingKeys: String, CodingKey { case start, end, speed, ownSpeed, transition, transitionDuration, sources, volumes, still, blurAreas }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = try c.decode(Double.self, forKey: .start)
        end = try c.decode(Double.self, forKey: .end)
        speed = Self.nearestSpeed(try c.decodeIfPresent(Double.self, forKey: .speed) ?? 1)
        ownSpeed = try c.decodeIfPresent(Bool.self, forKey: .ownSpeed) ?? false
        transition = try c.decodeIfPresent(Transition.self, forKey: .transition) ?? .none
        transitionDuration = try c.decodeIfPresent(Double.self, forKey: .transitionDuration) ?? Self.defaultTransitionDuration
        let chosen = try c.decodeIfPresent([String: Bool].self, forKey: .sources) ?? [:]
        sources = Dictionary(uniqueKeysWithValues: chosen.compactMap { key, on in Edits.Source(rawValue: key).map { ($0, on) } })
        let levels = try c.decodeIfPresent([String: Double].self, forKey: .volumes) ?? [:]
        volumes = Dictionary(uniqueKeysWithValues: levels.compactMap { key, v in Edits.Source(rawValue: key).map { ($0, min(max(v, 0), 1)) } })
        blurAreas = try c.decodeIfPresent([Sides].self, forKey: .blurAreas) ?? []
        still = try c.decodeIfPresent(Bool.self, forKey: .still) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(start, forKey: .start)
        try c.encode(end, forKey: .end)
        if speed != 1 { try c.encode(speed, forKey: .speed) }  // senão todo `off` e trecho antigo passaria a gravar "speed":1
        if ownSpeed { try c.encode(ownSpeed, forKey: .ownSpeed) }
        if transition != .none {  // idem: só a emenda com efeito grava
            try c.encode(transition, forKey: .transition)
            try c.encode(transitionDuration, forKey: .transitionDuration)
        }
        if !sources.isEmpty { try c.encode(sources, forKey: .sources) }
        if !volumes.isEmpty { try c.encode(volumes, forKey: .volumes) }
        if !blurAreas.isEmpty { try c.encode(blurAreas, forKey: .blurAreas) }
        if still { try c.encode(still, forKey: .still) }
    }
}

/// Quatro lados em frações: o espaçamento (1 = 100%) e o recorte da tela gravada (0...0.5).
struct Sides: Codable, Equatable, Hashable, Sendable {
    var top = 0.0
    var bottom = 0.0
    var left = 0.0
    var right = 0.0

    init(top: Double = 0, bottom: Double = 0, left: Double = 0, right: Double = 0) {
        (self.top, self.bottom, self.left, self.right) = (top, bottom, left, right)
    }

    init(all value: Double) { self.init(top: value, bottom: value, left: value, right: value) }

    // Lado que falta fica em zero: um edits.json escrito à mão com só `top` abre.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        top = try c.decodeIfPresent(Double.self, forKey: .top) ?? 0
        bottom = try c.decodeIfPresent(Double.self, forKey: .bottom) ?? 0
        left = try c.decodeIfPresent(Double.self, forKey: .left) ?? 0
        right = try c.decodeIfPresent(Double.self, forKey: .right) ?? 0
    }

    var isZero: Bool { self == Sides() }
    var isUniform: Bool { top == bottom && top == left && top == right }
    var average: Double { (top + bottom + left + right) / 4 }
}

/// Como a tela gravada aparece sobre o fundo.
struct FrameStyle: Codable, Equatable, Sendable {
    var background = Background.gradient("default")
    /// Desfoque do fundo (nunca do vídeo gravado): 0...`maxBlur`, o raio num quadro de 640 pt de largura, escalado para a largura real.
    var blur = 2.0
    var aspect = Aspect.auto
    /// 1 = 100% = 20% do quadro de saída naquele lado (esquerdo e direito sobre a largura, superior e inferior sobre a altura).
    /// Superior e inferior vão até 2,5: o que passa de 1 deixa de ser margem e vira posição vertical (`RenderLayout`).
    var spacing = Sides(all: 0.25)
    /// Os quatro lados andam juntos (um slider só); desvinculados, cada um tem o seu.
    var spacingLinked = true
    /// Quanto da tela gravada é cortado em cada lado, antes de ela entrar no quadro.
    var crop = Sides()
    /// Cantos do vídeo à mostra: fração do lado menor dele, até metade; 0 quando ele enche o quadro.
    var radius = 0.03
    /// 0...1 (`SceneAssets.screenShadow`).
    var shadowStrength = 0.6
    /// Como a câmera se arruma no 9:16 (nas outras proporções não vale).
    var verticalLayout = VerticalLayout.bubble
    /// No 9:16, a tela ocupa o máximo e desliza atrás do mouse (padrão); falso, ela cabe inteira, sem corte.
    var fillsScreen = false
    /// No Dividido, a câmera em cima (padrão) ou embaixo.
    var cameraOnTop = true
    /// No Dividido, a fração da altura útil que a câmera ocupa (`cameraShares`).
    var cameraShare = 1.0 / 3
    /// A proporção e o espaçamento de antes de desligar o "Fundo", para voltarem quando ele liga de novo.
    var backgroundLayout: BackgroundLayout?

    static let cameraShares = 0.25...0.5

    /// Flutuante: a câmera numa bolha sobre a tela; Dividido: a câmera e a tela empilhadas.
    enum VerticalLayout: String, Codable, CaseIterable, Sendable { case bubble, split }

    static let maxBlur = 8.0

    struct BackgroundLayout: Codable, Equatable, Sendable {
        var aspect: Aspect
        var spacing: Sides
        var linked: Bool
    }

    /// O fundo à vista em volta do vídeo; desligado, o vídeo ocupa o quadro (nenhum espaçamento, no Original ou num 9:16 que preenche).
    var hasBackground: Bool { !(spacing.isZero && (aspect == .auto || aspect == .vertical && fillsScreen)) }

    /// O 9:16 com a câmera empilhada com a tela (em vez da bolha).
    var stacked: Bool { aspect == .vertical && verticalLayout == .split }

    /// O desfoque que o render usa: sem fundo, nenhum (o valor fica guardado para quando o fundo voltar).
    var renderedBlur: Double { hasBackground ? blur : 0 }

    enum Aspect: String, Codable, CaseIterable, Sendable {
        case auto       // o tamanho da tela gravada; numa janela, o do monitor onde ela estava
        case wide       // 16:9
        case square     // 1:1
        case portrait   // 4:5
        case vertical   // 9:16

        // 4:3 saiu (e qualquer valor desconhecido): arquivo antigo (edits.json, styles.json) com ele abre no Original.
        init(from decoder: Decoder) throws {
            self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .auto
        }

        /// Como o comando `foca` escreve: o nome em disco, a proporção (`16:9`) ou `original` (o `auto`).
        init?(argument: String) {
            let names = ["original": "auto", "16:9": "wide", "1:1": "square", "4:5": "portrait", "9:16": "vertical"]
            self.init(rawValue: names[argument] ?? argument)
        }

        /// Largura / altura do vídeo de saída; no Automático, a da gravação (`original`).
        func ratio(original: CGSize) -> Double {
            switch self {
            case .auto: original.width > 0 && original.height > 0 ? original.width / original.height : 16 / 9
            case .wide: 16 / 9
            case .square: 1
            case .portrait: 4 / 5
            case .vertical: 9 / 16
            }
        }
    }
}

enum Background: Codable, Equatable, Hashable, Sendable {
    case gradient(String)   // id de um gradiente embutido
    case custom([String], angle: Double)  // degradê da pessoa: 2 a 5 cores "#RRGGBB" igualmente espaçadas, ângulo em graus (CSS: 0 = para cima)
    case color(String)      // "#RRGGBB"
    case wallpaper(String)  // nome de um papel de parede embutido
    case image(URL)         // imagem escolhida pela pessoa
    case video(URL)         // vídeo escolhido pela pessoa: em loop, sempre mudo, no tempo do vídeo editado

    /// O arquivo de uma imagem ou de um vídeo.
    var file: URL? {
        switch self {
        case .image(let url), .video(let url): url
        default: nil
        }
    }

    func replacingFile(_ file: URL) -> Background {
        switch self {
        case .image: .image(file)
        case .video: .video(file)
        default: self
        }
    }
}

struct CursorStyle: Codable, Equatable, Sendable {
    var visible = true
    var size = 1.5         // multiplica o tamanho real do cursor
    var smoothing = 0.6    // 0 = segue o mouse cru; 1 = bem suave
    var clickEffect = true  // liga o efeito no lugar exato de cada clique (`clickStyle`, na cor `clickColor`)
    var clickStyle = ClickStyle.burst
    var clickColor = CursorStyle.gray  // `#RRGGBB`
    var hideWhenIdle = true
    var shape = Shape.modern
    var hideWhileTyping = true  // some ao digitar e volta quando o mouse se mexe ou clica (`CursorTrack.hiddenWhileTyping`)
    /// O pacote de cursor em uso (nome da pasta em `media/cursors/`, ver `CursorPack`): cada papel que ele traz troca o cursor
    /// gravado, e o que não traz fica como estava. nil: vale `shape`.
    var pack: String? = nil
    /// O pacote de efeito de clique em uso (nome da pasta em `media/clicks/`, ver `ClickPack`): vale no lugar de `clickStyle`,
    /// e a cor `clickColor` não se aplica. nil: vale `clickStyle`.
    var clickPack: String? = nil
    var clickSize = 1.0  // multiplica o tamanho do efeito de clique, desenhado ou de pacote, de `clickSizes.lowerBound` a `.upperBound`
    var tilts = true     // o cursor inclina para o lado em que anda, mais quanto mais rápido (`CursorTrack.tilt`)

    static let clickSizes = 0.5...2.0

    enum Shape: String, Codable, CaseIterable, Sendable {
        case system  // o cursor gravado, como estava na tela
        case modern  // seta arredondada de contorno branco no lugar da seta (mão, texto etc. continuam os gravados)
        case dot     // um ponto no lugar de qualquer cursor
    }

    /// Os efeitos de clique, desenhados em `ClickEffect`.
    enum ClickStyle: String, Codable, CaseIterable, Sendable {
        case ripple  // um anel fino que se abre (um por clique: o duplo dá dois)
        case dot     // um disco que cresce e some
        case burst   // oito faíscas em volta
    }

    /// O cinza do efeito de antes (o disco) e o amarelo do anel de antes: um edits.json antigo abre com eles.
    static let gray = "#B4B4BA"
    static let yellow = "#FFCC0A"

    /// O padrão de antes da seta moderna: um edits.json de antes do estilo do cursor abre como era.
    static let legacy = CursorStyle(clickEffect: true, clickStyle: .dot, hideWhenIdle: true, shape: .system, hideWhileTyping: false,
                                     tilts: false)
}

extension FrameStyle {
    private enum CodingKeys: String, CodingKey {
        case background, blur, aspect, spacing, spacingLinked, crop, radius, shadowStrength, verticalLayout, fillsScreen, cameraOnTop, cameraShare, backgroundLayout
    }

    /// As chaves de antes da Cena: `padding` (fração do lado menor do vídeo), `cornerRadius`, `shadow` e `backgroundBlur`.
    private enum Legacy: String, CodingKey { case padding, cornerRadius, shadow, backgroundBlur }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(background, forKey: .background)
        try c.encode(blur, forKey: .blur)
        try c.encode(aspect, forKey: .aspect)
        try c.encode(spacing, forKey: .spacing)
        try c.encode(spacingLinked, forKey: .spacingLinked)
        try c.encode(crop, forKey: .crop)
        try c.encode(radius, forKey: .radius)
        try c.encode(shadowStrength, forKey: .shadowStrength)
        try c.encode(verticalLayout, forKey: .verticalLayout)
        try c.encode(fillsScreen, forKey: .fillsScreen)
        try c.encode(cameraOnTop, forKey: .cameraOnTop)
        try c.encode(cameraShare, forKey: .cameraShare)
        try c.encodeIfPresent(backgroundLayout, forKey: .backgroundLayout)
    }

    // Campo que falta fica no padrão: sem isto, um arquivo antigo falha e as edições somem. Os campos de antes da Cena
    // (`padding`, `cornerRadius`, `shadow`, `backgroundBlur`) viram os novos, para o vídeo abrir com o mesmo visual.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let old = try decoder.container(keyedBy: Legacy.self)
        let d = FrameStyle()
        background = try c.decodeIfPresent(Background.self, forKey: .background) ?? d.background
        aspect = (try? c.decode(String.self, forKey: .aspect)).flatMap(Aspect.init(rawValue:)) ?? .auto  // outro tipo ou valor que saiu não derruba o frame
        if let blur = try c.decodeIfPresent(Double.self, forKey: .blur) {
            self.blur = blur
        } else {
            self.blur = try old.decodeIfPresent(Double.self, forKey: .backgroundBlur).map { Self.blur(fromLegacy: $0, aspect: aspect) } ?? d.blur
        }
        if let spacing = try c.decodeIfPresent(Sides.self, forKey: .spacing) {
            self.spacing = spacing
        } else {
            self.spacing = try old.decodeIfPresent(Double.self, forKey: .padding).map { Self.spacing(fromLegacy: $0, aspect: aspect) } ?? d.spacing
        }
        spacingLinked = try c.decodeIfPresent(Bool.self, forKey: .spacingLinked) ?? spacing.isUniform
        crop = try c.decodeIfPresent(Sides.self, forKey: .crop) ?? d.crop
        radius = try c.decodeIfPresent(Double.self, forKey: .radius) ?? old.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? d.radius
        shadowStrength = try c.decodeIfPresent(Double.self, forKey: .shadowStrength) ?? old.decodeIfPresent(Double.self, forKey: .shadow) ?? d.shadowStrength
        // `fit` e `fill` eram dois layouts da bolha: viram Flutuante sem e com Preencher.
        let stored = try? c.decode(String.self, forKey: .verticalLayout)
        // Sem o campo, a gravação é de antes dos layouts e era sempre o Dividido preenchendo: abre igual. Novas nascem na
        // câmera flutuante com a tela inteira (o padrão).
        verticalLayout = stored == nil ? .split : stored == "fit" || stored == "fill" ? .bubble
            : stored.flatMap(VerticalLayout.init(rawValue:)) ?? d.verticalLayout
        fillsScreen = (try? c.decode(Bool.self, forKey: .fillsScreen)) ?? (stored == nil ? true : stored != "fit")
        cameraOnTop = (try? c.decode(Bool.self, forKey: .cameraOnTop)) ?? d.cameraOnTop
        cameraShare = min(max((try? c.decode(Double.self, forKey: .cameraShare)) ?? d.cameraShare, Self.cameraShares.lowerBound), Self.cameraShares.upperBound)
        backgroundLayout = try? c.decodeIfPresent(BackgroundLayout.self, forKey: .backgroundLayout)
    }

    /// A proporção do quadro de saída que a conversão supõe: a do formato; no Original, 16:9 (o `FrameStyle` não conhece a gravação).
    private static func outputRatio(_ aspect: Aspect) -> Double { aspect.ratio(original: .zero) }

    /// A margem de antes era uma fração do lado menor do quadro, igual nos quatro lados; agora cada lado é uma fração de
    /// 20% da sua dimensão. Em pixels dá o mesmo: esquerdo e direito = 5·p·menor/largura, superior e inferior = 5·p·menor/altura.
    // shortcut: no Original a conversão supõe 16:9; numa tela de outra proporção as margens saem alguns % diferentes.
    static func spacing(fromLegacy padding: Double, aspect: Aspect) -> Sides {
        let ratio = outputRatio(aspect)  // largura / altura
        let p = min(max(padding, 0), 0.45)
        return ratio >= 1 ? Sides(top: 5 * p, bottom: 5 * p, left: 5 * p / ratio, right: 5 * p / ratio)
            : Sides(top: 5 * p * ratio, bottom: 5 * p * ratio, left: 5 * p, right: 5 * p)
    }

    /// O desfoque de antes (0...1) era `b · 0,04 · lado menor`; agora é o raio num quadro de 640 de largura.
    static func blur(fromLegacy value: Double, aspect: Aspect) -> Double {
        let ratio = outputRatio(aspect)
        return min(max(value, 0), 1) * 0.04 * 640 * (ratio >= 1 ? 1 / ratio : 1)
    }
}

extension CursorStyle {
    // Lê edits.json de antes de `shape` existir: sem isto, o arquivo antigo falha e as edições somem.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CursorStyle()
        visible = try c.decodeIfPresent(Bool.self, forKey: .visible) ?? d.visible
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? d.size
        smoothing = try c.decodeIfPresent(Double.self, forKey: .smoothing) ?? d.smoothing
        let oldRing = try decoder.container(keyedBy: OldKey.self).decodeIfPresent(Bool.self, forKey: .clickRing) ?? false
        // Campo que falta é de um arquivo de antes dele: abre como era, não com o padrão novo.
        let disk = try c.decodeIfPresent(Bool.self, forKey: .clickEffect) ?? false
        // Antes eram dois efeitos soltos (disco cinza e anel amarelo): o anel vira a onda amarela, e o disco, o ponto cinza.
        // O alvo que saiu (`target`) não decodifica e cai no padrão, a onda.
        let migrated = !c.contains(.clickStyle) && (oldRing || disk)
        clickEffect = disk || oldRing
        let style = try? c.decodeIfPresent(ClickStyle.self, forKey: .clickStyle)  // valor que saiu não derruba o arquivo
        clickStyle = style ?? (migrated ? (oldRing ? .ripple : .dot) : .ripple)
        // Texto que não é cor o render troca pelo cinza.
        clickColor = try c.decodeIfPresent(String.self, forKey: .clickColor) ?? (migrated && oldRing ? Self.yellow : d.clickColor)
        hideWhenIdle = try c.decodeIfPresent(Bool.self, forKey: .hideWhenIdle) ?? false
        shape = try c.decodeIfPresent(Shape.self, forKey: .shape) ?? Self.legacy.shape  // antes de `shape`, era o do sistema
        hideWhileTyping = try c.decodeIfPresent(Bool.self, forKey: .hideWhileTyping) ?? false  // antes do campo, o cursor ficava à vista
        pack = try c.decodeIfPresent(String.self, forKey: .pack)
        clickPack = try c.decodeIfPresent(String.self, forKey: .clickPack)
        clickSize = min(max(try c.decodeIfPresent(Double.self, forKey: .clickSize) ?? d.clickSize, Self.clickSizes.lowerBound), Self.clickSizes.upperBound)
        tilts = try c.decodeIfPresent(Bool.self, forKey: .tilts) ?? false
    }

    private enum OldKey: String, CodingKey { case clickRing }
}

/// As teclas apertadas, como pílulas por cima do vídeo (`KeystrokeTrack`). A gravação guarda todas as teclas e cliques; o que
/// aparece segue uma regra só (`KeyLabel.isShortcut`): atalhos e teclas especiais, nunca o texto digitado.
struct KeystrokeStyle: Codable, Equatable, Sendable {
    var visible = false  // a pessoa liga quando quer; gravação antiga guarda o que tinha
    var size = 1.0         // multiplica o tamanho da pílula, de `sizes.lowerBound` a `sizes.upperBound`
    var position = GridPosition.bottomLeft
    var lineBreakDelay = 1.0    // segundos entre duas vezes a mesma tecla que ainda juntam na pílula ("⌫ ×3")
    var linger = 1.5            // segundos que a pílula fica depois da última tecla dela
    var fadeDuration = 0.3      // segundos que ela leva para sumir; 0 = some na hora
    var bezelColor = KeystrokeStyle.dark.bezel  // o fundo da pílula, `#RRGGBBAA`
    var textColor = KeystrokeStyle.dark.text    // a letra, `#RRGGBBAA`
    var showClicks = false      // os cliques do mouse também viram pílula ("Click", "⌘ Click")
    var edgeDistance = 0.25     // multiplica a margem até a borda do vídeo: 0 encosta, 1 é a de antes deste padrão

    static let sizes = 0.5...2.0
    static let edgeDistances = 0.0...2.0
    static let lineBreakDelays = 0.2...3.0
    static let lingers = 0.5...5.0
    static let fades = 0.0...1.5
    /// Os dois pares de cores de antes das cores livres: o botão rápido e o `theme` de um edits.json antigo.
    static let dark = (bezel: "#000000BF", text: "#FFFFFFFF")
    static let light = (bezel: "#FFFFFFE6", text: "#000000FF")
}

extension KeystrokeStyle {
    /// O tema de antes das cores livres; só se lê. `display`, `applyModifiers` e `onlyShortcuts`, de antes da regra só, se ignoram.
    private enum LegacyKeys: String, CodingKey { case theme }

    // Campo que falta ou valor que esta versão não conhece (escrito à mão) fica no padrão, sem derrubar o edits.json.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let old = try decoder.container(keyedBy: LegacyKeys.self)
        let d = KeystrokeStyle()
        func number(_ key: CodingKeys, _ range: ClosedRange<Double>, _ standard: Double) -> Double {
            min(max((try? c.decodeIfPresent(Double.self, forKey: key)) ?? standard, range.lowerBound), range.upperBound)
        }
        visible = try c.decodeIfPresent(Bool.self, forKey: .visible) ?? d.visible
        size = number(.size, Self.sizes, d.size)
        // Um `keystrokes` salvo sem o lugar ou a margem é de antes do padrão novo (embaixo à esquerda, 25%): fica onde estava.
        position = (try? c.decodeIfPresent(GridPosition.self, forKey: .position)) ?? .bottomCenter
        lineBreakDelay = number(.lineBreakDelay, Self.lineBreakDelays, d.lineBreakDelay)
        linger = number(.linger, Self.lingers, d.linger)
        fadeDuration = number(.fadeDuration, Self.fades, d.fadeDuration)
        let light = (try? old.decodeIfPresent(String.self, forKey: .theme)) == "light"
        bezelColor = (try? c.decodeIfPresent(String.self, forKey: .bezelColor)) ?? (light ? Self.light.bezel : d.bezelColor)
        textColor = (try? c.decodeIfPresent(String.self, forKey: .textColor)) ?? (light ? Self.light.text : d.textColor)
        showClicks = (try? c.decodeIfPresent(Bool.self, forKey: .showClicks)) ?? d.showClicks
        edgeDistance = number(.edgeDistance, Self.edgeDistances, 1)
    }
}

struct CameraStyle: Codable, Equatable, Sendable {
    var position = GridPosition.bottomRight
    var size = 0.22        // fração do lado menor do vídeo
    var edgeDistance = 1.0 // multiplica a margem da bolha até a borda do vídeo, como nas Teclas: 0 encosta, 1 é a de sempre
    var shape = Shape.circle
    var mirror = true
    var shrinkWhenZoomed = true
    /// A seção Apresentador: a câmera com a borda nítida, com a borda esfumada, escondida, ou o orbe que pulsa com o microfone
    /// sobre a tela no lugar dela (`Edits.presenter`). É a regra do vídeo todo: um trecho que liga a câmera ganha dela, e a
    /// câmera desligada na faixa ganha de tudo menos do trecho (`Edits.isOn`).
    var look = Look.standard
    var followFace = true  // na bolha e no vertical só com a câmera, o corte vai atrás do rosto, dentro do `crop`
    var centersFace = false  // com `followFace`: o rosto sempre no meio, sem a folga em que ele balança parado (`FacePath`)
    var soloSize = 1.0     // só a câmera no vertical (0...1): 1 preenche o 9:16; menos, ela encolhe até a largura do vídeo sobre preto
    var auraColors = ["#FFC48A", "#E2562B"]  // as duas cores do degradê do orbe, `#RRGGBB`
    /// A parte da imagem da câmera que vale em tudo (bolha, só a câmera, dividido): o quanto sai de cada lado, de 0 a
    /// `maxCrop`, na imagem como foi gravada (sem espelhar, origem em cima). Zero em tudo: a imagem inteira.
    var crop = Sides()

    /// "Acompanhar o rosto" em três níveis, gravado em `followFace` e `centersFace`.
    var faceFollow: FaceFollow {
        get { followFace ? (centersFace ? .locked : .gentle) : .off }
        set { (followFace, centersFace) = (newValue != .off, newValue == .locked) }
    }

    static let maxCrop = 0.45
    static let edgeDistances = 0.0...2.0

    /// Círculo, quadrado arredondado e retângulos arredondados largo (16:9) e alto (9:16) (`RenderLayout.bubbleSize`).
    enum Shape: String, Codable, CaseIterable, Sendable { case circle, square, wide, tall }
    /// Desligado; suave, com a folga em que o rosto balança sem mexer o corte; fixo, com o rosto sempre no meio.
    enum FaceFollow: CaseIterable, Sendable { case off, gentle, locked }
    /// `hidden` ("Ocultar", nomeada pela ação) e `orb` tiram a câmera do vídeo; o orbe vai sobre a tela, no lugar dela.
    enum Look: String, Codable, CaseIterable, Sendable {
        case standard, soft, hidden, orb
        var showsCamera: Bool { self == .standard || self == .soft }
    }
}

/// As nove posições de uma peça sobre o vídeo, em grade 3×3, da esquerda para a direita e de cima para baixo.
enum GridPosition: String, Codable, CaseIterable, Sendable {
    case topLeft, topCenter, topRight, middleLeft, middleCenter, middleRight, bottomLeft, bottomCenter, bottomRight

    /// A coluna (0 à esquerda) e a linha (0 em cima) na grade.
    var cell: (column: Int, row: Int) {
        let i = Self.allCases.firstIndex(of: self)!
        return (i % 3, i / 3)
    }
}

extension CameraStyle {
    private enum LegacyKeys: String, CodingKey { case corner }

    // Campo que falta ou valor desconhecido fica no padrão: um "camera" escrito à mão só com parte dos campos não derruba o
    // edits.json. O `show` de antes ("camera", "cameraAndAura", "aura") não se lê: o contorno da aura saiu, e tudo vira o Padrão.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let old = try decoder.container(keyedBy: LegacyKeys.self)
        let d = CameraStyle()
        // `corner` (os quatro cantos de antes) tem os mesmos nomes dos cantos da grade.
        position = (try? c.decodeIfPresent(GridPosition.self, forKey: .position)) ?? (try? old.decodeIfPresent(GridPosition.self, forKey: .corner))
            ?? d.position
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? d.size
        edgeDistance = min(max((try? c.decodeIfPresent(Double.self, forKey: .edgeDistance)) ?? d.edgeDistance, Self.edgeDistances.lowerBound),
                           Self.edgeDistances.upperBound)
        // "roundedRect" (antes do retângulo largo) era desenhado num quadrado.
        let shape = try? c.decodeIfPresent(String.self, forKey: .shape)
        self.shape = shape == "roundedRect" ? .square : shape.flatMap(Shape.init) ?? d.shape
        mirror = try c.decodeIfPresent(Bool.self, forKey: .mirror) ?? d.mirror
        shrinkWhenZoomed = try c.decodeIfPresent(Bool.self, forKey: .shrinkWhenZoomed) ?? d.shrinkWhenZoomed
        look = (try? c.decodeIfPresent(Look.self, forKey: .look)) ?? d.look
        followFace = try c.decodeIfPresent(Bool.self, forKey: .followFace) ?? d.followFace
        centersFace = try c.decodeIfPresent(Bool.self, forKey: .centersFace) ?? d.centersFace
        soloSize = try c.decodeIfPresent(Double.self, forKey: .soloSize) ?? d.soloSize
        auraColors = try c.decodeIfPresent([String].self, forKey: .auraColors) ?? d.auraColors
        let crop = (try? c.decodeIfPresent(Sides.self, forKey: .crop)) ?? d.crop
        func side(_ v: Double) -> Double { min(max(v, 0), Self.maxCrop) }  // sobra pelo menos 10% da imagem em cada eixo
        self.crop = Sides(top: side(crop.top), bottom: side(crop.bottom), left: side(crop.left), right: side(crop.right))
    }
}

struct AudioMix: Codable, Equatable, Sendable {
    var systemVolume = 1.0
    var microphoneVolume = 1.0
    var denoise = true     // a voz gravada sem o ruído de fundo (`Project.cleanMicrophoneURL`)
    var normalize = true   // a voz no mesmo volume do começo ao fim (`Project.normalizedURL`, feito pelo `AudioNormalizer`)
    // `voice` e `voiceOffset` vêm de um projeto com dublagem, feito em outra versão do Foca: aqui só se leem e se gravam de volta.
    var voice: String?  // idioma de uma dublagem em `dubs/`, tocada no lugar do microfone; nil = a voz gravada
    var voiceOffset = 0.0  // segundos que a dublagem é atrasada (negativo adianta), para acertar a sincronia
    var fadeIn = 0.0       // o som da gravação sobe do zero no começo do vídeo
    var fadeOut = 0.0      // e desce até o zero no fim
}

extension AudioMix {
    // Lê edits.json de antes da dublagem: sem isto, o arquivo antigo falha e as edições somem.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        systemVolume = try c.decodeIfPresent(Double.self, forKey: .systemVolume) ?? 1
        microphoneVolume = try c.decodeIfPresent(Double.self, forKey: .microphoneVolume) ?? 1
        denoise = try c.decodeIfPresent(Bool.self, forKey: .denoise) ?? true
        normalize = try c.decodeIfPresent(Bool.self, forKey: .normalize) ?? false  // edits.json de antes do campo: o som da gravação não muda
        voice = try c.decodeIfPresent(String.self, forKey: .voice)
        voiceOffset = try c.decodeIfPresent(Double.self, forKey: .voiceOffset) ?? 0
        fadeIn = try c.decodeIfPresent(Double.self, forKey: .fadeIn) ?? 0
        fadeOut = try c.decodeIfPresent(Double.self, forKey: .fadeOut) ?? 0
    }
}

struct ExportSettings: Codable, Equatable, Sendable {
    // O padrão é o recomendado (Original · 60 · HEVC); um edits.json salvo guarda o seu, então só vídeo novo o recebe.
    var format = Format.mp4
    var resolution = recommendedResolution
    var fps = recommendedFPS
    var codec = recommendedCodec
    var maximumQuality = false
    var gif = GIFSettings()

    static let fpsChoices = [24, 30, 60]

    enum Format: String, Codable, CaseIterable, Sendable { case mp4, gif, jxl }
    enum Resolution: Int, Codable, CaseIterable, Sendable {
        case original = 0, p720 = 720, p1080 = 1080, p1440 = 1440, p2160 = 2160  // lado menor, em pixels; 0 = o da gravação
    }
    enum Codec: String, Codable, CaseIterable, Sendable { case h264, hevc }

    /// O tamanho e o fps do GIF não são ajuste: o `GIFFit` escolhe os que cabem em 10 MB.
    struct GIFSettings: Codable, Equatable, Sendable {
        var loops = true  // repete sem parar; falso toca uma vez

        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            loops = try c.decodeIfPresent(Bool.self, forKey: .loops) ?? GIFSettings().loops
        }
    }

    init() {}
    // Campo ausente ou desconhecido vira o padrão, e um fps fora das escolhas cai na mais próxima: o arquivo sempre abre.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ExportSettings()
        format = (try? c.decodeIfPresent(Format.self, forKey: .format)) ?? d.format
        resolution = (try? c.decodeIfPresent(Resolution.self, forKey: .resolution)) ?? d.resolution
        fps = Self.nearest(try c.decodeIfPresent(Int.self, forKey: .fps), in: Self.fpsChoices) ?? d.fps
        codec = (try? c.decodeIfPresent(Codec.self, forKey: .codec)) ?? d.codec
        maximumQuality = try c.decodeIfPresent(Bool.self, forKey: .maximumQuality) ?? false
        gif = (try? c.decodeIfPresent(GIFSettings.self, forKey: .gif)) ?? d.gif
    }

    // O que o painel marca como recomendado, o equilíbrio entre qualidade e peso: o Original mantém cada pixel da tela (reduzir
    // borra o texto) e, como a tela fica quase sempre parada, pesa só ~65% mais que o Full HD; 60 fps deixa o cursor e o zoom
    // fluidos, e o HEVC pesa ~30% menos que o H.264 na mesma qualidade.
    static let recommendedResolution = Resolution.original
    static let recommendedFPS = 60
    static let recommendedCodec = Codec.hevc

    /// O maior quadro que o chip codifica em H.264. Acima, só o processador: 1 segundo de tela 5K levava 38, contra 1,5 em HEVC.
    static func h264Fits(_ size: CGSize) -> Bool { max(size.width, size.height) <= 4096 && min(size.width, size.height) <= 2304 }

    /// A codificação que sai num vídeo deste tamanho: a escolhida ou, onde o H.264 não cabe, HEVC.
    func codec(at size: CGSize) -> Codec { codec == .h264 && !Self.h264Fits(size) ? .hevc : codec }

    /// Estas escolhas num vídeo novo: a resolução maior que a gravação vira o Original, para nunca aumentá-la sozinha.
    func fitting(originalShortSide: Double) -> ExportSettings {
        var fitted = self
        if Double(resolution.rawValue) > originalShortSide { fitted.resolution = .original }
        return fitted
    }

    fileprivate static func nearest(_ value: Int?, in choices: [Int]) -> Int? {
        value.flatMap { v in choices.min { abs($0 - v) < abs($1 - v) } }
    }
}
