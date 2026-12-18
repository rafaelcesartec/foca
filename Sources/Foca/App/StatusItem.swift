import AppKit
import SwiftUI

/// A foca grava e para. O botão direito abre os controles sem interromper a gravação.
@MainActor
final class StatusItem: NSObject {
    private unowned let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var panel: MenuPanel?
    private var closedAt = Date.distantPast
    private var outsideClicks: Any?
    private var recording = false

    init(model: AppModel) {
        self.model = model
        super.init()
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.setAccessibilityCustomActions([NSAccessibilityCustomAction(name: String(localized: "Opções")) { [weak self] in
            self?.showPanel()
            return true
        }])
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        button.imagePosition = .imageLeading  // o tempo à direita da foca
        // A mesma vista que entrega openWindow recebe o hover, sem vigiar o mouse fora do ícone.
        let surface = NSHostingView(rootView: StatusSurface(model: model))
        surface.sizingOptions = []
        surface.frame = button.bounds
        surface.autoresizingMask = [.width, .height]
        button.addSubview(surface)
        show(state: .idle)
    }

    func show(state: RecordingSession.State, paused: Bool = false) {
        let wasRecording = recording
        recording = false
        item.button?.image = MenuBarIcon.image(lit: state != .idle && !paused)
        let label: String
        switch state {
        case .idle:
            label = String(localized: "Clique para gravar · botão direito para opções")
            show(elapsed: nil)
        case .recording:
            recording = true
            label = paused ? String(localized: "Pausado · \(HotKey.pause.label) continua") : String(localized: "Parar gravação")
        case .countingDown(let n):
            label = String(localized: "Cancelar gravação")
            show(elapsed: n > 0 ? String(n) : nil)
        case .warmingUp:
            label = String(localized: "Cancelar gravação")
            show(elapsed: nil)
        case .finishing:
            label = String(localized: "Salvando a gravação…")
            show(elapsed: "…")
        }
        item.button?.toolTip = label
        item.button?.setAccessibilityLabel(label)
        // Pausar ou continuar mantém o painel aberto e o relógio no mesmo lugar.
        if !(wasRecording && recording) { closePanel() }
    }

    func show(elapsed: String?) {
        let title = elapsed.map { (model.session.isPaused ? " Ⅱ " : " ") + $0 } ?? ""
        if item.button?.title != title { item.button?.title = title }
    }

    /// Abre o painel de opções, como na primeira vez que o app abre.
    func showPanel() {
        guard panel == nil, let button = item.button, let window = button.window else { return }
        model.highlight(nil)
        let panel = MenuPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        let background = NSVisualEffectView()
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = Design.Radius.panel
        background.layer?.cornerCurve = .continuous
        background.layer?.masksToBounds = true
        // Uma vista nova a cada abertura: o painel volta ao começo e recarrega telas e janelas.
        let content = NSHostingView(rootView: MenuContent(model: model) { [weak self] in self?.closePanel() })
        content.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            content.topAnchor.constraint(equalTo: background.topAnchor),
            content.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])
        panel.contentView = background
        panel.setContentSize(content.fittingSize)
        // Centralizado sob o ícone, sem passar da borda da tela. A altura muda com o conteúdo
        // (`FitPanelHeight`), com o topo fixo.
        let icon = window.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = window.screen?.visibleFrame ?? icon
        let x = min(max(icon.midX - panel.frame.width / 2, screen.minX + 8), screen.maxX - panel.frame.width - 8)
        panel.setFrameTopLeftPoint(NSPoint(x: x, y: icon.minY - 6))
        NotificationCenter.default.addObserver(self, selector: #selector(panelResigned), name: NSWindow.didResignKeyNotification,
                                               object: panel)
        // Mesa, barra de menus e Dock não tiram o teclado do painel: o clique em outro app fecha por aqui.
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePanel() }
        }
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
        button.highlight(true)
    }

    private func closePanel() {
        guard let panel else { return }
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: panel)
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        panel.orderOut(nil)
        self.panel = nil
        item.button?.highlight(false)
    }

    /// Clicar fora fecha, como um menu. Se o clique de fora foi no próprio ícone, ele não reabre (`closedAt`).
    @objc private func panelResigned() {
        closePanel()
        closedAt = .now
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        let options = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        if options {
            if panel != nil { closePanel() } else if Date.now.timeIntervalSince(closedAt) > 0.3 { showPanel() }
            return
        }
        model.toggle()
    }
}

/// Painel das opções, como o de um item da barra de menus: aceita teclado e some com Esc.
private final class MenuPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
}

private struct StatusSurface: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .onHover { model.highlightSavedTarget($0) }
            .task { model.openWindow = openWindow }
    }
}
