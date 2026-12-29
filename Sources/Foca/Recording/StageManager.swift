import AppKit
import ScreenCaptureKit

enum StageManager {
    static let bundleID = "com.apple.WindowManager"

    // Na faixa lateral, até a janela em perspectiva consta como ativa e visível.
    static func overlays(in content: SCShareableContent) -> [CGRect] {
        content.windows.filter {
            $0.isOnScreen && $0.windowLayer == 0 && $0.owningApplication?.bundleIdentifier == bundleID
        }.map(\.frame)
    }

    static func isThumbnail(_ frame: CGRect, overlays: [CGRect]) -> Bool {
        !frame.isEmpty && overlays.contains { $0.contains(frame) }
    }

    // A resolução do arquivo fica fixa: espere a janela sair da faixa e terminar de crescer antes de medi-la.
    @MainActor
    static func restored(_ window: SCWindow, in content: SCShareableContent) async throws -> (SCWindow, SCShareableContent) {
        guard isThumbnail(window.frame, overlays: overlays(in: content)) else { return (window, content) }
        let owner = window.owningApplication?.processID
        if let owner, let app = NSRunningApplication(processIdentifier: owner) {
            // Com outro app em primeiro plano, activate() sozinho pode deixar a janela na faixa.
            if let url = app.bundleURL {
                let options = NSWorkspace.OpenConfiguration()
                options.addsToRecentItems = false
                options.promptsUserIfNeeded = false
                options.allowsRunningApplicationSubstitution = false
                NSWorkspace.shared.openApplication(at: url, configuration: options, completionHandler: nil)
            } else {
                app.activate()
            }
        }
        var previous: CGRect?
        let deadline = ContinuousClock.now + .seconds(3)
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
            let fresh = try await CaptureSources.shareableContent(onScreenOnly: false)
            guard let current = fresh.windows.first(where: {
                $0.windowID == window.windowID && $0.owningApplication?.processID == owner
            }), current.isOnScreen, !current.frame.isEmpty, current.frame != window.frame,
                !isThumbnail(current.frame, overlays: overlays(in: fresh)) else {
                previous = nil
                continue
            }
            if previous == current.frame { return (current, fresh) }
            previous = current.frame
        }
        throw FocaError.message(String(localized: "Traga a janela escolhida para a frente no Organizador Visual e tente de novo."), expected: true)
    }
}
