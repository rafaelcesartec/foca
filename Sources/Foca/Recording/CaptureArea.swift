import CoreGraphics
import Synchronization

/// Retângulo capturado, em pontos globais com origem no canto superior esquerdo da tela principal (CoreGraphics).
/// Muda durante a gravação quando a janela gravada se move; lido pelo mouse, pelo caret e pelos frames.
final class CaptureArea: Sendable {
    private let rect: Mutex<CGRect>

    let window: (id: CGWindowID, pid: pid_t)?

    init(_ rect: CGRect, window: (id: CGWindowID, pid: pid_t)? = nil) {
        self.rect = Mutex(rect)
        self.window = window
    }

    // shortcut: teclas sem janela valem para o processo. Rever quando o macOS identificar a janela nesses eventos.
    func accepts(pid: pid_t, windowID: Int) -> Bool {
        guard let window else { return true }
        if pid == 0 || window.pid == 0 { return windowID == Int(window.id) }
        return pid == window.pid && (windowID <= 0 || windowID == Int(window.id))
    }

    var current: CGRect {
        get { rect.withLock { $0 } }
        set { rect.withLock { $0 = newValue } }
    }

    /// Ponto global → 0...1 dentro da área, origem em cima. Fora da área dá valores fora de 0...1.
    func normalize(_ point: CGPoint) -> CGPoint { Self.normalize(point, in: current) }

    static func normalize(_ point: CGPoint, in rect: CGRect) -> CGPoint {
        CGPoint(x: (point.x - rect.minX) / rect.width, y: (point.y - rect.minY) / rect.height)
    }

    /// Posição do AppKit (origem embaixo, na tela principal) → global com origem em cima.
    static func global(appKit point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }
}
