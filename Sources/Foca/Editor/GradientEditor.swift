import SwiftUI

/// O editor de degradê da pessoa: a prévia, de 2 a 5 cores (cada uma com o seletor de cor) igualmente espaçadas e o ângulo.
struct GradientEditor: View {
    let save: (BackgroundGallery.Gradient) -> Void
    let cancel: () -> Void
    @State private var colors = ["#4776E6", "#8E54E9"]
    @State private var angle = BackgroundGallery.Gradient.defaultAngle
    @State private var open: Int?  // a cor com o seletor aberto
    @State private var preview: CGImage?

    private var gradient: BackgroundGallery.Gradient { BackgroundGallery.Gradient(colors: colors, angle: angle) }

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Space.lg) {
            Text("Novo degradê").font(.headline)
            Design.Surface.well
                .overlay {
                    if let preview { Image(decorative: preview, scale: 1).resizable().scaledToFill() }
                }
                .frame(height: 128)
                .clipShape(Design.shape(Design.Radius.tile))
                .overlay(Design.shape(Design.Radius.tile).strokeBorder(Color.white.opacity(0.26), lineWidth: 1))
                .accessibilityLabel("Prévia do degradê")
            ScrollView {
                VStack(alignment: .leading, spacing: Design.Space.md) {
                    ForEach(colors.indices, id: \.self) { index in row(index) }
                    Button("Adicionar cor", systemImage: "plus") {
                        colors.append(colors.last ?? "#FFFFFF")
                        open = colors.count - 1
                    }
                    .clickable()
                    .disabled(colors.count >= BackgroundGallery.Gradient.colorCounts.upperBound)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .softScrollEdge()
            .frame(height: open == nil ? CGFloat(colors.count) * 30 + 34 : 280)  // o que as cores ocupam; com um seletor aberto, rola
            ValueSlider(title: "Ângulo", value: $angle, range: 0...360, format: .degrees, step: 1, editing: { _ in })
            HStack {
                Spacer()
                Button("Cancelar", action: cancel).keyboardShortcut(.cancelAction).clickable()
                Button("Salvar degradê") { save(gradient) }
                    .keyboardShortcut(.defaultAction)
                    .prominentButtonStyle()
                    .clickable()
            }
        }
        .padding(Design.Space.xl)
        .frame(width: 300)
        .task(id: gradient) { preview = await Self.render(gradient) }
    }

    private func row(_ index: Int) -> some View {
        VStack(alignment: .leading, spacing: Design.Space.sm) {
            HStack(spacing: Design.Space.md) {
                Text("Cor \(index + 1)").font(.callout)
                Spacer(minLength: Design.Space.sm)
                Button { open = open == index ? nil : index } label: {
                    Circle()
                        .fill(Color(hex: colors[index]) ?? .gray)
                        .frame(width: 20, height: 20)
                        .overlay(Circle().strokeBorder(Design.Surface.rim, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .clickable()
                .accessibilityLabel("Escolher a cor \(index + 1)")
                if colors.count > BackgroundGallery.Gradient.colorCounts.lowerBound {
                    Button {
                        colors.remove(at: index)
                        open = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .clickable()
                    .accessibilityLabel("Remover a cor \(index + 1)")
                }
            }
            if open == index {
                CustomColorPicker(hex: Binding(get: { colors.indices.contains(index) ? colors[index] : "#FFFFFF" },
                                               set: { if colors.indices.contains(index) { colors[index] = $0 } }),
                                  editing: { _ in })
            }
        }
    }

    /// A prévia desenhada como o vídeo a desenha, nas proporções do quadro.
    @concurrent
    private static func render(_ gradient: BackgroundGallery.Gradient) async -> CGImage? {
        let image = BackgroundPresets.image(gradient.background, size: CGSize(width: 520, height: 256))
        return RenderContext.shared.createCGImage(image, from: image.extent)
    }
}
