import AppKit
import ApplicationServices

/// Lê pela Acessibilidade onde está o cursor de texto (caret) no app em foco e que tipo de controle está sob cada
/// clique. Guarda só posições e papéis, nunca o texto. Sem a permissão de Acessibilidade, não registra nada.
final class CaretTracker: @unchecked Sendable {  // o estado só é tocado na fila `queue`
    private static let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXSearchField", "AXComboBox"]
    private static let chromium: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.canary", "com.brave.Browser", "com.microsoft.edgemac",
        "company.thebrowser.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "org.chromium.Chromium",
    ]

    private let queue = DispatchQueue(label: "foca.caret", qos: .userInitiated)
    private let system = AXUIElementCreateSystemWide()
    private let area: CaptureArea
    private var active = false
    private var samples: [InputEvent] = []  // t no relógio do host
    private var roles: [Double: String] = [:]  // t do clique → papel do que estava sob ele
    private var seenApps: Set<pid_t> = []
    private var enhancedApps: Set<pid_t> = []  // precisam voltar ao normal no fim
    private var manualApps: Set<pid_t> = []  // Electron com a árvore ligada à mão: também voltam, senão gastam até fechar

    init(area: CaptureArea) {
        self.area = area
        AXUIElementSetMessagingTimeout(system, 0.1)  // um app travado não segura a gravação
    }

    @MainActor
    func start() {
        queue.async {
            self.active = true
            self.samples = []
            self.roles = [:]
        }
        nudge(after: [0])
    }

    /// Lê o caret depois de cada atraso: foco e texto só mudam um instante depois do clique ou da tecla.
    @MainActor
    func nudge(after delays: [Double]) {
        for delay in delays {
            // O app da frente é lido no atraso; o próprio Foca só responde à Acessibilidade na thread principal (fora dela caía).
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
                if pid == getpid() {
                    let caret = self.focusedCaret()
                    self.queue.async { self.store(caret) }
                } else {
                    self.queue.async { self.sample(pid: pid) }
                }
            }
        }
    }

    /// O controle sob o clique em `point` (global, origem em cima), guardado para o clique do instante `t`. Fora da
    /// thread principal, para um app lento não atrasar a gravação; `own` (clique numa janela do Foca), na principal.
    @MainActor
    func identify(at point: CGPoint, t: Double, own: Bool) {
        if own {
            DispatchQueue.main.async {
                let role = self.controlRole(at: point)
                self.queue.async { if self.active, let role { self.roles[t] = role } }
            }
        } else {
            queue.async {
                guard self.active, let role = self.controlRole(at: point) else { return }
                self.roles[t] = role
            }
        }
    }

    /// Para de registrar, desfaz o que foi ligado nos navegadores e devolve as amostras e os papéis dos cliques.
    func stop() -> (samples: [InputEvent], roles: [Double: String]) {
        queue.sync {
            active = false
            for pid in enhancedApps {
                AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), "AXEnhancedUserInterface" as CFString, kCFBooleanFalse)
            }
            for pid in manualApps {
                AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), "AXManualAccessibility" as CFString, kCFBooleanFalse)
            }
            enhancedApps = []
            manualApps = []
            seenApps = []
            defer {
                samples = []
                roles = [:]
            }
            return (samples, roles)
        }
    }

    // MARK: - Fila `queue`

    private func sample(pid: pid_t?) {
        guard active else { return }
        if let pid, pid != getpid(), seenApps.insert(pid).inserted { enableWebAccessibility(pid) }
        store(focusedCaret())
    }

    private func store(_ caret: CGRect?) {
        guard active, let caret else { return }
        let point = area.normalize(CGPoint(x: caret.minX, y: caret.midY))
        let event = InputEvent(t: ProcessInfo.processInfo.systemUptime, x: point.x, y: point.y, kind: .caret)
        if samples.last.map({ $0.x == event.x && $0.y == event.y }) != true { samples.append(event) }
    }

    // MARK: - Leituras da Acessibilidade (na fila, ou na principal quando o alvo é o próprio Foca)

    /// O caret do elemento em foco no Mac, se for uma caixa de texto.
    private func focusedCaret() -> CGRect? {
        guard let focused = value(system, "AXFocusedUIElement"), CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        return caretRect(unsafeDowncast(focused, to: AXUIElement.self))
    }

    /// O papel do controle sob o ponto. O que está sob o mouse costuma ser o texto dentro do botão: sobe alguns níveis
    /// procurando um controle e, sem achar, fica com o papel de onde clicou. Nil sem Acessibilidade.
    private func controlRole(at point: CGPoint) -> String? {
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success, var element = hit
        else { return nil }
        let leaf = value(element, "AXRole") as? String
        for _ in 0..<4 {
            if let role = value(element, "AXRole") as? String, ZoomTuning.controlRoles.contains(role) { return role }
            guard let parent = value(element, "AXParent"), CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
            element = unsafeDowncast(parent, to: AXUIElement.self)
        }
        return leaf
    }

    /// Chromium e Electron só montam a árvore de acessibilidade da página quando alguém pede.
    private func enableWebAccessibility(_ pid: pid_t) {
        let app = AXUIElementCreateApplication(pid)
        // Só o que estava desligado volta a desligar no fim: um leitor de tela (VoiceOver, Grammarly) pode ter ligado antes.
        let manualWasOn = value(app, "AXManualAccessibility") as? Bool == true
        if AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue) == .success {
            if !manualWasOn { manualApps.insert(pid) }
            return
        }
        guard value(app, "AXEnhancedUserInterface") as? Bool != true,
              let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
              Self.chromium.contains(bundle),
              AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue) == .success
        else { return }
        enhancedApps.insert(pid)
    }

    /// Retângulo do caret em coordenadas globais (origem em cima); `minX` é a posição do caret.
    private func caretRect(_ element: AXUIElement) -> CGRect? {
        // Só caixas de texto e áreas editáveis: o "caret" de uma página comum não interessa.
        guard let role = value(element, "AXRole") as? String,
              Self.textRoles.contains(role) || value(element, "AXEditableAncestor") != nil
        else { return nil }

        // Páginas web (Safari, Chrome): posição via text markers.
        if let marker = value(element, "AXSelectedTextMarkerRange"),
           let rect = rect(element, "AXBoundsForTextMarkerRange", marker) {
            return rect
        }
        // Apps nativos e campos de formulário.
        if let selection = value(element, "AXSelectedTextRange"), CFGetTypeID(selection) == AXValueGetTypeID() {
            var range = CFRange()
            if AXValueGetValue(unsafeDowncast(selection, to: AXValue.self), .cfRange, &range) {
                if let parameter = AXValueCreate(.cfRange, &range), let rect = rect(element, "AXBoundsForRange", parameter) {
                    return rect
                }
                // Alguns apps não dão retângulo para seleção vazia: usa o fim do caractere anterior.
                var previous = CFRange(location: range.location - 1, length: 1)
                if range.location > 0, let parameter = AXValueCreate(.cfRange, &previous),
                   let rect = rect(element, "AXBoundsForRange", parameter) {
                    return CGRect(x: rect.maxX, y: rect.minY, width: 0, height: rect.height)
                }
            }
        }
        // Sem caret legível: começo da caixa de texto, onde o texto começa.
        guard Self.textRoles.contains(role),
              let position = value(element, "AXPosition"), let size = value(element, "AXSize"),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &origin),
              AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &extent), extent.height > 0
        else { return nil }
        return CGRect(x: origin.x + min(8, extent.width / 2), y: origin.y, width: 0, height: extent.height)
    }

    private func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success ? result : nil
    }

    private func rect(_ element: AXUIElement, _ attribute: String, _ parameter: CFTypeRef) -> CGRect? {
        var result: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, attribute as CFString, parameter, &result) == .success,
              let result, CFGetTypeID(result) == AXValueGetTypeID()
        else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(unsafeDowncast(result, to: AXValue.self), .cgRect, &rect), rect.height > 0 else { return nil }
        return rect
    }
}
