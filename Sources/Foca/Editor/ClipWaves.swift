import SwiftUI

/// O som de todos os trechos à vista num desenho só (a voz e o som da tela, cada um no volume que se ouve no trecho), na banda de baixo da faixa Gravação e por cima dos blocos. O véu
/// escuro da banda é de cada bloco, e o trecho arrastado ou aparado, que sobe, desenha a sua. Uma onda por trecho refazia
/// centenas de desenhos a cada passo do zoom e a cada quadro tocando, numa gravação longa.
struct ClipWaves: View {
    let keep: [TimeRange]
    let starts: [Double]  // começo de cada trecho no vídeo editado
    let shown: [Int]  // os trechos que viraram bloco
    let pps: Double
    let visible: CGRect  // a janela que as faixas desenham
    let waves: [ClipsTrack.Wave]
    let selected: [Int]
    @Environment(\.displayScale) private var scale

    var body: some View {
        let loaded = ClipsTrack.drawn(waves)
        // Só sobre a janela: a linha do tempo inteira pode ter centenas de milhares de pontos.
        Canvas { context, size in
            guard !loaded.isEmpty else { return }
            let shape = Design.shape(Design.Radius.track), block = EditorTimeline.filmHeight
            // Nos pixels da tela, como o SwiftUI põe os blocos: num ponto quebrado as barras saem borradas.
            func snapped(_ x: Double) -> Double { (x * scale).rounded() / scale }
            let origin = snapped(visible.minX)
            for i in shown where keep.indices.contains(i) && starts.indices.contains(i) {
                let clip = keep[i], left = starts[i] * pps + 1
                let x = snapped(left) - origin, width = snapped(left + max(clip.editedDuration * pps - 2, 2)) - snapped(left)
                guard x < size.width, x + width > 0 else { continue }
                var layer = context
                // Dentro do bloco, com os cantos dele; no escolhido, também dentro do anel (1,5 + 0,75 pt).
                layer.clip(to: shape.inset(by: selected.contains(i) ? 2.25 : 0)
                    .path(in: CGRect(x: x, y: size.height - block, width: width, height: block)))
                // Com a velocidade do trecho, a onda se comprime ou estica junto com ele.
                for (wave, levels, half) in loaded {
                    WaveformView.draw(layer, levels: levels, from: clip.start, pps: pps / clip.speed, at: x, width: width,
                                      limit: size.width, height: size.height, speech: true, gain: wave.gain(i), half: half)
                }
            }
        }
        .frame(width: visible.width)
        .offset(x: visible.minX)
        .frame(maxWidth: .infinity, alignment: .leading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)  // quem fala do trecho é o bloco
        .task(id: waves.map(\.url)) { for wave in waves { await Waveforms.shared.load(wave.url, speech: true) } }
    }
}
