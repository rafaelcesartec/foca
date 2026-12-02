import AppKit
import SwiftUI

/// A foca na barra de menus. Clique: grava e para, como o atalho. Botão direito (ou Control-clique): opções, o
/// painel parado ou um menu curto gravando. Em AppKit porque o `MenuBarExtra` abre o painel em qualquer clique e o
/// fecha a cada mudança na barra, e o tempo da gravação muda o ícone a cada segundo.
@MainActor
final class StatusItem: NSObject {
    private unowned let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var panel: MenuPanel?
    private var closedAt = Date.distantPast
    private var outsideClicks: Any?

    init(model: AppModel) {
        self.model = model
        super.init()
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.toolTip = String(localized: "Clique para gravar · botão direito para opções")
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        button.imagePosition = .imageLeading  // o tempo à direita da foca
        // O `openWindow` só existe dentro de views SwiftUI: uma vazia no ícone o entrega já ao abrir o app, para o
        // editor abrir no fim de uma gravação começada pelo clique, sem o painel ter aparecido.
        button.addSubview(NSHostingView(rootView: OpenWindowSource(model: model)))
        show(state: .idle)
    }

    /// Foca acesa fora do repouso, e apagada com a gravação pausada. Fora do repouso o painel fecha: gravando, as
    /// opções são o menu curto.
    func show(state: RecordingSession.State, paused: Bool = false) {
        item.button?.image = MenuBarIcon.image(lit: state != .idle && !paused)
        item.button?.toolTip = paused ? String(localized: "Pausado · \(HotKey.pause.label) continua")
            : String(localized: "Clique para gravar · botão direito para opções")
        if state != .idle { closePanel() }
        if case .recording = state {} else { show(elapsed: nil) }  // o tempo só aparece gravando
    }

    /// O tempo da gravação ao lado da foca; `nil` deixa só a foca.
    func show(elapsed: String?) {
        let title = elapsed.map { " " + $0 } ?? ""  // o espaço separa o tempo da foca
        if item.button?.title != title { item.button?.title = title }
    }

    /// Abre o painel de opções, como na primeira vez que o app abre.
    func showPanel() {
        guard panel == nil, let button = item.button, let window = button.window else { return }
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
        let content = NSHostingView(rootView: MenuContent(model: model))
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
        // Embaixo do ícone, alinhado à esquerda dele e sem passar da borda da tela. A altura muda com o conteúdo
        // (`FitPanelHeight`), com o topo fixo.
        let icon = window.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = window.screen?.visibleFrame ?? icon
        let x = min(max(icon.minX, screen.minX + 8), screen.maxX - panel.frame.width - 8)
        panel.setFrameTopLeftPoint(NSPoint(x: x, y: icon.minY - 6))
        NotificationCenter.default.addObserver(self, selector: #selector(panelResigned), name: NSWindow.didResignKeyNotification,
                                               object: panel)
        // Mesa, barra de menus e Dock não tiram o teclado do painel: o clique em outro app fecha por aqui.
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePanel() }
        }
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
    }

    private func closePanel() {
        guard let panel else { return }
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: panel)
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        panel.orderOut(nil)
        self.panel = nil
    }

    /// Clicar fora fecha, como um menu. Se o clique de fora foi no próprio ícone, ele não reabre (`closedAt`).
    @objc private func panelResigned() {
        closePanel()
        closedAt = .now
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        let options = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        switch model.session.state {
        case .idle where options:
            if panel != nil { closePanel() } else if Date.now.timeIntervalSince(closedAt) > 0.3 { showPanel() }
        case .idle:
            // Sem permissão ou sem uma escolha que ainda exista, gravar seria um susto: abre as opções.
            if CGPreflightScreenCaptureAccess(), model.savedTarget != nil { model.toggle() } else { showPanel() }
        case .countingDown, .warmingUp, .recording:
            if options { showRecordingMenu() } else { model.toggle() }
        case .finishing:
            break
        }
    }

    // Um menu nativo: não fecha quando o tempo ao lado da foca muda.
    private func showRecordingMenu() {
        guard let button = item.button else { return }
        let menu = NSMenu()
        if case .recording = model.session.state {
            let paused = model.session.isPaused
            let pause = menu.addItem(withTitle: paused ? String(localized: "Continuar") : String(localized: "Pausar"), action: #selector(togglePause), keyEquivalent: "p")
            pause.keyEquivalentModifierMask = [.command, .option, .shift]
            pause.target = self
            pause.image = NSImage(systemSymbolName: paused ? "play.fill" : "pause.fill", accessibilityDescription: nil)
            let stop = menu.addItem(withTitle: String(localized: "Parar"), action: #selector(stopRecording), keyEquivalent: "")
            stop.target = self
            stop.image = NSImage(systemSymbolName: "stop.fill", accessibilityDescription: nil)
        }
        if case .recording = model.session.state, model.session.cameraSession != nil {
            // O título e o ícone dizem o que o clique faz, como em Pausar e Continuar: o visto abria uma coluna vazia no menu todo.
            let shown = model.showsMirror
            let mirror = menu.addItem(withTitle: shown ? String(localized: "Ocultar prévia da câmera") : String(localized: "Mostrar prévia da câmera"),
                                      action: #selector(toggleMirror), keyEquivalent: "")
            mirror.target = self
            mirror.image = NSImage(systemSymbolName: shown ? "eye.slash" : "eye", accessibilityDescription: nil)
            mirror.toolTip = String(localized: "Mostra ou esconde o círculo com a câmera; ele nunca entra no vídeo")
        }
        let cancel = menu.addItem(withTitle: String(localized: "Cancelar gravação"), action: #selector(cancelRecording), keyEquivalent: "")
        cancel.target = self
        cancel.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)
        cancel.toolTip = String(localized: "Para e apaga o que foi gravado")
        menu.addItem(.separator())
        for (title, symbol, key, action) in [(String(localized: "Início"), "house", "", #selector(openHome)),
                                             (String(localized: "Ajustes…"), "gearshape", ",", #selector(openSettings)),
                                             (String(localized: "Sair do Foca"), "power", "q", #selector(quit))] {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            entry.target = self
            entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        // Ligado ao item só enquanto abre: o sistema o põe colado na barra, como os menus dos outros ícones.
        item.menu = menu
        button.performClick(nil)
        item.menu = nil
    }

    @objc private func togglePause() { model.togglePause(viaMouse: true) }
    @objc private func stopRecording() { model.stop() }
    @objc private func cancelRecording() { model.cancel() }
    @objc private func toggleMirror() { model.setShowsMirror(!model.showsMirror) }
    @objc private func openHome() { model.show(.home) }
    @objc private func openSettings() { model.show(.settings) }
    @objc private func quit() { NSApp.terminate(nil) }  // salva a gravação antes (AppDelegate)
}

/// Painel das opções, como o de um item da barra de menus: aceita teclado e some com Esc.
private final class MenuPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
}

/// Vista vazia que entrega ao modelo, assim que o app abre, as ações de abrir janelas que só existem em views.
private struct OpenWindowSource: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear.frame(width: 0, height: 0).task {
            model.openWindow = openWindow
        }
    }
}
