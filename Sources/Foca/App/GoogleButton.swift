import AppKit
import SwiftUI

/// "Continuar com o Google" no padrão das diretrizes do Google Sign-In: fundo e borda próprios de cada tema, texto de 14 pt
/// medium e o G oficial colorido, que não se redesenha nem se recolore.
struct GoogleButton: View {
    let action: () -> Void

    // O SVG oficial do G; o macOS 15 lê SVG pelo NSImage.
    private static let logo = NSImage(data: Data("""
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/><path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/><path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/><path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/></svg>
    """.utf8)) ?? NSImage()

    var body: some View {
        Button(action: action) {
            HStack(spacing: Design.Space.md) {
                Image(nsImage: Self.logo)
                    .resizable()
                    .frame(width: 18, height: 18)
                    .accessibilityHidden(true)
                Text("Continuar com o Google")
                    .font(.system(size: 14, weight: .medium))
            }
        }
        .buttonStyle(GoogleButtonStyle())
        .clickable()
    }
}

private struct GoogleButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = Design.shape(Design.Radius.card)
        configuration.label
            .foregroundStyle(Design.adaptive((0.122, 0.122, 0.122, 1), (0.89, 0.89, 0.89, 1)))  // #1F1F1F e #E3E3E3
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Design.adaptive((1, 1, 1, 1), (0.075, 0.075, 0.078, 1)), in: shape)  // #FFFFFF e #131314
            .overlay {
                shape.strokeBorder(Design.adaptive((0.455, 0.467, 0.459, 1), (0.557, 0.569, 0.561, 1)), lineWidth: 1)  // #747775 e #8E918F
            }
            .overlay { if configuration.isPressed { shape.fill(.gray.opacity(0.16)) } }
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(shape)
    }
}
