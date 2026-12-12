import AppKit
import SwiftUI

extension View {
    /// Nome (e atalho) de um botão só com ícone, num balão acima dele ao passar o mouse, como nos apps do sistema.
    /// A dica do sistema (`help`) demora quase dois segundos; esta aparece em meio segundo.
    /// `when` falso: sem balão nem a vista de AppKit dele, sem mudar a vista (um gesto no meio não se perde).
    func tooltip(_ text: LocalizedStringResource, shortcut: String? = nil, when shown: Bool = true) -> some View {
        modifier(Tooltip(text: text, shortcut: shortcut, shown: shown))
    }
}

private struct Tooltip: ViewModifier {
    let text: LocalizedStringResource
    let shortcut: String?
    let shown: Bool
    @State private var anchor = AnchorBox()
    @State private var waiting: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .background { if shown { TooltipAnchor(box: anchor) } }
            .onHover { inside in
                waiting?.cancel()
                guard inside, shown else { return TooltipWindow.shared.hide() }
                // Vindo de outro balão, aparece na hora, como as dicas do macOS.
                let delay = TooltipWindow.shared.recentlyShown ? 0 : 450
                waiting = Task {
                    try? await Task.sleep(for: .milliseconds(delay))
                    guard !Task.isCancelled, let view = anchor.view else { return }
                    TooltipWindow.shared.show(text, shortcut: shortcut, above: view)
                }
            }
            .onDisappear {
                waiting?.cancel()
                TooltipWindow.shared.hide()
            }
    }
}

/// Uma janelinha só para os balões, por cima de tudo: nada a corta (cartão, borda da janela) nem fica por cima dela.
@MainActor
private final class TooltipWindow {
    static let shared = TooltipWindow()
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private let host = NSHostingView(rootView: TooltipBubble(text: "", shortcut: nil))
    private var closedAt = Date.distantPast
    private var clicks: Any?

    private init() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentView = host
    }

    var recentlyShown: Bool { panel.isVisible || Date.now.timeIntervalSince(closedAt) < 0.3 }

    /// Centrado acima de `view`; sem espaço em cima, embaixo; sempre dentro da tela.
    func show(_ text: LocalizedStringResource, shortcut: String?, above view: NSView) {
        guard let window = view.window else { return }
        host.rootView = TooltipBubble(text: String(localized: text), shortcut: shortcut)
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        let anchor = window.convertToScreen(view.convert(view.bounds, to: nil))
        let screen = window.screen?.visibleFrame ?? anchor
        var origin = NSPoint(x: anchor.midX - size.width / 2, y: anchor.maxY + 6)
        if origin.y + size.height > screen.maxY { origin.y = anchor.minY - 6 - size.height }
        origin.x = min(max(origin.x, screen.minX + 4), screen.maxX - size.width - 4)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFront(nil)
        panel.invalidateShadow()
        // Um clique muda o botão (Reproduzir vira Pausar): o balão sai, como as dicas do sistema.
        if clicks == nil {
            clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { event in
                MainActor.assumeIsolated { TooltipWindow.shared.hide() }
                return event
            }
        }
    }

    func hide() {
        if let clicks { NSEvent.removeMonitor(clicks) }
        clicks = nil
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        closedAt = .now
    }
}

/// Escuro em qualquer modo, como os balões do sistema e do app do Claude.
private struct TooltipBubble: View {
    let text: String
    let shortcut: String?

    var body: some View {
        let shape = Design.shape(Design.Radius.clip)
        HStack(spacing: 6) {
            Text(verbatim: text).foregroundStyle(.white)
            if let shortcut {
                Text(shortcut)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(.white.opacity(0.12), in: Design.shape(4))
            }
        }
        .font(.system(size: 12, weight: .medium))
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(white: 0.12).opacity(0.96), in: shape)
        .overlay(shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
    }
}

/// A vista AppKit atrás do botão, para saber onde ele está na tela. Não pega cliques.
private final class AnchorBox {
    weak var view: NSView?
}

private struct TooltipAnchor: NSViewRepresentable {
    let box: AnchorBox

    func makeNSView(context: Context) -> NSView {
        let view = PassthroughView()
        box.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { box.view = view }

    private final class PassthroughView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
