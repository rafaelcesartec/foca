import SwiftUI

/// Os controles em cima do vídeo, só na tela cheia do vídeo, onde a barra da linha do tempo não aparece (no editor
/// normal eles ficam nela, para não atrapalhar a visibilidade). Aparecem com o mouse sobre o cartão; tocando, somem com o
/// cursor 2,5 s depois do último movimento, como no QuickTime. Sem cartão: uma sombra em degradê no pé do vídeo, a linha
/// fina do tempo e ícones claros.
struct VideoControls: View {
    let model: EditorModel
    let active: Bool  // escondidos, ficam na árvore (um menu pode estar aberto) mas a régua para de ler o relógio
    @State private var last = LastTime()

    var body: some View {
        VStack(spacing: 6) {
            ThinSlider(label: "Posição no vídeo", range: 0...max(model.duration, 0.01),
                       value: Binding(get: { if active { last.value = model.clock.time }; return last.value },
                                      set: { model.seek(to: $0) }))
            // Num vídeo estreito (o vertical), a barra completa não cabe: fica só com os botões, menores e juntos.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 2) {
                    PlayButton(model: model)
                    TimeLabel(clock: model.clock, duration: model.duration, chip: false)
                    Spacer(minLength: 8)
                    VolumeControl(model: model)
                    RateButton(model: model)
                    LoopButton(model: model)
                    FullScreenButton(model: model)
                }
                HStack(spacing: 0) {
                    PlayButton(model: model)
                    Spacer(minLength: 4)
                    VolumeControl(model: model, slider: false)
                    RateButton(model: model)
                    LoopButton(model: model)
                    FullScreenButton(model: model)
                }
                .font(.system(size: 11, weight: .medium))
            }
        }
        .font(.system(size: 13, weight: .medium))
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .padding(.top, 28)
        .padding(.bottom, 6)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
        .environment(\.colorScheme, .dark)  // em cima do vídeo, os ícones são claros nos dois temas
    }
}

/// O último instante mostrado na régua: escondida, ela congela aqui durante o esmaecer em vez de pular para o começo.
private final class LastTime { var value = 0.0 }
