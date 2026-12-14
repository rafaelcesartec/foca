import Foundation

enum ZoomTuning {
    static let scale = 1.5        // a ampliação de uma faixa de zoom nova
    static let legacyScale = 2.0  // a de todo zoom antes da ampliação da faixa (`Edits.zoomScale`)
    static let scales = 1.25...4.0  // a ampliação que se pode escolher
    static let grow = 1.45      // o máximo que um zoom automático amplia além da faixa (1,5× vira até ~2,2×)
    static let smallControl = 0.02  // controle desse tamanho (fração da tela, ~um ícone) ou menor: amplia o máximo
    static let wideControl = 0.1    // controle desse tamanho ou maior: fica na ampliação da faixa
    static let cardFit = 0.9        // fração da área visível que o card em volta do texto pode ocupar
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
    var fit = 1.0         // automático: quanto amplia além da faixa para trazer o foco ao meio (ver `zoomFit`)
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
        fit = try c.decodeIfPresent(Double.self, forKey: .fit) ?? 1
    }

    /// A ampliação deste zoom quando a faixa está em `track`.
    func scale(onTrack track: Double) -> Double {
        min(max(track * fit, ZoomTuning.scales.lowerBound), ZoomTuning.scales.upperBound)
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

/// Quanto um zoom automático amplia além da faixa (1 = a faixa, `track`), para trazer ao meio da tela o que pede atenção.
/// Só com o tamanho do que está em foco (o controle, `size`, ou o card em volta do texto, `card`): sobe com o foco perto da
/// borda (na ampliação da faixa ele ficaria longe do meio) e com um controle pequeno, até `grow`, sem passar do que deixa
/// o elemento inteiro à vista; desce quando o card ou o grupo de cliques (`span`) não caberia. Sem tamanho, a faixa: ampliar
/// às cegas cortava o que se queria mostrar (a caixa de comandos larga). Tamanhos em fração da tela gravada, o lado maior.
// shortcut: o meio é o da tela gravada inteira, sem o recorte nem a proporção da saída; levar `viewRatio` se o 9:16 pedir.
func zoomFit(at p: (x: Double, y: Double), size: Double? = nil, card: Double? = nil, span: Double = 0, track: Double) -> Double {
    var fit = 1.0
    if let element = size ?? card, element > 0 {
        let edge = max(min(p.x, 1 - p.x, p.y, 1 - p.y), 0.01)
        let centering = 0.5 / edge / track
        let small = size.map { size in
            let k = log(max(size, 1e-4) / ZoomTuning.wideControl) / log(ZoomTuning.smallControl / ZoomTuning.wideControl)
            return 1 + (ZoomTuning.grow - 1) * min(max(k, 0), 1)
        } ?? 1
        fit = min(ZoomTuning.grow, max(1, centering, small), ZoomTuning.cardFit / (element * track))
    }
    if span > 0 { fit = min(fit, ZoomTuning.fit / (span * track)) }
    return fit
}

/// Um zoom por grupo de atividade. Clique num controle (botão, campo, seletor, slider): foca no clique. Clique numa
/// caixa de texto: foca no texto (caret), não no ponto clicado. Selecionar texto arrastando: foca no meio da seleção
/// e fica até soltar. Clique solto (texto, fundo) não dá zoom, a não ser triplo, que é pedir zoom ali de propósito; gravação sem o papel do clique (antiga, sem Acessibilidade) conta todos. Digitação: mantém o zoom e a câmera acompanha o texto.
/// Botão direito que abre um menu: o zoom mostra o menu inteiro, centrado nele.
/// Cliques próximos no tempo e que cabem juntos na área ampliada dividem um zoom; se não cabem, o
/// seguinte começa onde o anterior termina e a câmera desliza de um foco ao outro. Cada passo de uma ação ganha o seu
/// zoom: o botão que abre um diálogo, o texto digitado nele, o clique seguinte. A ampliação de cada um vem de `zoomFit`.
func planZoom(_ events: [InputEvent], scale: Double = ZoomTuning.scale) -> [ZoomSegment] {
    let carets = events.filter { $0.kind == .caret && $0.isInside }
    let reach = ZoomTuning.fit / scale
    var segments: [ZoomSegment] = []
    var box = (minX: 0.0, maxX: 0.0, minY: 0.0, maxY: 0.0)
    var last = -Double.infinity  // último clique ou tecla
    // Teclas sem caret (atalho que abre uma caixa de comandos, setas, Enter) encadeadas até a tecla que abre o zoom são a
    // mesma ação: o zoom começa na primeira delas, quando a caixa aparece, e não só quando surge um caret.
    var chain = Double.infinity, lastKey = -Double.infinity
    var onText = false  // o foco do zoom atual veio de um caret (clique numa caixa de texto ou digitação)
    var typed = false   // houve digitação no zoom atual: um clique depois dela abre outro zoom

    /// Centro da câmera que deixa o caret em `caretLead` da largura visível, na ampliação `zoom`.
    func frame(_ caret: InputEvent, _ zoom: Double) -> (x: Double, y: Double) {
        (caret.x + (0.5 - ZoomTuning.caretLead) / zoom, caret.y)
    }

    func open(at t: Double, _ p: (x: Double, y: Double), fit: Double, from first: Double = .infinity) {
        var start = max(0, t - ZoomTuning.ramp)
        start = min(start, max(first, segments.last?.end ?? 0))  // a cadeia de teclas nunca invade o zoom anterior
        if let previous = segments.last, t - last <= ZoomTuning.mergeGap || start < previous.end {
            // Encosta no zoom anterior: a câmera desliza direto para o novo foco.
            start = max(last, min(start, previous.end))
            segments[segments.count - 1].end = start
        }
        box = (p.x, p.x, p.y, p.y)
        var segment = ZoomSegment(start: start, end: 0, x: p.x, y: p.y)
        segment.fit = fit
        segment.scale = segment.scale(onTrack: scale)
        segments.append(segment)
    }

    for (i, event) in events.enumerated() {
        let t = event.t
        var until = t  // o fim da atividade: numa seleção, quando o botão é solto
        if event.kind == .key {
            if chain == .infinity || t - lastKey > ZoomTuning.mergeGap { chain = t }
            lastKey = t
        }
        switch event.kind {
        case .down where event.isInside:
            if let menu = event.menu {
                // Menu de contexto: um card, mostrado inteiro a partir do meio dele. O clique seguinte (no item) abre outro
                // zoom, como depois da digitação: juntar recentraria este e cortaria o menu.
                open(at: t, (menu.x, menu.y), fit: zoomFit(at: (menu.x, menu.y), card: menu.extent, track: scale))
                segments[segments.count - 1].pinned = true
                (onText, typed) = (false, true)
                break
            }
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
            let textCaret = selection == nil && !button ? caret : nil
            var p = selection.map { (x: (event.x + $0.x) / 2, y: (event.y + $0.y) / 2) } ?? (x: event.x, y: event.y)
            var fit = zoomFit(at: p, size: button ? event.extent : nil, track: scale)
            if let textCaret {
                fit = zoomFit(at: (textCaret.x, textCaret.y), card: textCaret.extent, track: scale)
                p = frame(textCaret, scale * fit)
            }
            let grown = (minX: min(box.minX, p.x), maxX: max(box.maxX, p.x),
                         minY: min(box.minY, p.y), maxY: max(box.maxY, p.y))
            onText = textCaret != nil
            if t - last <= ZoomTuning.mergeGap, !segments.isEmpty, !typed,
               grown.maxX - grown.minX <= reach, grown.maxY - grown.minY <= reach {
                box = grown
                let center = (x: (box.minX + box.maxX) / 2, y: (box.minY + box.maxY) / 2)
                let span = max(box.maxX - box.minX, box.maxY - box.minY)
                var segment = segments[segments.count - 1]
                (segment.x, segment.y) = center
                // O grupo tem de caber inteiro; um clique no mesmo ponto (duplo) não muda a ampliação.
                segment.fit = min(segment.fit, fit, span > 0 ? ZoomTuning.fit / (span * scale) : .infinity)
                segment.scale = segment.scale(onTrack: scale)
                segments[segments.count - 1] = segment
            } else {
                open(at: t, p, fit: fit)
                typed = false
            }

        case .key where event.isTyping:
            // O caret logo depois da tecla; se ela não o moveu (shift, setas), o último lido há pouco.
            guard let caret = carets.first(where: { $0.t >= t && $0.t <= t + ZoomTuning.keyCaret })
                ?? carets.last(where: { $0.t <= t && t - $0.t <= ZoomTuning.mergeGap })
            else { continue }
            defer { typed = true }
            // Começar a digitar num zoom que mostra um botão (o texto está noutro lugar, num diálogo): zoom novo no texto.
            if segments.isEmpty || t - last > ZoomTuning.mergeGap || !onText {
                let fit = zoomFit(at: (caret.x, caret.y), card: caret.extent, track: scale)
                open(at: t, frame(caret, scale * fit), fit: fit, from: chain)
                onText = true
                break
            }
            // Câmera parada enquanto o caret está na área confortável; quando chega perto da borda,
            // reposiciona para o caret voltar a `caretLead` e sobrar espaço para o texto novo.
            let segment = segments[segments.count - 1]
            let half = 0.5 / segment.scale  // metade da largura visível, em 0...1
            let center = segment.pans.last.map { (x: $0.x, y: $0.y) } ?? (x: segment.x, y: segment.y)
            let left = min(max(center.x, half), 1 - half) - half
            let top = min(max(center.y, half), 1 - half) - half
            let rx = (caret.x - left) / (2 * half)
            let ry = (caret.y - top) / (2 * half)
            var target = center
            if rx < 0.1 || rx > 0.8 { target.x = frame(caret, segment.scale).x }
            if ry < 0.2 || ry > 0.8 { target.y = caret.y }
            if target != center {
                segments[segments.count - 1].pans.append(.init(t: t, x: target.x, y: target.y))
            }

        default:
            continue
        }
        segments[segments.count - 1].end = until + ZoomTuning.hold + ZoomTuning.ramp
        last = until
        chain = .infinity
    }
    return segments
}
