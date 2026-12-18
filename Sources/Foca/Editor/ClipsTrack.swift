import SwiftUI

/// "0,25×", "2×": a velocidade de um trecho, na faixa e no painel dele.
func formatSpeed(_ speed: Double) -> String { "\(speed.formatted(.number.precision(.fractionLength(0...2))))×" }

struct ClipsTrack: View {
    let model: EditorModel
    let pps: Double
    let visible: CGRect  // a janela que as faixas desenham (`EditorTimeline.window`)
    let thumbnails: Bool
    @State private var hover = ClipHover()

    /// A banda da onda, embaixo de cada trecho: com as miniaturas, uma faixa fina sob elas; sem, ela cresce até o selo.
    static func waveBand(thumbnails: Bool) -> Double { thumbnails ? 15 : 24 }

    /// Um som da banda: o arquivo e o quanto se ouve dele em cada trecho (0: desligado).
    struct Wave: Equatable {
        let url: URL
        let source: Edits.Source
        let gains: [Double]
        func gain(_ i: Int) -> Double { gains.indices.contains(i) ? gains[i] : 1 }
    }

    /// Os sons da banda, na ordem: a voz (sem ruído, quando já existe) e o som da tela.
    fileprivate static func waves(_ model: EditorModel) -> [Wave] {
        guard let info = model.info else { return [] }
        let voice = info.hasMicrophone ? (model.cleanVoiceReady ? model.project.cleanMicrophoneURL : model.project.microphone(denoised: true)) : nil
        let screen = info.hasSystemAudio ? model.project.screenURL : nil
        return [(voice, Edits.Source.microphone), (screen, .system)].compactMap { url, source in
            url.map { Wave(url: $0, source: source, gains: model.edits.keep.indices.map { model.edits.audible(source, clip: $0, hasCamera: info.hasCamera) }) }
        }
    }

    /// Os que se desenham e onde: só os já lidos, sem o som da tela mudo a gravação toda (nada tocou); com dois, a voz
    /// em cima e o som da tela embaixo, e um só ocupa a banda inteira.
    static func drawn(_ waves: [Wave]) -> [(wave: Wave, levels: [Float], half: WaveformView.Half)] {
        let ready = waves.compactMap { wave in
            Waveforms.shared.levels[wave.url].flatMap { wave.source == .system && !$0.contains { $0 > 0 } ? nil : (wave, $0) }
        }
        return ready.enumerated().map { n, item in (item.0, item.1, ready.count == 1 ? .whole : n == 0 ? .top : .bottom) }
    }

    /// O selo do trecho ("0:21.3 · 2×") quando ele cabe inteiro no bloco de `width`; nil quando não cabe, em vez de "0:0…".
    /// `icon`: o ícone de escolhas próprias vai junto. `measure`: a largura do texto.
    static func badge(duration: Double, speed: Double, icon: Bool, width: Double,
                      measure: (String) -> Double = { textWidth($0, size: 10) }) -> String? {
        guard width > 22 else { return nil }  // nem o recuo cabe: poupa medir o texto de centenas de trechos estreitos
        let text = formatTime(duration) + (speed == 1 ? "" : " · " + formatSpeed(speed))
        return measure(text) + (icon ? 15 : 0) + 22 <= width ? text : nil  // 22: o recuo do selo e o dele no bloco
    }

    /// Ao aparar, junto da borda: a duração nova e quanto mudou ("0:04.2 · −1,3 s").
    static func trimLabel(duration: Double, before: Double) -> String {
        let delta = ((duration - before) * 10).rounded() / 10
        return formatTime(duration) + " · " + (delta < 0 ? "−" : "+") + TranscriptCutter.seconds(abs(delta))
    }

    /// A borda aparada encostou na ponta da gravação: não há mais o que crescer (a borda fica vermelha).
    static func atRecordingEdge(_ clip: TimeRange, start: Bool, duration: Double) -> Bool {
        start ? clip.start <= 1e-6 : clip.end >= duration - 1e-6
    }

