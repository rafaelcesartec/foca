import SwiftUI

/// Três cartões com a janela em miniatura (clara, escura e metade de cada) para escolher a aparência do app.
struct AppearancePicker: View {
    @Binding var selection: AppAppearance

    var body: some View {
        HStack(spacing: Design.Space.md) {
            ForEach(AppAppearance.allCases, id: \.self) { option in
                let selected = option == selection
                Button { selection = option } label: {
                    VStack(spacing: Design.Space.xs) {
                        thumbnail(option)
                            .overlay(alignment: .bottomTrailing) {
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(AnyShapeStyle(.white), Design.accentFill)  // o círculo vazio só usa o branco
                                        .padding(3)
                                }
                            }
                            .padding(2.5)
                            .overlay(Design.shape(Design.Radius.tile).strokeBorder(selected ? Design.accent : AnyShapeStyle(.clear), lineWidth: 2))
                        Text(option.title)
                            .font(.caption)
                            .foregroundStyle(selected ? .primary : .secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .clickable()
                .accessibilityLabel(Text(option.title))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    /// Sistema: a janela escura cortada ao meio sobre a clara.
    @ViewBuilder private func thumbnail(_ option: AppAppearance) -> some View {
        let shape = Design.shape(Design.Radius.clip)
        Group {
            switch option {
            case .light: WindowThumbnail(dark: false)
            case .dark: WindowThumbnail(dark: true)
            case .system:
                WindowThumbnail(dark: false)
                    .overlay { WindowThumbnail(dark: true).mask(alignment: .leading) { Rectangle().frame(width: 32) } }
            }
        }
        .frame(width: 64, height: 44)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Design.Surface.rim, lineWidth: 0.5))
    }
}

/// Barra de título com os três pontos, barra lateral e painel. As cores são fixas de propósito: a miniatura
/// mostra um tema, não o tema atual.
private struct WindowThumbnail: View {
    let dark: Bool

    var body: some View {
        let ink: (bar: Double, side: Double, panel: Double) = dark ? (0.24, 0.18, 0.12) : (0.92, 0.88, 1.0)
        VStack(spacing: 0) {
            HStack(spacing: 2.5) {
                ForEach(0..<3, id: \.self) { _ in Circle().fill(Color(white: dark ? 0.5 : 0.7)).frame(width: 4, height: 4) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5)
            .frame(height: 11)
            .background(Color(white: ink.bar))
            HStack(spacing: 0) {
                Color(white: ink.side).frame(width: 16)
                Color(white: ink.panel)
            }
        }
    }
}
