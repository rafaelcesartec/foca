import SwiftUI

/// O retângulo acompanha o quadro de saída, inclusive em vídeos verticais.
struct BlurPicker: View {
    let model: EditorModel
    @State private var rect = CGRect(x: 0.3, y: 0.35, width: 0.4, height: 0.3)

    nonisolated static func rectangle(from a: CGPoint, to b: CGPoint, size: CGSize) -> CGRect? {
        guard size.width > 0, size.height > 0 else { return nil }
        let rect = CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y).standardized
            .intersection(CGRect(origin: .zero, size: size))
        guard rect.width >= 3, rect.height >= 3 else { return nil }
        return rect.applying(CGAffineTransform(scaleX: 1 / size.width, y: 1 / size.height))
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let box = rect.applying(CGAffineTransform(scaleX: size.width, y: size.height))
            Color.black.opacity(0.12)
                .overlay(alignment: .topLeading) {
                    Rectangle().fill(Color.accentColor.opacity(0.18))
                        .overlay(Rectangle().strokeBorder(.white, lineWidth: 2))
                        .frame(width: box.width, height: box.height)
                        .offset(x: box.minX, y: box.minY)
                }
                .contentShape(Rectangle())
                .cursor(.crosshair)
                .gesture(DragGesture(minimumDistance: 1).onChanged { value in
                    if let area = Self.rectangle(from: value.startLocation, to: value.location, size: size) { rect = area }
                })
                .accessibilityElement()
                .accessibilityLabel("Área de desfoque")
                .accessibilityValue("\(Int(rect.minX * 100))% da esquerda, \(Int(rect.minY * 100))% do topo")
                .accessibilityAction(named: "Mover para a esquerda") { rect.origin.x = max(0, rect.minX - 0.05) }
                .accessibilityAction(named: "Mover para a direita") { rect.origin.x = min(1 - rect.width, rect.minX + 0.05) }
                .accessibilityAction(named: "Mover para cima") { rect.origin.y = max(0, rect.minY - 0.05) }
                .accessibilityAction(named: "Mover para baixo") { rect.origin.y = min(1 - rect.height, rect.minY + 0.05) }
                .accessibilityAdjustableAction { direction in
                    let step = direction == .increment ? 0.05 : -0.05
                    rect.size.width = min(1 - rect.minX, max(0.05, rect.width + step))
                    rect.size.height = min(1 - rect.minY, max(0.05, rect.height + step))
                }
                .overlay(alignment: .bottom) {
                    HStack {
                        Button("Cancelar") { model.pickingBlur = false }.keyboardShortcut(.cancelAction).clickable()
                        Button("Desfocar") {
                            model.applyBlur(Sides(top: rect.minY, bottom: 1 - rect.maxY, left: rect.minX, right: 1 - rect.maxX))
                        }
                        .prominentButtonStyle(glass: false).clickable()
                    }
                    .padding(6).glassBackground(in: Capsule()).padding(.bottom, 6)
                }
        }
    }
}