    /// Os trechos que tocam `visible` (pontos da linha do tempo), de `starts` (começo de cada um no vídeo editado, em
    /// ordem) e `total` (o fim do último). Só eles viram vista: numa gravação longa com centenas de trechos, montar todos
    /// pesava cada quadro tocando.
    static func shown(starts: [Double], total: Double, pps: Double, in visible: CGRect) -> Range<Int> {
        guard pps > 0, !visible.isEmpty else { return 0..<0 }
        // O primeiro que termina depois do começo da janela; o fim de um é o começo do seguinte.
        let first = firstIndex(starts.count) { ($0 + 1 < starts.count ? starts[$0 + 1] : total) * pps > visible.minX }
        let last = firstIndex(starts.count) { starts[$0] * pps >= visible.maxX }
        return first..<max(first, last)
    }

    /// A largura do bloco de um trecho, com 1 pt de vão de cada lado.
    nonisolated static func width(_ clip: TimeRange, pps: Double) -> Double { max(clip.editedDuration * pps - 2, 2) }

    /// O bloco tem o que mostrar além do contorno (o selo mais curto, "0:00.0", pede uns 52 pt): é uma vista. Mais
    /// estreito, é só desenho (`ThinClips`), até o mouse chegar ou ele ser escolhido.
    nonisolated static func wide(_ clip: TimeRange, pps: Double) -> Bool { width(clip, pps: pps) >= 50 }

    /// Os trechos que têm vista mesmo estreitos: o escolhido, o que está sob o mouse e o arrastado ou aparado.
    fileprivate static func live(model: EditorModel, hover: ClipHover) -> Set<Int> {
        var live = Set([hover.index, hover.moving?.i, hover.trim?.i].compactMap { $0 })
        if case .clip(let i) = model.selection { live.insert(i) }
        return live
    }

    /// Arrastar um trecho, do bloco dele ou, quando ainda é só desenho, da faixa (`ThinItemTouch`): leva a outra junção, e o
    /// vídeo só é remontado ao soltar.
    fileprivate static func drag(_ i: Int, _ value: DragGesture.Value, model: EditorModel, hover: ClipHover, pps: Double) {
        model.selection = .clip(i)
        if hover.moving == nil { model.skim(to: nil) }  // arrastar não pode mostrar o quadro de onde o mouse entrou
        hover.moving = (i, value.translation.width, value.location.x / max(pps, 1e-6))
    }

    /// Soltou o trecho; `value` nil: o gesto foi cancelado e o trecho fica onde estava.
    fileprivate static func drop(_ i: Int, _ value: DragGesture.Value?, model: EditorModel, hover: ClipHover, pps: Double) {
        hover.moving = nil
        if let value { model.moveClip(i, toward: value.location.x / max(pps, 1e-6)) }
    }

    /// O trecho que toca em `t` (tempo editado), de `starts` (o começo de cada um, em ordem) e `total` (o fim do último).
    nonisolated static func clip(at t: Double, starts: [Double], total: Double) -> Int? {
        guard t >= 0, t < total, !starts.isEmpty else { return nil }
        return max(0, firstIndex(starts.count) { starts[$0] > t } - 1)
    }

    /// O que o VoiceOver lê num trecho: uma frase inteira por combinação, para cada idioma ordenar como quiser.
    static func accessibilityText(_ i: Int, _ clip: TimeRange) -> String {
        let time = formatTime(clip.editedDuration), speed = formatSpeed(clip.speed)
        return switch (clip.speed == 1, clip.hasOwnChoices) {
        case (true, false): String(localized: "Trecho \(i + 1), \(time)")
        case (true, true): String(localized: "Trecho \(i + 1), \(time), com fontes próprias")
        case (false, false): String(localized: "Trecho \(i + 1), \(time), velocidade \(speed)")
        case (false, true): String(localized: "Trecho \(i + 1), \(time), velocidade \(speed), com fontes próprias")
        }
    }

