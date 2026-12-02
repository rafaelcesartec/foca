import AppKit
import AVFoundation

/// Retângulo flutuante com a câmera espelhada ao vivo enquanto grava, na proporção da câmera e sem cortar a imagem,
/// só para a pessoa ver se está centralizada.
/// Nunca entra na gravação: é excluído pelo `SCContentFilter` e também marca `sharingType = .none`.
@MainActor
final class CameraMirror {
    nonisolated static let width: CGFloat = 208
    nonisolated static let margin: CGFloat = 24

    private(set) var panel: NSPanel?
    // Só na primeira gravação com câmera: o app aberto na barra de menus não carrega a captura da câmera à toa.
    private lazy var mirrorView = MirrorView(frame: CGRect(origin: .zero, size: Self.size(nil)))
    private var placedDisplay: CGDirectDisplayID?

    /// Cria o painel já antes da contagem para o ID existir quando o `SCContentFilter` for montado.
    var windowID: CGWindowID { CGWindowID(ensurePanel().windowNumber) }

    func show(_ session: AVCaptureSession, on display: CGDirectDisplayID) {
        guard let screen = NSScreen.screen(for: display) ?? NSScreen.main else { return hide() }
        let panel = ensurePanel()
        let targetID = screen.displayID ?? display
        let nextFrame = Self.frame(
            target: screen.visibleFrame,
            size: Self.size(Self.dimensions(of: session)),
            current: placedDisplay != nil ? panel.frame : nil,
            sameDisplay: placedDisplay == targetID,
            screens: NSScreen.screens.map(\.visibleFrame)
        )
        if panel.frame != nextFrame { panel.setFrame(nextFrame, display: true) }
        placedDisplay = targetID
        mirrorView.attach(session)
        panel.orderFrontRegardless()
    }

    /// Liga a imagem na câmera antes de ela começar, ainda escondida: ligar ou desligar com a câmera gravando a
    /// reconfigura e dá um pisque no vídeo. Por isso esconder não solta a câmera; só `release`, com ela parada.
    func prepare(_ session: AVCaptureSession) {
        _ = ensurePanel()
        mirrorView.attach(session)
    }

    func hide() {
        panel?.orderOut(nil)
    }

    func release() {
        hide()
        mirrorView.attach(nil)
    }

    /// Largura fixa; a altura segue a proporção da câmera (16:9 se a dimensão não vier ou for inválida).
    nonisolated static func size(_ dimensions: CMVideoDimensions?) -> CGSize {
        guard let dimensions, dimensions.width > 0, dimensions.height > 0 else { return CGSize(width: width, height: (width * 9 / 16).rounded()) }
        return CGSize(width: width, height: (width * CGFloat(dimensions.height) / CGFloat(dimensions.width)).rounded())
    }

    private static func dimensions(of session: AVCaptureSession) -> CMVideoDimensions? {
        session.inputs.compactMap { $0 as? AVCaptureDeviceInput }.first
            .map { CMVideoFormatDescriptionGetDimensions($0.device.activeFormat.formatDescription) }
    }

    nonisolated static func frame(target visibleFrame: CGRect, size: CGSize, current: CGRect?, sameDisplay: Bool, screens: [CGRect]) -> CGRect {
        // Mantém onde a pessoa arrastou enquanto gravar a mesma tela e o espelho ainda estiver em algum monitor.
        // A origem fica e o tamanho acompanha a câmera da vez, que pode ter outra proporção.
        if sameDisplay, let current, screens.contains(where: { $0.intersects(current.insetBy(dx: 32, dy: 32)) }) {
            return kept(CGRect(origin: current.origin, size: size), inside: screens)
        }
        return CGRect(x: visibleFrame.maxX - size.width - margin, y: visibleFrame.minY + margin, width: size.width, height: size.height)
    }

    /// `frame` inteiro dentro da tela onde está o centro dele (ou da que ele mais cobre): o espelho nunca sai da tela,
    /// nem pela metade. Para tirá-lo da frente, desliga-se no menu da foca ou nos Ajustes.
    nonisolated static func kept(_ frame: CGRect, inside screens: [CGRect]) -> CGRect {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        guard let screen = screens.first(where: { $0.contains(center) })
            ?? screens.max(by: { area($0.intersection(frame)) < area($1.intersection(frame)) }) else { return frame }
        var kept = frame
        kept.origin.x = min(max(frame.minX, screen.minX), screen.maxX - frame.width)
        kept.origin.y = min(max(frame.minY, screen.minY), screen.maxY - frame.height)
        return kept
    }

    private nonisolated static func area(_ rect: CGRect) -> CGFloat { rect.isNull ? 0 : rect.width * rect.height }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        // `.nonactivatingPanel` e `hidesOnDeactivate = false`: arrastar não tira o foco do app gravado nem esconde o espelho.
        let panel = NSPanel(
            contentRect: CGRect(origin: .zero, size: Self.size(nil)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.sharingType = .none  // segunda garantia além do SCContentFilter
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.setAccessibilityLabel(String(localized: "Prévia da câmera"))
        panel.contentView = mirrorView
        self.panel = panel
        return panel
    }
}

private final class MirrorView: NSView {
    private let previewLayer = AVCaptureVideoPreviewLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        guard let layer else { return }
        layer.masksToBounds = true
        layer.cornerCurve = .continuous
        layer.cornerRadius = Design.Radius.card
        layer.backgroundColor = NSColor.black.cgColor
        layer.borderWidth = 1.5
        layer.borderColor = NSColor.white.withAlphaComponent(0.25).cgColor
        previewLayer.videoGravity = .resizeAspect  // mostra a câmera inteira, sem cortar
        layer.addSublayer(previewLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private var grab: CGPoint?  // onde o mouse pegou o espelho, relativo ao canto dele

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // Arrasto feito aqui, e não pelo sistema, para prender o espelho dentro da tela enquanto ele anda.
    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let mouse = NSEvent.mouseLocation
        grab = CGPoint(x: mouse.x - window.frame.minX, y: mouse.y - window.frame.minY)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let grab else { return }
        let mouse = NSEvent.mouseLocation
        let wanted = CGRect(origin: CGPoint(x: mouse.x - grab.x, y: mouse.y - grab.y), size: window.frame.size)
        window.setFrameOrigin(CameraMirror.kept(wanted, inside: NSScreen.screens.map(\.visibleFrame)).origin)
    }

    override func mouseUp(with event: NSEvent) { grab = nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.bounds = bounds
        previewLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    func attach(_ session: AVCaptureSession?) {
        guard previewLayer.session !== session else { return }
        previewLayer.session = session
        guard session != nil else { return }
        if let connection = previewLayer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Câmeras externas sem espelhamento na conexão ainda saem espelhadas pela camada.
        previewLayer.transform = previewLayer.connection?.isVideoMirrored == true
            ? CATransform3DIdentity
            : CATransform3DMakeScale(-1, 1, 1)
        CATransaction.commit()
    }
}
