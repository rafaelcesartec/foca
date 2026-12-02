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

    /// A voz que a onda mostra: o microfone (sem ruído, quando já existe) ou, sem ele, o som da tela.
    private static func voice(_ model: EditorModel) -> URL? {
        guard let info = model.info else { return nil }
        if info.hasMicrophone { return model.cleanVoiceReady ? model.project.cleanMicrophoneURL : model.project.microphone(denoised: true) }
        return info.hasSystemAudio ? model.project.screenURL : nil
    }

    /// O selo do trecho ("0:21.3 · 2×") quando ele cabe inteiro no bloco de `width`; nil quando não cabe, em vez de "0:0…".
    /// `icon`: o ícone de escolhas próprias vai junto. `measure`: a largura do texto.
    static func badge(duration: Double, speed: Double, icon: Bool, width: Double,
                      measure: (String) -> Double = { textWidth($0, size: 10) }) -> String? {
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

    var body: some View {
        let keep = model.edits.keep
        let starts = model.edits.clipEditedStarts
        let moving = hover.moving
        let hasCamera = model.info?.hasCamera == true
        let voice = Self.voice(model), band = Self.waveBand(thumbnails: thumbnails)
        ZStack(alignment: .leading) {
            Color.clear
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
            // Cada trecho recebe só valores: num arrasto, o SwiftUI refaz o que mudou (o trecho arrastado, ou os que
            // mudam de lugar ao aparar) e pula os outros, em vez de refazer todos a cada movimento do mouse.
            ForEach(keep.indices, id: \.self) { i in
                ClipBlock(model: model, hover: hover, i: i, clip: keep[i], start: starts[i], pps: pps,
                          span: visibleSpan(x: starts[i] * pps + 1, width: max(keep[i].editedDuration * pps - 2, 2), visible: visible),
                          voice: voice, band: band,
                          selected: model.selected.contains(.clip(i)), chosen: model.selection == .clip(i),
                          auto: model.edits.autoCameraActs(on: keep[i], hasCamera: hasCamera) && keep[i].sources.isEmpty,
                          dx: moving?.i == i ? moving?.dx : nil)
                    .zIndex(moving?.i == i || hover.trim?.i == i ? 1 : 0)  // a etiqueta do aparo passa por cima do vizinho
            }
            SilenceMarks(model: model, pps: pps, visible: visible, band: band)
            // Um botão de transição em cada emenda, por cima dos trechos; some enquanto um trecho é arrastado.
            if moving == nil {
                ForEach(1..<max(keep.count, 1), id: \.self) { i in
                    if model.edits.startsAtSeam(i) {
                        Seam(model: model, hover: hover, clip: i, transition: keep[i].transition, cut: model.edits.cutAtSeam(i)?.duration,
                             roomy: min(keep[i - 1].editedDuration, keep[i].editedDuration) * pps >= SeamTransitionButton.width)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .padding(.bottom, band)  // a banda da onda é só dela: marcar intervalo começa até numa emenda
                            .offset(x: starts[i] * pps - SeamTransitionButton.width / 2)
                    }
                }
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
    let span: ClosedRange<Double>  // a parte do bloco à vista: só ela desenha a onda
    let voice: URL?
    let band: Double  // altura da banda da onda
    let selected: Bool  // na seleção (pode haver vários)
    let chosen: Bool  // o único escolhido: mostra as alças do meio
    let auto: Bool  // tela parada: a câmera automática mostra só a câmera aqui
    let dx: Double?  // quanto andou, se é o trecho sendo arrastado
    @Environment(\.timelineEdgeDrag) private var edgeDrag

    static var height: Double { EditorTimeline.filmHeight }  // a faixa Gravação

    var body: some View {
        let width = max(clip.editedDuration * pps - 2, 2)
        let clipShape = Design.shape(Design.Radius.track)
        let own = clip.hasOwnChoices  // o trecho escolheu fontes ou velocidade diferentes da faixa
        // As miniaturas aparecem por baixo: o bloco é só o contorno, um véu leve e a duração.
        clipShape
            .fill(Color.accentColor.opacity(selected ? 0.16 : 0.03))
            // A voz embaixo, sobre um véu escuro que a deixa ler em cima das miniaturas e nos dois temas. Com a
            // velocidade do trecho, a onda se comprime ou estica junto com ele.
            .overlay(alignment: .bottom) {
                ZStack {
                    Color.black.opacity(0.55)  // a onda branca passa de 3:1 até sobre uma miniatura branca
                    if let voice { WaveformView(url: voice, from: clip.start, pps: pps / clip.speed, span: span, speech: true) }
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
            // Duas áreas que não se cobrem, cada uma com o seu ponteiro: as miniaturas mudam a ordem; a onda marca um intervalo.
            .overlay(alignment: .top) {
                Color.clear
                    .frame(height: max(0, ClipBlock.height - band))
                    .contentShape(Rectangle())
                    .grabbable(dragging: dx != nil)
            }
            .overlay(alignment: .bottom) { MarkBand(model: model, pps: pps).frame(height: band) }
            // Alças só no trecho escolhido ou sob o mouse, as das pontas também: alças vizinhas não brigam pelo lugar. Só na
            // altura das miniaturas: a banda da onda fica inteira para marcar intervalo.
            .overlay(alignment: .topLeading) {
                ClipGrip(model: model, hover: hover, pps: pps, i: i, start: true, chosen: chosen, width: width)
                    .frame(height: max(0, ClipBlock.height - band))
            }
            .overlay(alignment: .topTrailing) {
                ClipGrip(model: model, hover: hover, pps: pps, i: i, start: false, chosen: chosen, width: width)
                    .frame(height: max(0, ClipBlock.height - band))
            }
            .frame(width: width)
            .onHover { hover.index = $0 ? i : (hover.index == i ? nil : hover.index) }
            .accessibilityElement()
            .accessibilityLabel(accessibilityText(own: own))
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.click(.clip(i), at: start, count: 1, shift: false, command: false) }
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
            // Arrastar leva o trecho para outra junção; o vídeo só é remontado ao soltar.
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named(timelineSpace))
                .onChanged { value in
                    model.selection = .clip(i)
                    if hover.moving == nil { model.skim(to: nil) }  // arrastar não pode mostrar o quadro de onde o mouse entrou
                    hover.moving = (i, value.translation.width, value.location.x / max(pps, 1e-6))
                    edgeDrag(value.location.x)
                }
                .onEnded { value in
                    hover.moving = nil
                    edgeDrag(nil)
                    model.moveClip(i, toward: value.location.x / max(pps, 1e-6))
                })
            .onDisappear { if hover.moving?.i == i { hover.moving = nil; edgeDrag(nil) } }  // gesto cancelado sem onEnded
    }

    /// Uma frase inteira por combinação, para cada idioma ordenar como quiser.
    private func accessibilityText(own: Bool) -> String {
        let time = formatTime(clip.editedDuration), speed = formatSpeed(clip.speed)
        return switch (clip.speed == 1, own) {
        case (true, false): String(localized: "Trecho \(i + 1), \(time)")
        case (true, true): String(localized: "Trecho \(i + 1), \(time), com fontes próprias")
        case (false, false): String(localized: "Trecho \(i + 1), \(time), velocidade \(speed)")
        case (false, true): String(localized: "Trecho \(i + 1), \(time), velocidade \(speed), com fontes próprias")
        }
    }
}

/// A banda da onda num trecho: arrastar nela marca um intervalo, que pode atravessar vários trechos, com o ímã nas
/// duas pontas. Um clique continua sendo o do trecho (escolher e levar a agulha). Antes do `.offset` do bloco, como os
/// outros ponteiros.
private struct MarkBand: View {
    let model: EditorModel
    let pps: Double
    @Environment(\.timelineEdgeDrag) private var edgeDrag
    @State private var marking = false

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .cursor(.iBeam)
            .tooltip("Arraste para marcar um intervalo")
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named(timelineSpace))
                .onChanged { value in
                    marking = true
                    model.beginGesture()  // a guia do ímã e a escala parada; sem edição, não vira passo de desfazer
                    let from = model.snapped(value.startLocation.x / max(pps, 1e-6), pps: pps, playhead: true)
                    let to = model.snapped(value.location.x / max(pps, 1e-6), pps: pps, playhead: true)  // a guia fica na ponta que anda
                    model.range = TimeRange.marked(from: from, to: to, duration: model.duration)
                    edgeDrag(value.location.x)
                }
                .onEnded { _ in finish() })
            .onDisappear { if marking { finish() } }  // gesto cancelado sem onEnded
    }

    private func finish() {
        marking = false
        model.endGesture()
        edgeDrag(nil)
    }
}

/// O que muda a cada movimento do mouse na faixa, fora do `@State` dela e dos valores de cada trecho: o trecho sob o mouse
/// (só as alças e os botões de emenda leem) e o trecho sendo arrastado para outra posição.
@MainActor @Observable
private final class ClipHover {
    var index: Int?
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