    /// Quantos trechos vizinhos formam um grupo (`ClipChunk`).
    nonisolated static let chunkSize = 16

    /// Os grupos com algum trecho de `shown`, mais os dos trechos arrastados ou aparados (`lifted`), que continuam vivos
    /// fora da janela: sumir cancelaria o gesto.
    nonisolated static func chunks(shown: Range<Int>, lifted: [Int], size: Int = chunkSize) -> [Int] {
        let inWindow = shown.isEmpty ? [] : Array(shown.lowerBound / size...(shown.upperBound - 1) / size)
        return Set(inWindow + lifted.map { $0 / size }).sorted()
    }

    /// O primeiro de `0..<count` em que `test` vale (`count` se nenhum), para um `test` falso e depois só verdadeiro.
    private nonisolated static func firstIndex(_ count: Int, where test: (Int) -> Bool) -> Int {
        var lo = 0, hi = count
        while lo < hi {
            let mid = (lo + hi) / 2
            if test(mid) { hi = mid } else { lo = mid + 1 }
        }
        return lo
    }

    var body: some View {
        let keep = model.edits.keep
        let starts = model.edits.clipEditedStarts
        let moving = hover.moving
        let waves = Self.waves(model), band = Self.waveBand(thumbnails: thumbnails)
        let shown = Self.shown(starts: starts, total: model.duration, pps: pps, in: visible)
        // O grupo do trecho arrastado ou aparado sobe por cima dos vizinhos e da onda da faixa: os trechos dele desenham a sua.
        let raised = Set([moving?.i, hover.trim?.i].compactMap { $0 }.map { $0 / Self.chunkSize })
        let narrow = shown.filter { !Self.wide(keep[$0], pps: pps) }.map {
            ThinItem(id: $0, x: starts[$0] * pps + 1, width: Self.width(keep[$0], pps: pps))
        }
        ZStack(alignment: .leading) {
            Color.clear
            // Os trechos estreitos demais para ter ponteiro próprio usam o da faixa.
            Color.clear.frame(width: model.duration * pps).grabbable()
            // Onde o trecho arrastado vai cair.
            if let moving {
                let j = model.edits.clipJunction(nearest: moving.at)
                let x = (j < starts.count ? starts[j] : model.duration) * pps
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: 3)
                    .offset(x: x - 1.5)
                    .zIndex(2)
                // Onde o trecho vai começar se for solto ali.
                TimeBadge(time: model.edits.movedClipStart(moving.i, to: j))
                    .frame(maxHeight: .infinity, alignment: .top)
                    .offset(x: x + 5, y: 4)
                    .zIndex(2)
            }
            ThinClips(model: model, hover: hover, narrow: narrow, pps: pps, visible: visible, band: band)
            ClipChunks(model: model, hover: hover, pps: pps, band: band)
            // A onda da voz de todos os trechos num desenho só, por cima dos blocos e por baixo das marcas de silêncio.
            ClipWaves(keep: keep, starts: starts, shown: shown.filter { !raised.contains($0 / Self.chunkSize) }, pps: pps, visible: visible,
                      waves: waves, selected: Array(shown).filter { model.selected.contains(.clip($0)) })
                .frame(height: band)
                .frame(maxHeight: .infinity, alignment: .bottom)
            SilenceMarks(model: model, pps: pps, visible: visible, band: band)
                .zIndex(1)  // um grupo que subiu não cobre as marcas dos vizinhos do trecho aparado
            // Um botão de transição em cada emenda, por cima dos trechos; some enquanto um trecho é arrastado.
            if moving == nil {
                ClipSeams(model: model, hover: hover, shown: shown, pps: pps, band: band)
                    .zIndex(1)  // um grupo que subiu não cobre as emendas dos vizinhos
            }
        }
        // O trecho sob o ponteiro, pela posição e na faixa inteira: vale também com o mouse sobre uma alça ou um botão de
        // emenda, e para os trechos que são só desenho.
        .onContinuousHover(coordinateSpace: .named(timelineSpace)) { [hover] phase in
            guard NSEvent.pressedMouseButtons == 0 else { return }  // um arrasto em andamento não perde a vista do trecho
            var i: Int?
            if case .active(let point) = phase { i = Self.clip(at: point.x / max(pps, 1e-6), starts: starts, total: model.duration) }
            guard hover.index != i else { return }
            if let old = hover.index, model.hovered == .clip(old) { model.hovered = nil }
            hover.index = i
            if let i { model.hovered = .clip(i) }
        }
    }
}

