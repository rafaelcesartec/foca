import SwiftUI

/// A transição de uma emenda entre dois trechos, no painel do inspetor que o botão dela na faixa abre
/// (`SeamTransitionButton`). `clip` é o trecho que começa na emenda: é nele que a transição fica guardada.
struct SeamTransitionOptions: View {
    let model: EditorModel
    let clip: Int
    @State private var hovered: TimeRange.Transition?

    var body: some View {
        let edits = model.edits
        Text("Entre o trecho \(clip) e o \(clip + 1)")
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .accessibilityAddTraits(.isHeader)
        if edits.startsAtSeam(clip) {
            let range = edits.keep[clip]
            // O corte sem perda: o pedaço que a emenda esconde se vê e volta com um clique.
            if let gap = edits.cutAtSeam(clip) {
                LabeledContent {
                    Button("Restaurar", systemImage: "arrow.uturn.backward") { model.restoreSeam(clip: clip) }
                        .clickable()
                        .help("Devolve ao vídeo o pedaço cortado nesta emenda")
                } label: {
                    Text("\(Self.seconds(gap.duration)) cortados aqui").monospacedDigit()
                }
            }
            // Oito peças com o nome curto embaixo, todas com a mesma imagem: a diferença se vê passando o mouse, que toca o
            // efeito, como nos editores de vídeo.
            ChoiceGrid {
                ForEach(TimeRange.Transition.allCases, id: \.self) { transition in
                    VStack(spacing: Design.Space.xs) {
                        ChoiceTile(title: transition.title, selected: range.transition == transition) {
                            model.setTransition(transition, clip: clip)
                        } face: {
                            TransitionIcon(transition: transition, playing: hovered == transition)
                        }
                        .accessibilityHint(Text(transition.hint))
                        .onHover { inside in
                            if inside { hovered = transition } else if hovered == transition { hovered = nil }
                        }
                        Text(transition.title)
                            .font(.caption)
                            .foregroundStyle(range.transition == transition ? .primary : .secondary)
                            .lineLimit(1)
                            .accessibilityHidden(true)
                    }
                }
            }
            // Três durações, como no iMovie e no Clipchamp: para tutorial não precisa mais. Uma de edits.json antigo marca
            // a mais perto.
            InspectorRow(title: "Duração") {
                Picker(selection: Binding(get: { TimeRange.nearestTransitionDuration(range.transitionDuration) },
                                          set: { value in model.change(named: "Transição") { $0.setTransition(clip, duration: value) } })) {
                    ForEach(TimeRange.transitionDurations, id: \.self) { Text(verbatim: Self.seconds($0)).tag($0) }
                } label: { Text("Duração") }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .clickable()
            }
            .help("Tempo total do efeito, metade antes e metade depois da emenda. O vídeo não fica mais longo.")
            .unavailable(range.transition == .none)
            Button("Usar em todas as emendas", systemImage: "rectangle.stack") {
                model.change(named: "Transição") { $0.useTransitionEverywhere(from: clip) }
            }
            .clickable()
            .help("Copia o tipo e a duração desta emenda para todas as outras do vídeo")
        } else {
            Text("Este trecho não começa numa emenda.").foregroundStyle(.secondary)
        }
    }
}

extension SeamTransitionOptions {
    /// "2,3 s": quanto uma emenda corta, no painel e na dica do botão.
    nonisolated static func seconds(_ value: Double) -> String { "\(value.formatted(.number.precision(.fractionLength(1)))) s" }
}

extension EditorModel {
    /// O Restaurar da emenda: o pedaço cortado volta, o trecho que cresceu fica escolhido (o painel da emenda, que deixou de
    /// existir, sai) e a agulha vai ao começo do que voltou.
    func restoreSeam(clip: Int) {
        guard edits.cutAtSeam(clip) != nil else { return }
        let at = edits.clipEditedStarts[clip]
        _ = change(named: "Restaurar corte") { $0.restoreCut(atSeam: clip) }
        selection = .clip(clip - 1)
        seek(to: at)
    }
}

/// O botão da emenda na faixa de trechos, logo acima da banda da onda (que fica só para marcar intervalo): aparece com o mouse nos
/// trechos vizinhos; a emenda que tem efeito mostra uma marca fixa. Os dois mostram `SeamTransitionOptions` no inspetor.
struct SeamTransitionButton: View {
    static let width = 24.0
    let model: EditorModel
    let clip: Int  // o trecho que começa na emenda
    let transition: TimeRange.Transition  // a desta emenda: recebida, para o botão não ler (e redesenhar com) todas as edições
    let cut: Double?  // quantos segundos da gravação a emenda esconde (`Edits.cutAtSeam`)
    let near: Bool  // o mouse está num dos dois trechos vizinhos
    let roomy: Bool  // cabe um botão sem cobrir o do lado: com a linha do tempo bem recuada, só as marcas ficam
    let shown: Bool  // o painel desta emenda está no inspetor
    @State private var hovering = false

