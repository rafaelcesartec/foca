import AppKit

/// Borda de luz em volta da tela, janela ou área escolhida, para a pessoa ver o que vai ser gravado.
/// Não captura cliques; na contagem dá a volta no alvo e some antes de a gravação começar.
@MainActor
final class TargetHighlight {
    private static let outset: CGFloat = 8
    private var window: NSWindow?
    private var hideTask: Task<Void, Never>?

    /// `rect` em coordenadas do AppKit. Com `seconds`, apaga sozinha depois desse tempo.
    func show(_ rect: CGRect, cornerRadius: CGFloat, for seconds: Double? = nil) {
        hideTask?.cancel()
        // A linha fica sobre a borda do alvo: a janela sobra um pouco para fora, para o brilho caber.
        let frame = rect.insetBy(dx: -Self.outset, dy: -Self.outset)
        // Na contagem, só refaz a borda se o alvo mudou de lugar ou saiu da faixa do Organizador Visual.
        if seconds == nil, window?.isVisible == true, window?.frame == frame { return }
        // Janela nova a cada vez: mover a antiga para uma tela de outra escala (1x → 2x) faz o AppKit
        // encaixá-la de volta na tela anterior, e a borda aparece no lugar errado.
        self.window?.orderOut(nil)
        let window = makeWindow(frame)
        window.contentView = border(size: frame.size, cornerRadius: cornerRadius)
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
        window?.contentView = nil
        window = nil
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

    // O compositor anima só a luz, sem redesenhar uma janela do tamanho da tela a cada quadro.
    private func border(size: CGSize, cornerRadius: CGFloat) -> NSView {
        let view = NSView(frame: CGRect(origin: .zero, size: size))
        let light = CAGradientLayer()
        light.type = .conic
        light.startPoint = CGPoint(x: 0.5, y: 0.5)
        light.endPoint = CGPoint(x: 1, y: 0.5)
        let color = NSColor.controlAccentColor
        light.colors = [color.cgColor, NSColor.white.cgColor, color.cgColor,
                        color.withAlphaComponent(0.35).cgColor, color.cgColor]
        let line = CAShapeLayer()
        let rect = view.bounds.insetBy(dx: Self.outset, dy: Self.outset)
        line.path = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        line.fillColor = nil
        line.strokeColor = NSColor.white.cgColor
        line.lineWidth = 4
        line.shadowColor = NSColor.white.cgColor
        line.shadowOpacity = 0.8
        line.shadowOffset = .zero
        line.shadowRadius = 6
        light.mask = line
        view.layer = light
        view.wantsLayer = true
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let turn = CAKeyframeAnimation(keyPath: "endPoint")
            turn.path = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: 1, height: 1), transform: nil)
            turn.calculationMode = .paced
            turn.duration = 2
            turn.repeatCount = .infinity
            light.add(turn, forKey: "turn")
        }
        return view
    }
}