/// As emendas da janela que têm o que mostrar. À parte da faixa: lê o trecho sob o mouse, e a faixa inteira não se refaz
/// a cada trecho por onde ele passa.
private struct ClipSeams: View {
    let model: EditorModel
    let hover: ClipHover
    let shown: Range<Int>
    let pps: Double
    let band: Double

    var body: some View {
        let keep = model.edits.keep, starts = model.edits.clipEditedStarts
        let roomy = { (i: Int) in min(keep[i - 1].editedDuration, keep[i].editedDuration) * pps >= SeamTransitionButton.width }
        // Sem transição, só entre os dois trechos do mouse e com lugar para o botão: o de cada emenda da janela,
        // escondido, custava oito vistas de AppKit a cada passo da pinça. Fora da lista, e não um `if` dentro dela:
        // centenas de emendas vazias entravam e saíam a cada troca da janela.
        let under = hover.index
        let seams = (max(shown.lowerBound, 1)..<max(shown.upperBound, 1)).filter { i in
            model.edits.startsAtSeam(i)
                && (keep[i].transition != .none || model.inspectorItem == .seam(i) || (roomy(i) && (under == i || under == i - 1)))
        }
        ZStack(alignment: .leading) {
            Color.clear.allowsHitTesting(false)
            ForEach(seams, id: \.self) { i in
                Seam(model: model, hover: hover, clip: i, transition: keep[i].transition, cut: model.edits.cutAtSeam(i)?.duration,
                     roomy: roomy(i))
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, band)
                    .offset(x: starts[i] * pps - SeamTransitionButton.width / 2)
            }
        }
    }
}

/// Os trechos estreitos da janela: o desenho dos que não têm vista e o clique neles (`ThinItem`). À parte da faixa: só
/// isto e os grupos leem o trecho sob o mouse.
private struct ThinClips: View {
    let model: EditorModel
    let hover: ClipHover
    let narrow: [ThinItem]
    let pps: Double
    let visible: CGRect
    let band: Double
    @Environment(\.timelineEdgeDrag) private var edgeDrag
    @State private var labels = Labels()

    /// O que o VoiceOver lê de cada trecho, guardado: montar a frase de centenas deles a cada passo da pinça pesava.
    @MainActor private final class Labels {
        private var known: [Int: (clip: TimeRange, text: String)] = [:]

        func text(_ i: Int, _ clip: TimeRange) -> String {
            if let found = known[i], found.clip == clip { return found.text }
            let text = ClipsTrack.accessibilityText(i, clip)
            known[i] = (clip, text)
            return text
        }
    }

