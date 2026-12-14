import SwiftUI

/// Os botões de reprodução que a barra da linha do tempo e os controles da tela cheia do vídeo dividem: cada um segue
/// o tema do lugar onde está.
struct PlayButton: View {
    let model: EditorModel

    var body: some View {
        let title: LocalizedStringResource = model.clock.isPlaying ? "Pausar" : "Reproduzir"
        Button(title,
               systemImage: model.clock.isPlaying ? "pause.fill" : "play.fill") { model.togglePlay() }
            .contentTransition(.symbolEffect(.replace))
            .chromeButton()
            .clickable()
            .tooltip(title, shortcut: EditorShortcut.playPause.label)
    }
}

/// Mudo e, se couber, a régua do volume ao lado.
struct VolumeControl: View {
    let model: EditorModel
    var slider = true

    var body: some View {
        let silent = model.muted || model.volume == 0
        toggleButton(silent ? "Ligar o som" : "Silenciar", volumeSymbol, on: false) {
            // Volume em zero já é mudo: só inverter `muted` deixaria a prévia sem som.
            if model.volume == 0 { model.volume = 1; model.muted = false } else { model.muted.toggle() }
        }
        .clickable()
        .tooltip(silent ? "Ligar o som da prévia" : "Silenciar a prévia")
        if slider {
            ThinSlider(label: "Volume", range: 0...1,
                       value: Binding(get: { model.muted ? 0 : model.volume }, set: { model.volume = $0; model.muted = false }))
                .frame(width: 64)
                .padding(.trailing, 6)
        }
    }

    private var volumeSymbol: String {
        model.muted || model.volume == 0 ? "speaker.slash.fill"
            : model.volume < 0.34 ? "speaker.wave.1.fill" : model.volume < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
    }
}

struct FullScreenButton: View {
    let model: EditorModel

    var body: some View {
        let title: LocalizedStringResource = model.videoOnly ? "Sair da tela cheia" : "Tela cheia"
        Button(title,
               systemImage: model.videoOnly ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") {
            toggleVideoOnly(model)
        }
        .chromeButton()
        .clickable()
        .tooltip(title, shortcut: model.videoOnly ? "esc" : EditorShortcut.fullScreen.label)
    }
}

/// Régua fina como a dos players da web: a linha engrossa e a bolinha aparece com o mouse em cima. Fica num tipo
/// próprio para só ela redesenhar a cada tick do relógio. Segue a cor do tema (clara sobre o vídeo, escura na barra).
struct ThinSlider: View {
    let label: LocalizedStringResource
    let range: ClosedRange<Double>
    @Binding var value: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var dragging = false

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let fraction = (min(max(value, range.lowerBound), range.upperBound) - range.lowerBound) / (range.upperBound - range.lowerBound)
            let active = hovering || dragging
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.3))
                Capsule().fill(Color.primary).frame(width: width * fraction)
            }
            .frame(height: active ? 5 : 3)
            .overlay(alignment: .leading) {
                Circle()
                    .fill(Color.primary)
                    .frame(width: 12, height: 12)
                    .scaleEffect(active ? 1 : 0.01)
                    .offset(x: width * fraction - 6)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    dragging = true
                    value = range.lowerBound + min(max(drag.location.x / max(width, 1), 0), 1) * (range.upperBound - range.lowerBound)
                }
                .onEnded { _ in dragging = false })
        }
        .frame(height: 14)
        .onHover { hovering = $0 }
        .animation(Design.snappy(reduceMotion), value: hovering || dragging)
        .grabbable(dragging: dragging)
        .accessibilityRepresentation { Slider(value: $value, in: range) { Text(label) } }
    }
}

/// Um clique passa para a próxima velocidade (1×, 1,5×, 2×), na hora e sem animação: dois cliques rápidos levam a 2×
/// sem esperar. A largura não muda com o número, para o botão não pular nem empurrar os vizinhos.
struct RateButton: View {
    let model: EditorModel
    var showsLabel = false

    var body: some View {
        // Durante o J/L o player anda numa velocidade que não é a escolhida no botão: mostra a real.
        let shown = model.clock.rate != 0 ? Double(abs(model.clock.rate)) : model.playbackRate
        Button { model.cycleRate() } label: {
            HStack(spacing: 0) {
                if showsLabel { Text("Prévia") }
                Text(Self.title(shown)).frame(width: 34)
            }
            .font(.caption.weight(.semibold).monospacedDigit())
        }
        .buttonStyle(ActOnPress())
        .labelStyle(.titleOnly)
        .chromeButton(active: shown != 1)
        .accessibilityLabel("Velocidade da prévia")
        .accessibilityValue(Self.title(shown))
        .clickable()
        .tooltip("Velocidade da prévia: só para assistir aqui, o vídeo exportado não muda")
    }

    static func title(_ rate: Double) -> String {
        rate.formatted(.number.precision(.fractionLength(0...1))) + "×"
    }
}

/// Age ao apertar, não ao soltar, e sem o esmaecido de botão pressionado: num clique duplo o número passa por 1,5× e
/// chega a 2× junto com o vídeo, em vez de ficar apagado até soltar.
/// Usa o mesmo arrasto de distância zero das réguas, que responde também em cima do vídeo.
private struct ActOnPress: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Pressable(configuration: configuration) }

    private struct Pressable: View {
        let configuration: Configuration
        @State private var pressed = false  // um aperto vale um passo, mesmo se o mouse mexer antes de soltar

        var body: some View {
            configuration.label
                .frame(minWidth: 28, minHeight: 28)  // a pílula inteira do `chromeButton`, onde a mão aparece
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !pressed else { return }
                        pressed = true
                        configuration.trigger()
                    }
                    .onEnded { _ in pressed = false })
        }
    }
}

struct LoopButton: View {
    let model: EditorModel

    var body: some View {
        toggleButton("Repetir", "repeat", on: model.loops) { model.loops.toggle() }
            .clickable()
            .tooltip(model.loops ? "Repetir ligado" : "Repetir", shortcut: EditorShortcut.loop.label)
    }
}
