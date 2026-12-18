import AppKit
import SwiftUI

/// Borda de luz em volta da tela, janela ou área escolhida, para a pessoa ver o que vai ser gravado.
/// Não captura cliques; na contagem dá a volta no alvo e some antes de a gravação começar.
@MainActor
final class TargetHighlight {
    private var window: NSWindow?
    private var hideTask: Task<Void, Never>?

    /// `rect` em coordenadas do AppKit. Com `seconds`, apaga sozinha depois desse tempo.
    func show(_ rect: CGRect, cornerRadius: CGFloat, for seconds: Double? = nil) {
        hideTask?.cancel()
        // A linha fica sobre a borda do alvo: a janela sobra um pouco para fora, para o brilho caber.
        let frame = rect.insetBy(dx: -GlowBorder.outset, dy: -GlowBorder.outset)
        // Na contagem, só refaz a borda se o alvo mudou de lugar ou saiu da faixa do Organizador Visual.
        if seconds == nil, window?.isVisible == true, window?.frame == frame { return }
        // Janela nova a cada vez: mover a antiga para uma tela de outra escala (1x → 2x) faz o AppKit
        // encaixá-la de volta na tela anterior, e a borda aparece no lugar errado.
        self.window?.orderOut(nil)
        let window = makeWindow(frame)
        window.contentView = NSHostingView(rootView: GlowBorder(cornerRadius: cornerRadius))
        window.orderFrontRegardless()
        self.window = window
        if let seconds {
            hideTask = Task {
                try? await Task.sleep(for: .seconds(seconds))
                if !Task.isCancelled { hide() }
            }
        }
    }

    func hide() {
        hideTask?.cancel()
        window?.orderOut(nil)
        window?.contentView = nil  // a borda anima sem parar: escondida, sem vista para desenhar (`show` cria outra)
    }

    private func makeWindow(_ frame: CGRect) -> NSWindow {
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .statusBar  // sobre as janelas, abaixo do painel da barra de menus
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return window
    }
}

/// A linha de luz: um brilho que corre em volta da borda; parado com Reduzir Movimento.
private struct GlowBorder: View {
    static let outset: CGFloat = 8
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let turn = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) / 2
            let shape = RoundedRectangle(cornerRadius: cornerRadius + 2)
            let light = AngularGradient(colors: [.accentColor, .white, .accentColor, .accentColor.opacity(0.35), .accentColor],
                                        center: .center, angle: .degrees(turn * 360))
            shape
                .strokeBorder(light, lineWidth: 4)
                .shadow(color: .accentColor.opacity(0.8), radius: 6)
                .padding(Self.outset - 2)
        }
        .allowsHitTesting(false)
    }
}