    var body: some View {
        let keep = model.edits.keep, selected = model.selected
        let live = ClipsTrack.live(model: model, hover: hover)
        let labels = labels
        WindowCanvas(visible: visible) { context, size, place in
            let shape = Design.shape(Design.Radius.track)
            for item in narrow where !live.contains(item.id) {
                let (x, width) = place(item.x, item.width)
                guard x < size.width, x + width > 0 else { continue }
                let rect = CGRect(x: x, y: 0, width: width, height: size.height), on = selected.contains(.clip(item.id))
                var layer = context
                layer.clip(to: shape.path(in: rect))
                layer.fill(Path(rect), with: .color(Color.accentColor.opacity(on ? 0.16 : 0.03)))
                layer.fill(Path(CGRect(x: x, y: size.height - band, width: width, height: band)), with: .color(.black.opacity(0.55)))
                layer.stroke(shape.inset(by: 0.375).path(in: rect), with: .color(.white.opacity(0.2)), lineWidth: 0.75)
                if on {
                    layer.stroke(shape.inset(by: 0.75).path(in: rect), with: .color(Design.TrackColor.ring), lineWidth: 1.5)
                    // Num trecho de 2 ou 3 pt o fio de dentro não tem onde caber.
                    if width > 4 { layer.stroke(shape.inset(by: 1.875).path(in: rect), with: .color(Design.TrackColor.ringInner), lineWidth: 0.75) }
                }
            }
        }
        ThinItemTouch(items: narrow,
                      label: { i in live.contains(i) || !keep.indices.contains(i) ? nil : labels.text(i, keep[i]) },
                      click: { i, x in model.click(.clip(i), at: x / max(pps, 1e-6)) },
                      options: { model.openOptions(.clip($0)) },
                      drag: { i, value in
                          ClipsTrack.drag(i, value, model: model, hover: hover, pps: pps)
                          edgeDrag(value.location.x)
                      },
                      drop: { i, value in
                          edgeDrag(nil)
                          ClipsTrack.drop(i, value, model: model, hover: hover, pps: pps)
                      })
    }
}

/// Os blocos dos trechos perto da vista, em grupos fixos de vizinhos que entram e saem inteiros. Com os blocos numa lista
/// só, cada troca da janela refazia a lista e o layout de centenas deles, mesmo com quatro blocos novos; assim o SwiftUI
/// pula os grupos que não mudaram. À parte da faixa: só isto lê `near`, que muda a cada oitavo de tela rolado.
private struct ClipChunks: View {
    let model: EditorModel
    let hover: ClipHover
    let pps: Double
    let band: Double
    @Environment(TimelineViewport.self) private var viewport: TimelineViewport?

    var body: some View {
        let count = model.edits.keep.count, size = ClipsTrack.chunkSize
        let lifted = [hover.moving?.i, hover.trim?.i].compactMap { $0 }.filter { $0 < count }
        let shown = ClipsTrack.shown(starts: model.edits.clipEditedStarts, total: model.duration, pps: pps, in: viewport?.near ?? .zero)
        ForEach(ClipsTrack.chunks(shown: shown, lifted: lifted), id: \.self) { c in
            ClipChunk(model: model, hover: hover, range: c * size..<min((c + 1) * size, count), pps: pps, band: band)
                .zIndex(lifted.contains { $0 / size == c } ? 1 : 0)  // o arrastado e a etiqueta do aparo passam por cima do grupo vizinho
        }
    }
}

/// Um grupo: os trechos de `range`, numa camada só dele, que isola o layout dos de fora.
private struct ClipChunk: View {
    let model: EditorModel
    let hover: ClipHover
    let range: Range<Int>
    let pps: Double
    let band: Double
    @Environment(TimelineViewport.self) private var viewport: TimelineViewport?

    var body: some View {
        let keep = model.edits.keep
        let starts = model.edits.clipEditedStarts
        let moving = hover.moving, trim = hover.trim?.i
        let hasCamera = model.info?.hasCamera == true
        // Com um trecho arrastado ou aparado, o grupo sobe por cima da onda da faixa (`ClipChunks`): cada um desenha a sua.
        let waves = [moving?.i, trim].contains { $0.map(range.contains) == true } ? ClipsTrack.waves(model) : nil
        let live = ClipsTrack.live(model: model, hover: hover)
        ZStack(alignment: .leading) {
            // Cada trecho recebe só valores: num arrasto, o SwiftUI refaz o que mudou (o trecho arrastado, ou os que
            // mudam de lugar ao aparar) e pula os outros, em vez de refazer todos a cada movimento do mouse.
            // Os estreitos são só desenho (`ThinClips`), até o mouse chegar ou serem escolhidos.
            ForEach(range.clamped(to: 0..<keep.count).filter { ClipsTrack.wide(keep[$0], pps: pps) || live.contains($0) }, id: \.self) { i in
                let lifted = moving?.i == i || trim == i
                ClipBlock(model: model, hover: hover, i: i, clip: keep[i], start: starts[i], pps: pps, band: band,
                          wave: waves.map { ($0, visibleSpan(x: starts[i] * pps + 1, width: max(keep[i].editedDuration * pps - 2, 2), visible: viewport?.window ?? .zero)) },
                          selected: model.selected.contains(.clip(i)), chosen: model.selection == .clip(i),
                          auto: model.edits.autoCameraActs(on: keep[i], hasCamera: hasCamera) && keep[i].sources.isEmpty,
                          dx: moving?.i == i ? moving?.dx : nil)
                    .zIndex(lifted ? 1 : 0)  // a etiqueta do aparo passa por cima do vizinho
            }
        }
    }
}

