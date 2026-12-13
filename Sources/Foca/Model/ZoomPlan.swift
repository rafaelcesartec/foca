import Foundation

enum ZoomTuning {
    static let scale = 1.5        // a ampliação de uma faixa de zoom nova
    static let legacyScale = 2.0  // a de todo zoom antes da ampliação da faixa (`Edits.zoomScale`)
    static let ramp = 0.6       // segundos para entrar, sair ou deslizar entre dois focos
    static let hold = 1.5       // segundos ampliado depois do último clique ou tecla
    static let mergeGap = 3.0   // atividade mais próxima que isso continua no mesmo zoom
    static let fit = 0.6        // fração da área visível que um grupo de cliques pode ocupar
    static let textClick = 0.6  // caret que aparece até isso depois do clique: o clique foi numa caixa de texto
    static let keyCaret = 0.3   // caret lido até isso depois da tecla pertence a ela
    static let pan = 0.4        // segundos para a câmera acompanhar o texto
    static let caretLead = 0.3  // o caret fica a 30% da largura visível, sobrando espaço para o texto novo
    static let bubbleLead = 0.3   // segundos antes do cursor chegar em que a bolha começa a sair
    static let bubbleSlide = 0.35 // segundos para a bolha deslizar de um canto ao outro
    static let bubbleHold = 0.8   // segundos fora da área original antes de a bolha voltar
    static let bubblePad = 48.0   // folga em volta da bolha (pixels em 1080p)
    static let bubbleDwell = 0.3  // segundos que o cursor fica sobre a bolha para ela sair: passar por cima ou o zoom varrer não conta
    /// Controles em que um clique vale zoom: botão, campo de texto, seletor, menu, slider, caixa de marcar, link.
    /// Clique em outra coisa (texto solto, fundo da página) só vale com clique triplo.
    /// Arrastar com o botão apertado num texto por pelo menos isso (fração da tela) é selecionar: vale zoom.
    static let selectDrag = 0.01
    /// Onde apertar e arrastar seleciona texto (texto solto de app e de página, títulos de página, caixas de texto).
    static let textRoles: Set<String> = ["AXStaticText", "AXHeading", "AXWebArea", "AXTextArea", "AXTextField", "AXSearchField"]
    static let controlRoles: Set<String> = [
        "AXButton", "AXTextField", "AXTextArea", "AXSearchField", "AXComboBox", "AXPopUpButton", "AXMenuButton",
        "AXMenuItem", "AXMenuBarItem", "AXSlider", "AXCheckBox", "AXRadioButton", "AXIncrementor",
        "AXDisclosureTriangle", "AXSegmentedControl", "AXColorWell", "AXDateField", "AXLink", "AXDockItem",
    ]
}

/// Um trecho ampliado, em tempo da gravação original.
struct ZoomSegment: Codable, Equatable, Sendable {
    struct Pan: Codable, Equatable, Sendable {
        var t: Double  // quando a câmera começa a ir para o novo foco
        var x: Double
        var y: Double
    }

    var start: Double
    var end: Double
    var x: Double  // foco, 0...1
    var y: Double
    var scale = ZoomTuning.scale
    var pans: [Pan] = []  // a câmera acompanhando o texto enquanto se digita
    var manual = false    // criado ou mexido pela pessoa: o zoom automático não o substitui
    var ownScale = false  // ampliação mudada só neste zoom: a da faixa (`Edits.zoomScale`) não a troca
    var pinned = false    // foco escolhido à mão: a câmera fica nele em vez de ir atrás do cursor
}

extension ZoomSegment {
    // Um agente que escreve o edits.json à mão pode omitir os campos com padrão; sem isto, o arquivo inteiro falharia.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = try c.decode(Double.self, forKey: .start)
        end = try c.decode(Double.self, forKey: .end)
        x = try c.decode(Double.self, forKey: .x)
        y = try c.decode(Double.self, forKey: .y)
        scale = try c.decodeIfPresent(Double.self, forKey: .scale) ?? ZoomTuning.scale
        pans = try c.decodeIfPresent([Pan].self, forKey: .pans) ?? []
        manual = try c.decodeIfPresent(Bool.self, forKey: .manual) ?? false
        ownScale = try c.decodeIfPresent(Bool.self, forKey: .ownScale) ?? false
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
    }

    /// Foco escolhido à mão (clicando no vídeo, ou pelo `foca zoom --x --y`): sem as panorâmicas do texto, e a câmera
    /// não sai dele para ir atrás do cursor.
    mutating func pin(x: Double, y: Double) {
        self.x = x
        self.y = y
        pans = []
        pinned = true
    }
}

