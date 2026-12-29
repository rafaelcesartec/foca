import AVFoundation
import SwiftUI

/// Uma faixa de músicas e efeitos no tempo do vídeo editado. Arrastar move, também para outra faixa; as bordas
/// aparam; Delete tira. Clique duplo no vazio ou um arquivo solto nela põe um áudio ali.
struct MediaTrack: View {
    let model: EditorModel
    let pps: Double
    let kind: MediaKind
    let lane: Int
    let visible: CGRect
    @State private var fileLengths: [String: Double] = [:]  // para aparar sem passar do fim do arquivo
    @State private var lifted = false  // um bloco desta faixa sendo arrastado para outra: fica por cima das vizinhas
    @State private var dropping: Double?  // x de um arquivo sendo arrastado por cima

    /// Distância entre uma faixa de áudio e a seguinte: a altura dela mais o espaço da pilha (6), no EditorTimeline.
    static let rowPitch = EditorTimeline.laneHeight + 6

    var body: some View {
        let sounds = model.edits[keyPath: kind.clips]
        let here = sounds.indices.filter { sounds[$0].lane == lane && sounds[$0].language == nil }  // a voz dublada não aparece
        ZStack(alignment: .topLeading) {
            Design.shape(Design.Radius.clip).fill(Design.Surface.well)
            EmptySpaceAdder(model: model, pps: pps, title: "Adicionar áudio",
                            occupied: here.map { TimeRange(start: sounds[$0].start, end: sounds[$0].start + sounds[$0].length) }) {
                model.chooseMedia(kind, at: $0.start, lane: lane)
            }
            // O escolhido continua vivo fora da janela: sumir no meio do arrasto cancelaria o gesto.
            ForEach(here.filter { onScreen(TimeRange(start: sounds[$0].start, end: sounds[$0].start + sounds[$0].length), pps: pps, visible: visible)
                                  || model.selected.contains(.media(kind, $0)) }, id: \.self) { i in
                Clip(model: model, pps: pps, kind: kind, index: i, clip: sounds[i], fileLength: fileLengths[sounds[i].file] ?? .infinity,
                     span: visibleSpan(x: sounds[i].start * pps, width: sounds[i].length * pps, visible: visible), lifted: $lifted)
            }
            if let x = dropping {
                Rectangle().fill(Color.accentColor).frame(width: 1.5).offset(x: x).allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], delegate: AudioDrop(model: model, pps: pps, lane: lane, at: $dropping))
        .zIndex(lifted ? 1 : 0)
        .task(id: sounds.map(\.file)) {
            for file in Set(sounds.map(\.file)) where fileLengths[file] == nil {
                fileLengths[file] = try? await AVURLAsset(url: model.project.mediaFolder.appending(path: file)).load(.duration).seconds
            }
        }
    }

    private struct Clip: View {
        let model: EditorModel
        let pps: Double
        let kind: MediaKind
        let index: Int
        let clip: MediaClip
        let fileLength: Double
        let span: ClosedRange<Double>
        @Binding var lifted: Bool
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.timelineEdgeDrag) private var edgeDrag
        @GestureState private var moving = false
        @State private var trimming = false
        @State private var dragging = false
        @State private var hovering = false
        @State private var rows = 0  // faixas acima (-) ou abaixo (+) para onde o arrasto está levando

