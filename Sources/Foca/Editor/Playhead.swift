import SwiftUI

/// A linha do cursor, sobre as faixas. Lê o relógio a 30 Hz; separado para que só ele redesenhe durante a reprodução.
/// Sem TimelineView: a 60-120 Hz ele refazia o layout da janela inteira a cada quadro.
struct Playhead: View {
    let model: EditorModel
    let pps: Double

    var body: some View {
        Rectangle()
            .fill(Design.TrackColor.playhead)
            .frame(width: 1.5)
            .shadow(color: .black.opacity(0.28), radius: 1, y: 0)
            .allowsHitTesting(false)
            .frame(maxHeight: .infinity)
            .offset(x: model.clock.time * pps - 0.75)
    }
}

/// A cabeça do cursor, fixa na régua: arrastar leva o cursor junto. Lê o relógio (30 Hz).
struct PlayheadHead: View {
    let model: EditorModel
    let pps: Double
    let viewport: TimelineViewport
    @Environment(\.timelineEdgeDrag) private var edgeDrag
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var dragStart: (time: Double, scroll: Double)?  // instante e rolagem em que o arrasto começou

    var body: some View {
        let x = model.clock.time * pps - viewport.rect.minX
        head
            // Arrastando, o tempo vai ao lado da cabeça; perto da borda direita, do outro lado.
            .overlay(alignment: x + 72 > viewport.rect.width ? .trailing : .leading) {
                if model.draggingPlayhead {
                    TimeBadge(time: model.clock.time).offset(x: x + 72 > viewport.rect.width ? -18 : 18)
                }
            }
            .offset(x: x - 8)
    }

    private var head: some View {
        let color = Design.TrackColor.playhead
        return ZStack(alignment: .top) {
            // A linha atravessa a régua até as faixas; só a cabeça pega o mouse.
            Rectangle().fill(color).frame(width: 1.5).padding(.top, 9).allowsHitTesting(false)
            PlayheadCap()
                .fill(color)
                .overlay(PlayheadCap().stroke(.white.opacity(0.35), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
                .frame(width: 9, height: 11)
                .frame(width: 16, height: 15)
                .contentShape(Rectangle())
                // Pelo deslocamento na janela desde o começo do arrasto. Medido na própria linha, que anda junto
                // com o mouse, cada passo mudava a referência do seguinte: a linha atrasava e ia e voltava.
                // Soma o quanto a vista rolou (rolagem da borda) para a agulha seguir o mouse.
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { value in
                        let start = dragStart ?? (model.clock.time, viewport.rect.minX)
                        dragStart = start
                        let t = start.time + (value.translation.width + viewport.rect.minX - start.scroll) / max(pps, 1e-6)
                        model.scrubSnapped(t, pps: pps)
                        edgeDrag(abs(value.translation.width) > 2 ? t * pps : nil)
                    }
                    .onEnded { _ in dragStart = nil; model.endScrub(); edgeDrag(nil) })
                .cursor(.resizeLeftRight)
        }
        .frame(width: 16, height: 20)
        .accessibilityElement()
        .accessibilityLabel("Agulha")
        .accessibilityValue(voiceOver ? formatTime(model.clock.time) : "")  // formatar a cada quadro só para quem escuta
        .accessibilityAdjustableAction { model.step(by: $0 == .increment ? model.frameDuration : -model.frameDuration) }
    }
}

/// O tempo num selo escuro, como a duração que os blocos mostram ao serem arrastados.
struct TimeBadge: View {
    let text: String

    init(time: Double) { text = formatTime(time) }
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.black.opacity(0.72), in: Capsule())
            .fixedSize()
            .allowsHitTesting(false)
    }
}

/// Cabeça esculpida da agulha: topo arredondado e ponta suave voltada para a régua.
private struct PlayheadCap: Shape {
    func path(in rect: CGRect) -> Path {
        let r: CGFloat = 2.5
        let shoulder = rect.minY + rect.height * 0.56
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: shoulder))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: shoulder))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