/// Um trecho da faixa: o bloco com a duração, as alças, o clique e o arrasto para mudar a ordem.
private struct ClipBlock: View {
    let model: EditorModel
    let hover: ClipHover
    let i: Int
    let clip: TimeRange
    let start: Double
    let pps: Double
    let band: Double  // altura da banda da onda
    let wave: (waves: [ClipsTrack.Wave], span: ClosedRange<Double>)?  // só no trecho arrastado ou aparado; a dos outros é de `ClipWaves`
    let selected: Bool  // na seleção (pode haver vários)
    let chosen: Bool  // o único escolhido: mostra as alças do meio
    let auto: Bool  // tela parada: a câmera automática mostra só a câmera aqui
    let dx: Double?  // quanto andou, se é o trecho sendo arrastado
    @Environment(\.timelineEdgeDrag) private var edgeDrag

    static var height: Double { EditorTimeline.filmHeight }  // a faixa Gravação

    var body: some View {
        let width = ClipsTrack.width(clip, pps: pps)
        let detailed = width >= detailWidth
        let clipShape = Design.shape(Design.Radius.track)
        let own = clip.hasOwnChoices  // o trecho escolheu fontes ou velocidade diferentes da faixa
        // As miniaturas aparecem por baixo: o bloco é só o contorno, um véu leve e a duração.
        clipShape
            .fill(Color.accentColor.opacity(selected ? 0.16 : 0.03))
            // A banda da voz: um véu escuro deixa a onda branca passar de 3:1 até sobre uma miniatura branca, nos dois
            // temas. A onda vem por cima de todos os blocos, num desenho só (`ClipWaves`).
            .overlay(alignment: .bottom) {
                ZStack {
                    Color.black.opacity(0.55)
                    // Com a velocidade do trecho, a onda se comprime ou estica junto com ele.
                    if let wave {
                        ForEach(ClipsTrack.drawn(wave.waves), id: \.wave.url) { w in
                            WaveformView(url: w.wave.url, from: clip.start, pps: pps / clip.speed, span: wave.span, speech: true,
                                         gain: w.wave.gain(i), half: w.half)
                        }
                    }
                }
                .frame(height: band)
            }
            .overlay(alignment: .topLeading) {
                // Aparando, a etiqueta junto da borda já diz a duração.
                if hover.trim?.i != i, let badge = ClipsTrack.badge(duration: clip.editedDuration, speed: clip.speed, icon: own, width: width) {
                    HStack(spacing: 3) {
                        if own { Image(systemName: "slider.horizontal.3").accessibilityHidden(true) }
                        Text(badge)
                    }
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.62), in: Capsule())
                    .padding(5)
                    .stickyLeading(x: start * pps + 1, width: width)  // o rótulo fica no pedaço à vista
                }
            }
            .overlay(clipShape.strokeBorder(.white.opacity(0.2), lineWidth: 0.75))
            .selectionRing(selected, in: clipShape)
            .clipShape(clipShape)
            .contentShape(Rectangle())
            .grabbable(dragging: dx != nil, when: detailed || dx != nil)
            // As alças ficam nas miniaturas para deixar livres as marcas de silêncio na onda.
            .overlay(alignment: .topLeading) {
                ClipGrip(model: model, hover: hover, pps: pps, i: i, start: true, chosen: chosen, width: width)
                    .frame(height: max(0, ClipBlock.height - band))
            }
            .overlay(alignment: .topTrailing) {
                ClipGrip(model: model, hover: hover, pps: pps, i: i, start: false, chosen: chosen, width: width)
                    .frame(height: max(0, ClipBlock.height - band))
            }
            .frame(width: width)
            .modifier(ClipAccessibility(model: model, i: i, clip: clip, start: start, selected: selected))
            .itemOptions(.clip(i), model: model)
            .opacity(dx != nil ? 0.75 : 1)
            .help(own ? Text("Este trecho tem tela, câmera ou som diferentes do vídeo todo. Clique duplo mostra as opções dele no inspetor; arraste para mudar a ordem")
                  : auto ? Text("A câmera automática mostra só você neste trecho. Para ligar a tela aqui, use o botão direito; arraste para mudar a ordem")
                  : Text("Clique para ir até aqui; clique duplo mostra as opções no inspetor; arraste para mudar a ordem"))
            .offset(x: start * pps + 1 + (dx ?? 0))
            // Clicar escolhe o trecho e leva a agulha até o ponto clicado. Medido na linha do tempo: depois do `.offset`,
            // o espaço local já inclui o começo do trecho, e somar `start` de novo pulava para a frente.
            .onTapGesture(coordinateSpace: .named(timelineSpace)) { location in
                model.click(.clip(i), at: location.x / max(pps, 1e-6))
            }
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named(timelineSpace))
                .onChanged { value in
                    ClipsTrack.drag(i, value, model: model, hover: hover, pps: pps)
                    edgeDrag(value.location.x)
                }
                .onEnded { value in
                    edgeDrag(nil)
                    ClipsTrack.drop(i, value, model: model, hover: hover, pps: pps)
                })
            .onDisappear { if hover.moving?.i == i { hover.moving = nil; edgeDrag(nil) } }  // gesto cancelado sem onEnded
    }

}