        var body: some View {
            let i = index
            let selected = model.selected.contains(.media(kind, i))
            let width = max(clip.length * pps, 4)
            let shape = Design.shape(Design.Radius.clip)
            shape
                .fill(Design.TrackColor.audio)
                .overlay {
                    if clip.presenter?.usesAudio != false {
                        WaveformView(url: model.project.mediaFolder.appending(path: clip.file), from: clip.offset, pps: pps, span: span)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    // Começa depois da bolinha do fade de entrada e não pega o clique: a bolinha fica livre para arrastar.
                    let knob = min(max(clip.fadeIn * pps, FadeOverlay.inset), width - FadeOverlay.inset)
                    let icon = clip.presenter == nil ? "music.note" : model.edits.needsSync(i) ? "exclamationmark.triangle" : "person.crop.circle"
                    Label(clip.file, systemImage: icon)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.58), in: Capsule())
                        .stickyLeading(x: clip.start * pps, width: width, base: 6, minimum: knob + 10)
                        .padding(.bottom, 4)
                        .allowsHitTesting(false)
                }
                .overlay {  // por cima do nome
                    if clip.presenter?.usesAudio != false {
                        FadeOverlay(fadeIn: clip.fadeIn, fadeOut: clip.fadeOut, pps: pps) { fadeIn, fadeOut in
                            model.drag { $0.setFade(kind, i, in: fadeIn, out: fadeOut) }
                        } end: { model.endGesture() }
                    }
                }
                .overlay(shape.strokeBorder(.white.opacity(0.2), lineWidth: 0.75))
                .selectionRing(selected, in: shape)
                .clipShape(shape)
                .overlay(alignment: .topLeading) {
                    if moving || trimming { TimeBadge(time: clip.length).padding(5) }
                }
                // As alças só no bloco escolhido ou sob o mouse, como nas frases.
                .overlay(alignment: .leading) {
                    if selected || hovering {
                    EdgeHandle(blockWidth: width) { dx in
                        model.selection = .media(kind, i)
                        trimming = true
                        let video = model.duration
                        model.drag { edits in
                            guard edits[keyPath: kind.clips].indices.contains(i) else { return }  // apagado no meio do arrasto
                            let target = model.snapped(edits[keyPath: kind.clips][i].start + dx / pps, pps: pps, excluding: .media(kind, i), playhead: true)
                            edits.resizeMedia(kind, i, start: target, fileLength: fileLength, videoDuration: video)
                        }
                    } endGesture: { trimming = false; model.endGesture() }
                    }
                }
                .overlay(alignment: .trailing) {
                    if selected || hovering {
                    EdgeHandle(blockWidth: width) { dx in
                        model.selection = .media(kind, i)
                        trimming = true
                        let video = model.duration
                        model.drag { edits in
                            guard edits[keyPath: kind.clips].indices.contains(i) else { return }
                            let end = edits[keyPath: kind.clips][i].start + edits[keyPath: kind.clips][i].length + dx / pps
                            edits.resizeMedia(kind, i, end: model.snapped(end, pps: pps, excluding: .media(kind, i), playhead: true), fileLength: fileLength, videoDuration: video)
                        }
                    } endGesture: { trimming = false; model.endGesture() }
                    }
                }
                .frame(width: width)
                .onHover { inside in
                    withAnimation(Design.snappy(reduceMotion)) { hovering = inside }
                }
                .accessibilityElement()
                .accessibilityLabel(clip.presenter == nil ? Text("Áudio: \(clip.file)") : Text("Apresentador: \(clip.file)"))
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { model.click(.media(kind, i), at: clip.start, count: 1, shift: false, command: false) }
                .itemOptions(.media(kind, i), model: model)
                .help("\(clip.file): clique para volume e fades no inspetor; arraste para mover, inclusive para outra faixa; as bordas aparam")
                // Antes do `.offset`: depois dele a área de cursor do AppKit fica no começo da faixa e a mão pisca com a seta.
                .grabbable(dragging: moving)
                .offset(x: clip.start * pps, y: Double(rows) * MediaTrack.rowPitch)
                .onTapGesture(coordinateSpace: .named(timelineSpace)) { location in
                    model.click(.media(kind, i), at: location.x / max(pps, 1e-6))
                }
                .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named(timelineSpace))
                    .updating($moving) { _, state, _ in state = true }
                    .onChanged { value in
                        dragging = true
                        edgeDrag(value.location.x)
                        model.selection = .media(kind, i)
                        move(value, commit: false)
                    }
                    .onEnded { value in
                        move(value, commit: true)
                        finish()
                    })
                // Vista removida no meio do arrasto: o SwiftUI cancela o gesto sem onEnded.
                .onDisappear { if dragging { finish() } }
        }

        /// Para os lados, o bloco anda no tempo; para cima ou para baixo, só se desenha na faixa de destino e muda de
        /// faixa ao soltar (mudar antes tiraria esta vista do lugar e cortaria o gesto). Lá ocupado: volta para a sua.
        private func move(_ value: DragGesture.Value, commit: Bool) {
            let i = index, video = model.duration
            let target = model.edits.lane(kind, from: clip.lane, rows: Int((value.translation.height / MediaTrack.rowPitch).rounded()))
            rows = commit ? 0 : target.rows
            lifted = rows != 0
            model.drag { edits in
                guard edits[keyPath: kind.clips].indices.contains(i) else { return }
                let start = edits[keyPath: kind.clips][i].start + value.translation.width / pps
                let shift = model.snapShift(start: start, end: start + edits[keyPath: kind.clips][i].length, pps: pps, excluding: .media(kind, i))
                if target.lane != edits[keyPath: kind.clips][i].lane {
                    if commit {
                        if edits.moveMedia(kind, i, toLane: target.lane, start: start + shift, videoDuration: video) { return }
                    } else {  // os vizinhos desta faixa não seguram o bloco que está indo para outra
                        edits[keyPath: kind.clips][i].start = min(max(0, start + shift), max(0, video - Edits.minClip))
                        return
                    }
                }
                edits.moveMedia(kind, i, toStart: start + shift, videoDuration: video)
            }
        }

        private func finish() {
            dragging = false
            rows = 0
            lifted = false
            model.endGesture()
            edgeDrag(nil)
        }
    }
}