    var body: some View {
        let visible = transition != .none || shown || (roomy && (near || hovering))
        // Num trecho mais estreito que o botão, as marcas das duas emendas dele se encavalavam: fica um ponto, que cresce
        // com o mouse em cima.
        let compact = !roomy && !hovering && !shown
        Button { model.openTransition(clip: clip) } label: {
            Image(systemName: transition == .none ? "plus" : "arrow.triangle.merge")
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(.white)
                .opacity(compact ? 0 : 1)
                .frame(width: compact ? 6 : 14, height: compact ? 6 : 14)
                .background(shown ? Design.accentFill : AnyShapeStyle(.black.opacity(0.62)), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.85), lineWidth: 1))
                .frame(width: Self.width, height: 20)
                .contentShape(Rectangle().inset(by: compact ? 7 : 0))
        }
        .buttonStyle(.plain)
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(visible)  // escondido, não rouba o clique nem a alça dos trechos
        .onHover { hovering = $0 }
        .clickable()
        .tooltip(cut.map { "Transição nesta emenda. \(SeamTransitionOptions.seconds($0)) cortados aqui." } ?? "Transição nesta emenda")
        .accessibilityLabel("Transição na emenda antes do trecho \(clip + 1): \(String(localized: transition.title))")
    }
}

/// A transição na peça. Parada, a mesma imagem nas três (a cena de antes); com o mouse em cima (`playing`), um vídeo de
/// mentira passando por ela desde o começo: a cena de antes (azul, uma bola indo e vindo) vira a de depois (laranja, um
/// quadrado girando) e volta. Com Reduzir movimento, só a imagem.
struct TransitionIcon: View {
    let transition: TimeRange.Transition
    var playing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = Date.now
    static let cycle = 2.4  // segundos: antes, transição, depois, transição de volta
    private static let blue = Color(red: 0.36, green: 0.56, blue: 0.98), orange = Color(red: 0.98, green: 0.6, blue: 0.3)

    var body: some View {
        if playing && !reduceMotion {
            TimelineView(.animation) { context in
                let elapsed = context.date.timeIntervalSince(started)
                frame(phase: elapsed.truncatingRemainder(dividingBy: Self.cycle) / Self.cycle, time: elapsed)
            }
            .onAppear { started = .now }
        } else {
            still
        }
    }

    /// Parada, todas mostram a mesma cena: a diferença só se entende vendo a transição acontecer.
    private var still: some View { frame(phase: 0, time: 0) }

    /// O mesmo efeito do render (`SeamEffect`), em miniatura.
    private func frame(phase: Double, time: Double) -> some View {
        let mix = Self.mix(phase)  // 0: só a cena de antes; 1: só a de depois
        let eased = mix * mix * (3 - 2 * mix)
        return GeometryReader { geometry in
            let width = geometry.size.width
            ZStack {
                switch transition {
                case .none:
                    if mix < 0.5 { before(time: time) } else { after(time: time) }
                case .dissolve:
                    before(time: time)
                    after(time: time).opacity(mix)
                case .fadeBlack, .fadeWhite:
                    if mix < 0.5 { before(time: time) } else { after(time: time) }
                    (transition == .fadeBlack ? Color.black : Color.white).opacity(1 - abs(mix - 0.5) * 2)
                case .slide:
                    before(time: time).offset(x: -eased * width)
                    after(time: time).offset(x: (1 - eased) * width)
                case .wipe:
                    before(time: time)
                    after(time: time).mask(alignment: .leading) { Rectangle().frame(width: eased * width) }
                case .zoom:
                    before(time: time).scaleEffect(1 + 0.3 * eased)
                    after(time: time).scaleEffect(1.15 - 0.15 * eased).opacity(mix)
                case .blur:
                    let radius = sin(.pi * mix) * 4
                    before(time: time).blur(radius: radius)
                    after(time: time).blur(radius: radius).opacity(mix)
                }
            }
            .frame(width: width, height: geometry.size.height)
            .clipped()
        }
    }

    private func before(time: Double) -> some View {
        ZStack {
            Self.blue
            Circle().fill(.white.opacity(0.9)).frame(width: 14, height: 14).offset(x: sin(time * 3) * 11)
        }
    }

    private func after(time: Double) -> some View {
        ZStack {
            Self.orange
            RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.9)).frame(width: 14, height: 14).rotationEffect(.radians(time * 2))
        }
    }

    /// Em que ponto da troca está a fase do ciclo: parado em cada cena, com 15% do ciclo para ir e 15% para voltar.
    static func mix(_ phase: Double) -> Double {
        switch phase {
        case ..<0.35: 0
        case ..<0.5: (phase - 0.35) / 0.15
        case ..<0.85: 1
        default: 1 - (phase - 0.85) / 0.15
        }
    }

}

extension TimeRange.Transition {
    var title: LocalizedStringResource {
        switch self {
        case .none: "Corte"
        case .dissolve: "Dissolver"
        case .fadeBlack: "Preto"
        case .fadeWhite: "Branco"
        case .slide: "Deslizar"
        case .wipe: "Varredura"
        case .zoom: "Zoom"
        case .blur: "Desfoque"
        }
    }

    /// Para o VoiceOver: o que o efeito faz, já que a peça só mostra.
    var hint: LocalizedStringResource {
        switch self {
        case .none: "Um trecho acaba e o outro começa na hora, sem efeito."
        case .dissolve: "Um trecho se mistura no outro."
        case .fadeBlack: "Escurece até o preto e clareia no próximo trecho."
        case .fadeWhite: "Clareia até o branco e volta no próximo trecho."
        case .slide: "O próximo trecho entra pela direita empurrando o anterior."
        case .wipe: "Uma linha passa da esquerda para a direita revelando o próximo trecho."
        case .zoom: "O trecho aproxima e some enquanto o próximo chega."
        case .blur: "Desfoca, troca de trecho e volta ao foco."
        }
    }
}