/// O que o VoiceOver lê e faz num trecho. À parte do bloco porque nada aqui depende da escala: a cada passo do zoom o
/// SwiftUI refaz o bloco e pula isto, em vez de montar de novo a frase de centenas de trechos.
private struct ClipAccessibility: ViewModifier {
    let model: EditorModel
    let i: Int
    let clip: TimeRange
    let start: Double
    let selected: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityElement()
            .accessibilityLabel(ClipsTrack.accessibilityText(i, clip))
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.click(.clip(i), at: start, count: 1, shift: false, command: false) }
    }
}

/// O que muda a cada movimento do mouse na faixa, fora do `@State` dela e dos valores de cada trecho: o trecho sob o mouse
/// (só as alças e os botões de emenda leem) e o trecho sendo arrastado para outra posição.
@MainActor @Observable
private final class ClipHover {
    var index: Int?  // o trecho sob o ponteiro, pela posição (`ClipsTrack`): estreito, ganha a vista dele enquanto o mouse está ali
    /// Trecho sendo arrastado: quanto andou e onde o ponteiro está (tempo editado).
    var moving: (i: Int, dx: Double, at: Double)?
    /// Trecho sendo aparado, por qual borda e a duração dele antes do arrasto.
    var trim: (i: Int, start: Bool, before: Double)?
}

/// A alça de aparar de uma ponta do trecho, só no trecho escolhido ou sob o mouse.
private struct ClipGrip: View {
    let model: EditorModel
    let hover: ClipHover
    let pps: Double
    let i: Int
    let start: Bool
    let chosen: Bool
    let width: Double