/// A forma da onda de um arquivo a partir de `from` segundos dele, na escala da linha do tempo, ocupando a largura
/// que tiver. Na voz, a pausa é uma linha fina e a fala, relevo.
struct WaveformView: View {
    let url: URL
    let from: Double
    let pps: Double
    let span: ClosedRange<Double>  // a parte do bloco à vista: só ela é desenhada
    var speech = false  // a voz: a pausa segue o limiar do corte de silêncios (`Waveforms.load`)
    var gain = 1.0  // o volume que se ouve: as barras baixam junto; 0 deixa só a linha
    var half = Half.whole

    /// Onde as barras ficam: a banda inteira, ou a metade de cima (a voz) e a de baixo (o som da tela) quando há os dois.
    enum Half { case whole, top, bottom }

    var body: some View {
        let levels = Waveforms.shared.levels[url]
        let from = from + span.lowerBound / max(pps, 1e-6)
        Canvas { context, size in
            guard let levels else { return }
            Self.draw(context, levels: levels, from: from, pps: pps, width: size.width, limit: size.width, height: size.height, speech: speech,
                      gain: gain, half: half)
        }
        .drawn(in: span)
        .allowsHitTesting(false)
        .task(id: url) { await Waveforms.shared.load(url, speech: speech) }
    }

    /// Onde começa (a partir do bloco) a primeira barra que aparece, num bloco que começa em `origin` no desenho: as de
    /// antes ficam fora dele, e num trecho longo com a linha do tempo ampliada seriam milhares.
    nonisolated static func firstBar(origin: Double, step: Double) -> Double { max(0, (-origin / step).rounded(.down)) * step }

