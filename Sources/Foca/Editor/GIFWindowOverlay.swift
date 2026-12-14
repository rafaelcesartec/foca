import SwiftUI

/// A janela da animação sobre as faixas: o que fica fora dela escurece; o meio move e as alças nas pontas esticam ou encolhem.
/// Lê `model.gifWindow` aqui dentro, para que mexer nela redesenhe só esta peça e não a linha do tempo inteira.
struct GIFWindowOverlay: View {
    let model: EditorModel
    let pps: Double
    @Environment(\.timelineEdgeDrag) private var edgeDrag
    @State private var origin: ClosedRange<Double>?  // a janela de quando o arrasto começou
    @State private var moving = false

    var body: some View {
        if let window = model.gifWindow {
            let x = window.lowerBound * pps, width = (window.upperBound - window.lowerBound) * pps
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.45).frame(width: x).allowsHitTesting(false)
                Color.black.opacity(0.45).padding(.leading, x + width).allowsHitTesting(false)
                Design.shape(Design.Radius.small)
                    .strokeBorder(Design.accent, lineWidth: 2)
                    .frame(width: width)
                    .offset(x: x)
                    .allowsHitTesting(false)
                middle(of: window, x: x, width: width)
                handle(start: true, window: window, x: x, width: width)
                handle(start: false, window: window, x: x, width: width)
            }
            .onDisappear { if origin != nil { finish() } }  // vista removida no meio do arrasto: sem onEnded
        }
    }

    /// O meio: arrastar anda a janela inteira; clicar leva a agulha ao ponto clicado, como nas faixas.
    private func middle(of window: ClosedRange<Double>, x: Double, width: Double) -> some View {
        Color.clear
            .frame(width: width)
            .contentShape(Rectangle())
            // Antes do `.offset`: depois dele a área de cursor do AppKit fica no começo da faixa e a mão pisca com a seta.
            .grabbable(dragging: moving)
            .offset(x: x)
            .onTapGesture(coordinateSpace: .named(timelineSpace)) { model.seek(to: $0.x / max(pps, 1e-6)) }
            .gesture(drag { start, dx in GIFWindow.moved(start, by: dx, duration: model.duration) })
            .accessibilityElement()
            .accessibilityLabel("Janela da animação")
            .accessibilityValue("\(Format.elapsed(window.lowerBound)) a \(Format.elapsed(window.upperBound))")
    }

    /// A alça de uma ponta, por dentro da janela: na ponta do vídeo, por fora dela a linha do tempo cortaria a alça.
    private func handle(start: Bool, window: ClosedRange<Double>, x: Double, width: Double) -> some View {
        let hit = min(12, width / 3)
        let edge = start ? window.lowerBound : window.upperBound
        return Color.clear
            .frame(width: hit)
            .overlay { Capsule().fill(Design.accent).frame(width: 6, height: 28).shadow(color: .black.opacity(0.35), radius: 1) }
            .contentShape(Rectangle())
            // Antes do `.offset`: depois dele a área de cursor do AppKit fica no começo da faixa e a mão pisca com a seta.
            .cursor(.resizeLeftRight)
            .offset(x: start ? x : x + width - hit)
            .gesture(drag { origin, dx in GIFWindow.resized(origin, start: start, to: (start ? origin.lowerBound : origin.upperBound) + dx,
                                                            duration: model.duration) })
            .accessibilityElement()
            .accessibilityLabel(start ? Text("Começo da janela da animação") : Text("Fim da janela da animação"))
            .accessibilityValue(Format.elapsed(edge))
            .accessibilityAdjustableAction {
                let step = $0 == .increment ? 0.5 : -0.5
                model.gifWindow = GIFWindow.resized(window, start: start, to: edge + step, duration: model.duration)
                model.endGIFDrag()
            }
    }

    /// O arrasto que troca a janela por `change(janela do começo, segundos andados)`, medido no espaço da linha do tempo:
    /// ele anda junto com a rolagem da borda.
    private func drag(_ change: @escaping (ClosedRange<Double>, Double) -> ClosedRange<Double>) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named(timelineSpace))
            .onChanged { value in
                guard let start = origin ?? model.gifWindow else { return }
                origin = start
                moving = true
                model.gifWindow = change(start, value.translation.width / max(pps, 1e-6))
                edgeDrag(value.location.x)
            }
            .onEnded { _ in finish() }
    }

    private func finish() {
        origin = nil
        moving = false
        edgeDrag(nil)
        model.endGIFDrag()
    }
}
