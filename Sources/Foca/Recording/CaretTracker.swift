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
    private let target: AXUIElement
    private let area: CaptureArea
    private var active = false
    private var samples: [InputEvent] = []  // t no relógio do host
    private var roles: [Double: Control] = [:]  // t do clique → o que estava sob ele
    private var menus: [Double: InputEvent.Menu] = [:]  // t do clique → o menu de contexto que ele abriu
    private var seenApps: Set<pid_t> = []
    private var enhancedApps: Set<pid_t> = []  // precisam voltar ao normal no fim
    private var manualApps: Set<pid_t> = []  // Electron com a árvore ligada à mão: também voltam, senão gastam até fechar

    /// O controle sob um clique: o papel e o tamanho (fração da área capturada, o lado maior).
    struct Control: Sendable {
        var role: String
        var extent: Double?
    }

    /// Folhas, diálogos e pop-overs: o card que o zoom mostra inteiro quando se escreve dentro dele.
    private static let cardRoles: Set<String> = ["AXSheet", "AXPopover"]
    private static let dialogSubroles: Set<String> = ["AXDialog", "AXSystemDialog", "AXFloatingWindow"]

    init(area: CaptureArea) {
        self.area = area
        target = area.window.map { Self.application($0.pid) } ?? AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(target, 0.1)
    }

    private static func application(_ pid: pid_t) -> AXUIElement {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)  // um app travado não segura a gravação
        return app
    }

    @MainActor
    func start() {
        queue.async {
            self.active = true
            self.samples = []
            self.roles = [:]
            self.menus = [:]
        }
        nudge(after: [0])
    }

    /// Lê o caret depois de cada atraso: foco e texto só mudam um instante depois do clique ou da tecla.
    @MainActor
    func nudge(after delays: [Double]) {
        for delay in delays {
            // Ao gravar uma janela, o agente pode atuar nela mesmo com outro app na frente.
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                let pid = self.area.window?.pid ?? NSWorkspace.shared.frontmostApplication?.processIdentifier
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
    /// Com `menu` (botão direito, ⌃-clique), também o menu de contexto que o clique abriu, lido quando ele já está na tela.
    @MainActor
    func identify(at point: CGPoint, t: Double, pid: pid_t, menu: Bool = false) {
        let own = pid == getpid()
        // Fora da principal, pergunta só ao app do clique: no sistema todo, um ponto sobre uma janela do Foca roda o
        // hitTest dela nesta fila e derruba o app (FOCA-6).
        if menu {
            for delay in [0.25, 0.6] {  // o menu leva um instante para aparecer; um app lento, mais
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    if own {
                        let rect = self.menu(near: point)
                        self.queue.async { self.storeMenu(rect, t: t) }
                    } else {
                        self.queue.async { self.storeMenu(self.menu(near: point, in: Self.application(pid)), t: t) }
                    }
                }
            }
        }
        if own {
            DispatchQueue.main.async {
                let control = self.control(at: point)
                self.queue.async { if self.active, let control { self.roles[t] = control } }
            }
        } else {
            queue.async {
                guard self.active, let control = self.control(at: point, in: Self.application(pid)) else { return }
                self.roles[t] = control
            }
        }
    }

    /// Para de registrar, desfaz o que foi ligado nos navegadores e devolve as amostras, os papéis e os menus dos cliques.
    func stop() -> (samples: [InputEvent], roles: [Double: Control], menus: [Double: InputEvent.Menu]) {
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
                menus = [:]
            }
            return (samples, roles, menus)
        }
    }

    // MARK: - Fila `queue`

    private func sample(pid: pid_t?) {
        guard active else { return }
        if let pid, pid != getpid(), seenApps.insert(pid).inserted { enableWebAccessibility(pid) }
        store(focusedCaret())
    }

    private func store(_ caret: (rect: CGRect, card: CGRect?, t: Double)?) {
        guard active, let caret else { return }
        let point = area.normalize(CGPoint(x: caret.rect.minX, y: caret.rect.midY))
        var event = InputEvent(t: caret.t, x: point.x, y: point.y, kind: .caret)
        event.extent = caret.card.map(extent)
        if samples.last.map({ $0.x == event.x && $0.y == event.y }) != true { samples.append(event) }
    }

    private func storeMenu(_ rect: CGRect?, t: Double) {
        guard active, let rect, menus[t] == nil else { return }
        let center = area.normalize(CGPoint(x: rect.midX, y: rect.midY))
        menus[t] = InputEvent.Menu(x: center.x, y: center.y, extent: extent(rect))
    }

    /// O lado maior de `rect` em fração da área capturada.
    private func extent(_ rect: CGRect) -> Double {
        let area = area.current
        return max(rect.width / area.width, rect.height / area.height)
    }

    // MARK: - Leituras da Acessibilidade (na fila, ou na principal quando o alvo é o próprio Foca)

    /// O caret do elemento em foco no alvo, se for uma caixa de texto, e o card em volta dele, se houver.
    private func focusedCaret() -> (rect: CGRect, card: CGRect?, t: Double)? {
        guard let focused = value(target, "AXFocusedUIElement"), CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeDowncast(focused, to: AXUIElement.self)
        guard let rect = caretRect(element) else { return nil }
        let t = ProcessInfo.processInfo.systemUptime  // antes de subir até o card, que pode demorar: o caret é deste instante
        return (rect, card(around: element), t)
    }

    /// A folha, o diálogo ou o pop-over que contém `element`; nil numa janela comum (o texto de um editor não tem card).
    private func card(around element: AXUIElement) -> CGRect? {
        var element = element
        for _ in 0..<10 {  // cada leitura pode esperar até 0,1 s num app lento: poucos níveis
            guard let parent = value(element, "AXParent"), CFGetTypeID(parent) == AXUIElementGetTypeID() else { return nil }
            element = unsafeDowncast(parent, to: AXUIElement.self)
            let role = value(element, "AXRole") as? String
            if let role, Self.cardRoles.contains(role) { return bounds(element) }
            if role == "AXWindow" {
                let subrole = value(element, "AXSubrole") as? String
                return subrole.map(Self.dialogSubroles.contains) == true ? bounds(element) : nil
            }
        }
        return nil
    }

    /// O controle sob o ponto. O que está sob o mouse costuma ser o texto dentro do botão: sobe alguns níveis
    /// procurando um controle (e mede o controle achado) e, sem achar, fica com o papel de onde clicou. Nil sem Acessibilidade.
    private func control(at point: CGPoint, in root: AXUIElement? = nil) -> Control? {
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(root ?? target, Float(point.x), Float(point.y), &hit) == .success, var element = hit
        else { return nil }
        let leaf = value(element, "AXRole") as? String
        for _ in 0..<4 {
            if let role = value(element, "AXRole") as? String, ZoomTuning.controlRoles.contains(role) {
                return Control(role: role, extent: bounds(element).map(extent))
            }
            guard let parent = value(element, "AXParent"), CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
            element = unsafeDowncast(parent, to: AXUIElement.self)
        }
        return leaf.map { Control(role: $0) }
    }

    /// O menu aberto junto do ponto do clique: o macOS abre o menu de contexto com um canto no cursor, virado para o lado
    /// que cabe na tela, então um dos quatro pontos em volta cai num item dele. Nil sem menu (ou sem Acessibilidade).
    private func menu(near point: CGPoint, in root: AXUIElement? = nil) -> CGRect? {
        for (dx, dy) in [(20.0, 16.0), (-20, 16), (20, -16), (-20, -16)] {  // dentro do primeiro item, longe do canto arredondado
            var hit: AXUIElement?
            guard AXUIElementCopyElementAtPosition(root ?? target, Float(point.x + dx), Float(point.y + dy), &hit) == .success,
                  var element = hit
            else { continue }
            for _ in 0..<4 {
                if value(element, "AXRole") as? String == "AXMenu" { return bounds(element) }
                guard let parent = value(element, "AXParent"), CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
                element = unsafeDowncast(parent, to: AXUIElement.self)
            }
        }
        return nil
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
        guard Self.textRoles.contains(role), let box = bounds(element), box.height > 0 else { return nil }
        return CGRect(x: box.minX + min(8, box.width / 2), y: box.minY, width: 0, height: box.height)
    }

    /// Posição e tamanho do elemento, em coordenadas globais (origem em cima).
    private func bounds(_ element: AXUIElement) -> CGRect? {
        guard let position = value(element, "AXPosition"), let size = value(element, "AXSize"),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &origin),
              AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &extent), extent.width > 0, extent.height > 0
        else { return nil }
        return CGRect(origin: origin, size: extent)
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