    /// As barras de `levels` a partir de `from` segundos do arquivo, num bloco que começa em `origin` e tem `width` no
    /// desenho; só as que caem em `0..<limit` (a largura do desenho).
    static func draw(_ context: GraphicsContext, levels: [Float], from: Double, pps: Double, at origin: Double = 0, width: Double,
                     limit: Double, height: Double, speech: Bool, gain: Double = 1, half: Half = .whole) {
        guard !levels.isEmpty, pps > 0 else { return }
        let window = Waveforms.window
        let step = max(2, window * pps)  // uma barra a cada 2 pt, no mínimo
        if speech, half != .bottom { context.fill(Path(CGRect(x: origin, y: height / 2 - 0.5, width: width, height: 1)), with: .color(.white.opacity(0.3))) }
        guard gain > 0 else { return }  // o som desligado: só a linha do meio
        let room = half == .whole ? height - 4 : height / 2 - 2
        var x = firstBar(origin: origin, step: step)
        while x < width, origin + x < limit {
            // A barra é o mais alto do trecho que ela cobre.
            let lo = Int(((from + x / pps) / window).rounded(.down)), hi = Int(((from + (x + step) / pps) / window).rounded(.up))
            if hi > 0, lo < levels.count, let peak = levels[max(lo, 0)..<min(max(hi, lo + 1), levels.count)].max(), peak > 0 {
                let bar = max(1.5, Double(peak) * room * min(gain, 1))
                let barWidth = max(1.2, step - 1)
                let y = switch half { case .whole: (height - bar) / 2; case .top: height / 2 - bar; case .bottom: height / 2 }
                context.fill(Path(roundedRect: CGRect(x: origin + x, y: y, width: barWidth, height: bar), cornerRadius: barWidth / 2),
                             with: .color(half == .bottom ? Design.TrackColor.screenWave : .white.opacity(0.82)))
            }
            x += step
        }
    }
}

/// O fade de um bloco de som: a parte mais baixa escurecida e uma bolinha em cada ponta para arrastar para dentro.
/// `fadeIn`/`fadeOut` nil: esta parte não tem aquela ponta.
private struct FadeOverlay: View {
    let fadeIn: Double?
    let fadeOut: Double?
    let pps: Double
    let change: (_ fadeIn: Double?, _ fadeOut: Double?) -> Void
    let end: () -> Void
    @State private var start: Double?

    /// Sem fade, a bolinha fica a esta distância da ponta: fora das alças de aparar (8 pt), que ficam por cima.
    static let inset = 14.0

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width, height = geometry.size.height
            ZStack(alignment: .topLeading) {
                Path { path in
                    if let fadeIn, fadeIn > 0 {
                        path.addLines([.zero, CGPoint(x: fadeIn * pps, y: 0), CGPoint(x: 0, y: height)])
                        path.closeSubpath()
                    }
                    if let fadeOut, fadeOut > 0 {
                        path.addLines([CGPoint(x: width, y: 0), CGPoint(x: width - fadeOut * pps, y: 0), CGPoint(x: width, y: height)])
                        path.closeSubpath()
                    }
                }
                .fill(.black.opacity(0.4))
                .allowsHitTesting(false)
                if let fadeIn {
                    knob(x: min(max(fadeIn * pps, Self.inset), width - Self.inset), help: "Arraste para o som entrar subindo") { dx in
                        change(max(0, (start ?? fadeIn) + dx / pps), nil)
                    } begin: { start = fadeIn }
                }
                if let fadeOut {
                    knob(x: max(min(width - fadeOut * pps, width - Self.inset), Self.inset), help: "Arraste para o som sair baixando") { dx in
                        change(nil, max(0, (start ?? fadeOut) - dx / pps))
                    } begin: { start = fadeOut }
                }
            }
        }
    }

    private func knob(x: Double, help: LocalizedStringResource, drag: @escaping (Double) -> Void, begin: @escaping () -> Void) -> some View {
        Circle()
            .fill(.white)
            .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 0.5))
            .frame(width: 9, height: 9)
            .padding(4)  // área de pegar maior que a bolinha
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    if start == nil { begin() }
                    drag(value.translation.width)
                }
                .onEnded { _ in
                    start = nil
                    end()
                })
            .onDisappear { if start != nil { start = nil; end() } }
            .cursor(.resizeLeftRight)
            .tooltip(help)
            .position(x: x, y: 8)  // por último: antes, o gesto, o cursor e a dica valeriam para o bloco inteiro
    }
}