    var body: some View {
        if chosen || hover.index == i {
            let clip = model.edits.keep.indices.contains(i) ? model.edits.keep[i] : nil
            let trim = hover.trim.flatMap { $0.i == i && $0.start == start ? $0 : nil }  // só a borda arrastada
            EdgeHandle(blockWidth: width, limit: trim != nil && clip.map {
                ClipsTrack.atRecordingEdge($0, start: start, duration: model.info?.duration ?? .infinity)
            } == true) { dx in
                model.selection = .clip(i)  // esticar para fora do trecho tira o mouse dele; sem isto a alça sairia e o gesto cairia
                if trim == nil { hover.trim = (i, start, clip?.editedDuration ?? 0) }
                model.dragClipEdge(i, start: start, by: dx, pps: pps)
            } endGesture: {
                hover.trim = nil
                model.endGesture()
            }
            .overlay(alignment: start ? .topLeading : .topTrailing) {
                if let trim, let clip {
                    TimeBadge(ClipsTrack.trimLabel(duration: clip.editedDuration, before: trim.before))
                        .padding(5)
                        .offset(x: start ? 4 : -4)
                }
            }
        }
    }
}

private struct Seam: View {
    let model: EditorModel
    let hover: ClipHover
    let clip: Int
    let transition: TimeRange.Transition
    let cut: Double?
    let roomy: Bool

    var body: some View {
        SeamTransitionButton(model: model, clip: clip, transition: transition, cut: cut,
                             near: hover.index == clip || hover.index == clip - 1, roomy: roomy,
                             shown: model.inspectorItem == .seam(clip))
    }
}

/// Opaco dentro de cada trecho, na mesma forma e lugar dos blocos da faixa, e vazado no vão entre eles.
struct ClipShapes: View {
    let keep: [TimeRange]
    let pps: Double

    var body: some View {
        Canvas { context, size in
            var start = 0.0  // o começo de cada trecho no vídeo editado: a soma dos de antes
            for clip in keep {
                let rect = CGRect(x: start * pps + 1, y: 0, width: max(clip.editedDuration * pps - 2, 2), height: size.height)
                context.fill(Design.shape(Design.Radius.track).path(in: rect), with: .color(.black))
                start += clip.editedDuration
            }
        }
    }
}

/// Opaco onde a tela aparece e vazado onde ela está desligada: a máscara que tira dali as miniaturas da tela.
struct OffHoles: View {
    let pieces: [TimeRange]
    let pps: Double

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            context.blendMode = .clear
            for piece in pieces {
                context.fill(Path(CGRect(x: piece.start * pps, y: 0, width: piece.duration * pps, height: size.height)), with: .color(.black))
            }
        }
    }
}

/// Onde a tela está desligada (inclusive num trecho da câmera automática) o vídeo é só a câmera: um véu da cor dela, contorno e o
/// ícone, por cima das miniaturas da câmera que a máscara da tela deixa ver.
struct CameraOnlyPieces: View {
    let pieces: [TimeRange]
    let pps: Double

    var body: some View {
        let shape = Design.shape(Design.Radius.track)
        ZStack(alignment: .leading) {
            Color.clear
            ForEach(pieces.indices, id: \.self) { n in
                let width = max(pieces[n].duration * pps - 1, 4)
                shape
                    .fill(Design.TrackColor.camera.opacity(0.18))
                    .overlay(shape.strokeBorder(Design.TrackColor.camera.opacity(0.8), lineWidth: 1))
                    .overlay(alignment: .topTrailing) {  // embaixo fica a banda da onda
                        if width >= 24 {
                            Image(systemName: "person.crop.square")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(3)
                                .background(Design.TrackColor.camera, in: Design.shape(Design.Radius.small))
                                .padding(4)
                        }
                    }
                    .frame(width: width)
                    .offset(x: pieces[n].start * pps)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension Edits.Source {
    var title: LocalizedStringResource {
        switch self {
        case .screen: "Tela"
        case .camera: "Câmera"
        case .system: "Som da tela"
        case .microphone: "Microfone"
        }
    }
}