/// Um zoom por grupo de atividade. Clique num controle (botão, campo, seletor, slider): foca no clique. Clique numa
/// caixa de texto: foca no texto (caret), não no ponto clicado. Selecionar texto arrastando: foca no meio da seleção
/// e fica até soltar. Clique solto (texto, fundo) não dá zoom, a não ser triplo, que é pedir zoom ali de propósito; gravação sem o papel do clique (antiga, sem Acessibilidade) conta todos. Digitação: mantém o zoom e a câmera acompanha o texto.
/// Cliques próximos no tempo e que cabem juntos na área ampliada dividem um zoom; se não cabem, o
/// seguinte começa onde o anterior termina e a câmera desliza de um foco ao outro.
func planZoom(_ events: [InputEvent], scale: Double = ZoomTuning.scale) -> [ZoomSegment] {
    let carets = events.filter { $0.kind == .caret && $0.isInside }
    let half = 0.5 / scale  // metade da largura visível, em 0...1
    let reach = ZoomTuning.fit / scale
    var segments: [ZoomSegment] = []
    var box = (minX: 0.0, maxX: 0.0, minY: 0.0, maxY: 0.0)
    var last = -Double.infinity  // último clique ou tecla

    /// Centro da câmera que deixa o caret em `caretLead` da largura visível.
    func frame(_ caret: InputEvent) -> (x: Double, y: Double) {
        (caret.x + (0.5 - ZoomTuning.caretLead) * 2 * half, caret.y)
    }

    func open(at t: Double, _ p: (x: Double, y: Double)) {
        var start = max(0, t - ZoomTuning.ramp)
        if let previous = segments.last, t - last <= ZoomTuning.mergeGap || start < previous.end {
            // Encosta no zoom anterior: a câmera desliza direto para o novo foco.
            start = max(last, min(start, previous.end))
            segments[segments.count - 1].end = start
        }
        box = (p.x, p.x, p.y, p.y)
        segments.append(ZoomSegment(start: start, end: 0, x: p.x, y: p.y, scale: scale))
    }

    for (i, event) in events.enumerated() {
        let t = event.t
        var until = t  // o fim da atividade: numa seleção, quando o botão é solto
        switch event.kind {
        case .down where event.isInside:
            let caret = carets.first { $0.t >= t && $0.t <= t + ZoomTuning.textClick }
            // Seleção: apertou num texto e soltou longe dali.
            let selection = event.role.map(ZoomTuning.textRoles.contains) == true
                ? events[(i + 1)...].first(where: { $0.kind == .up || $0.kind == .down }).flatMap {
                    $0.kind == .up && hypot($0.x - event.x, $0.y - event.y) >= ZoomTuning.selectDrag ? $0 : nil
                } : nil
            let counts = event.role.map(ZoomTuning.controlRoles.contains) ?? true || caret != nil || (event.clicks ?? 1) >= 3
                || selection != nil
            guard counts else { continue }  // não abre, não estica e não move o zoom
            if let selection { until = selection.t }
            // Botão que abre um campo já focado (o "Salvar Como") também traz caret logo depois: o foco fica no botão.
            let button = event.role.map { ZoomTuning.controlRoles.contains($0) && !ZoomTuning.textRoles.contains($0) } ?? false
            let p = selection.map { (x: (event.x + $0.x) / 2, y: (event.y + $0.y) / 2) }
                ?? (button ? nil : caret.map(frame)) ?? (x: event.x, y: event.y)
            let grown = (minX: min(box.minX, p.x), maxX: max(box.maxX, p.x),
                         minY: min(box.minY, p.y), maxY: max(box.maxY, p.y))
            if t - last <= ZoomTuning.mergeGap, !segments.isEmpty,
               grown.maxX - grown.minX <= reach, grown.maxY - grown.minY <= reach {
                box = grown
                segments[segments.count - 1].x = (box.minX + box.maxX) / 2
                segments[segments.count - 1].y = (box.minY + box.maxY) / 2
            } else {
                open(at: t, p)
            }

        case .key where event.isTyping:
            // O caret logo depois da tecla; se ela não o moveu (shift, setas), o último lido há pouco.
            guard let caret = carets.first(where: { $0.t >= t && $0.t <= t + ZoomTuning.keyCaret })
                ?? carets.last(where: { $0.t <= t && t - $0.t <= ZoomTuning.mergeGap })
            else { continue }
            if segments.isEmpty || t - last > ZoomTuning.mergeGap {
                open(at: t, frame(caret))
                break
            }
            // Câmera parada enquanto o caret está na área confortável; quando chega perto da borda,
            // reposiciona para o caret voltar a `caretLead` e sobrar espaço para o texto novo.
            let segment = segments[segments.count - 1]
            let center = segment.pans.last.map { (x: $0.x, y: $0.y) } ?? (x: segment.x, y: segment.y)
            let left = min(max(center.x, half), 1 - half) - half
            let top = min(max(center.y, half), 1 - half) - half
            let rx = (caret.x - left) / (2 * half)
            let ry = (caret.y - top) / (2 * half)
            var target = center
            if rx < 0.1 || rx > 0.8 { target.x = frame(caret).x }
            if ry < 0.2 || ry > 0.8 { target.y = caret.y }
            if target != center {
                segments[segments.count - 1].pans.append(.init(t: t, x: target.x, y: target.y))
            }

        default:
            continue
        }
        segments[segments.count - 1].end = until + ZoomTuning.hold + ZoomTuning.ramp
        last = until
    }
    return segments
}
