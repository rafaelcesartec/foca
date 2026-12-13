import Foundation

/// As teclas da gravação como a pilha de pílulas que aparece em cada instante, como as notificações empilhadas de um app web.
/// Calculado uma vez por edição; o compositor só amostra.
struct KeystrokeTrack: Sendable {
    /// O que a pílula mostra a partir de `t`, até a próxima tecla dela (o contador que sobe).
    private struct State: Sendable {
        var t: Double
        var text: String
    }

    /// Uma pílula da pilha num instante: `position` 0 é a mais nova (na âncora), 1 a segunda, e assim por diante; é contínua,
    /// para o desenho deslizar quando chega uma nova.
    struct Pill: Equatable, Sendable {
        let text: String
        let opacity: Double  // a da posição na pilha vezes a do fade de tempo
        let position: Double
        var life = 1.0       // só o fade de tempo: 1 até `linger`, depois cai a 0
    }

    /// Lugares abaixo da borda de cima de cada pílula, quando a pilha está no topo. A ordem é a mesma de embaixo (a mais
    /// velha em cima, a mais nova embaixo): sem espaço para subir, a mais nova entra embaixo das outras, e quando a mais
    /// velha some as de baixo sobem, junto com o fade dela.
    static func slotsBelowTop(_ pills: [Pill]) -> [Double] {
        guard let oldest = pills.last else { return [] }
        var reference = min(oldest.position, Double(stackSize - 1))  // a que está saindo por excesso já não segura o lugar
        if pills.count > 1, oldest.life < 1 {
            let next = pills[pills.count - 2].position
            reference = next + (reference - next) * oldest.life
        }
        return pills.map { reference - $0.position }
    }

    /// Quantas pílulas a pilha mostra. Enquanto a mais velha sai (`slide`), ela ainda aparece, já quase transparente: até `stackSize + 1`.
    static let stackSize = 3
    static let slide = 0.2  // segundos que as outras levam para dar lugar a uma pílula nova
    private static let stackOpacity = [1, 0.8, 0.4, 0]  // por posição na pilha; a última, o sumiço da que sai

    private let pills: [[State]]  // por pílula, do nascimento (a primeira) até a última repetição dela; só a mais nova recebe teclas
    private let linger: Double
    private let fade: Double

    /// O que o `init` lê do estilo; o resto (tamanho, posição, cores) só muda o desenho.
    /// Quem acrescentar leitura de outro campo de `KeystrokeStyle` no `init` tem que pô-lo aqui.
    static func sameTrack(_ a: KeystrokeStyle, _ b: KeystrokeStyle) -> Bool {
        (a.lineBreakDelay, a.linger, a.fadeDuration, a.showClicks) == (b.lineBreakDelay, b.linger, b.fadeDuration, b.showClicks)
    }

    /// Teclas de texto a menos disto uma da outra são digitação, mesmo sem o caret lido (campo que a Acessibilidade não lê).
    // shortcut: dois atalhos de uma letra a menos de meio segundo (J J, "g i") somem como texto; olhar o app da frente se incomodar.
    private static let typingBurst = 0.5

    /// Cada tecla que passa por `KeyLabel.isShortcut` vira pílula; a mesma de novo antes de `lineBreakDelay` sobe o contador
    /// ("⌫ ×10"). O texto digitado não aparece nem quebra o contador: o espaço entre palavras junta. Tecla sem rótulo
    /// (gravação antiga, entrada segura) nunca aparece. Com `showClicks`, os cliques viram pílula também.
    init(events: [InputEvent], style: KeystrokeStyle) {
        let events = events.sorted { $0.t < $1.t }
        let inText = Self.inText(events)
        var pills: [[State]] = []
        var repeated: (text: String, count: Int, t: Double)?  // a pílula que vem se repetindo
        for event in events {
            let t = event.t, modifiers = event.modifiers ?? ""
            let text: String
            if event.kind == .down, style.showClicks {
                text = Self.clickText(event)
            } else if event.kind == .key, let label = event.keyLabel, KeyLabel.isShortcut(label, modifiers: modifiers, inText: inText(t)) {
                text = Self.combo(label, modifiers)
            } else { continue }
            let count = repeated.flatMap { $0.text == text && t - $0.t < style.lineBreakDelay ? $0.count + 1 : nil } ?? 1
            repeated = (text, count, t)
            if count == 1 { pills.append([State(t: t, text: text)]) } else { pills[pills.count - 1].append(State(t: t, text: "\(text) ×\(count)")) }
        }
        self.pills = pills
        linger = style.linger
        fade = style.fadeDuration
    }

    /// Se a tecla de `t` caiu num campo de texto: o caret andou logo depois dela ou estava lá há pouco (o mesmo teste do
    /// zoom, `planZoom`), ou outra tecla de texto veio a menos de `typingBurst`. Gravação sem caret nem papel de clique (sem
    /// Acessibilidade) não diz: tudo conta como texto, e só atalhos e teclas especiais aparecem.
    private static func inText(_ events: [InputEvent]) -> (Double) -> Bool {
        let carets = events.filter { $0.kind == .caret }.map(\.t)
        guard !carets.isEmpty || events.contains(where: { $0.role != nil }) else { return { _ in true } }
        let letters = events.filter { $0.isTyping && $0.keyLabel.map(KeyLabel.isSpecial) == false }.map(\.t)
        return { t in  // a própria tecla está em `letters`: rajada é ter mais uma perto
            count(carets, (t - ZoomTuning.mergeGap)...(t + ZoomTuning.keyCaret)) > 0 || count(letters, (t - typingBurst)...(t + typingBurst)) > 1
        }
    }

    /// Quantos dos tempos (em ordem) caem em `range`, por busca binária: a trilha se refaz a cada mexida nos tempos.
    private static func count(_ times: [Double], _ range: ClosedRange<Double>) -> Int {
        func first(_ after: (Double) -> Bool) -> Int {
            var (low, high) = (0, times.count)
            while low < high {
                let mid = (low + high) / 2
                if after(times[mid]) { high = mid } else { low = mid + 1 }
            }
            return low
        }
        return first { $0 > range.upperBound } - first { $0 >= range.lowerBound }
    }

    /// O texto da pílula, como nos menus do macOS: os modificadores e a tecla em maiúscula ("⇧⌘A", "K"). Só com ⇧, um
    /// símbolo já é o caractere dele ("?", "!"), e o Espaço fica "␣".
    private static func combo(_ label: String, _ modifiers: String) -> String {
        if modifiers == "⇧", label.lowercased() == label.uppercased(), !KeyLabel.isSpecial(label) { return label }
        return modifiers + label.uppercased()
    }

    private static func clickText(_ event: InputEvent) -> String {
        let name = switch event.clicks ?? 1 {
        // Em inglês, como os atalhos do macOS e o KeyCastr: a pílula se lê igual em qualquer vídeo.
        case 2: "Double Click"
        case 3...: "Triple Click"
        default: "Click"
        }
        guard let modifiers = event.modifiers, !modifiers.isEmpty else { return name }
        return "\(modifiers) \(name)"
    }

    /// A pilha no instante `t` (tempo da gravação), da mais nova para a mais velha; vazia sem nenhuma. Cada pílula vive `linger`
    /// depois da última tecla dela e some com o fade, sozinha. Elas saem na ordem em que nasceram, então a que sai nunca tem
    /// outra atrás: as demais não se mexem. Só a chegada de uma nova as empurra, um lugar, em `slide` s.
    // shortcut: uma tecla de um trecho cortado ainda aparece nos primeiros `linger` s do trecho seguinte; filtrar pelos trechos se incomodar.
    func shown(at t: Double) -> [Pill] {
        var low = 0, high = pills.count  // a primeira pílula que nasce depois de `t`
        while low < high {
            let mid = (low + high) / 2
            if pills[mid][0].t <= t { low = mid + 1 } else { high = mid }
        }
        var stack: [Pill] = []
        var position = 0.0
        for versions in pills[..<low].reversed() {
            guard let state = versions.last(where: { $0.t <= t }) else { continue }
            let age = t - state.t
            guard age < linger + fade else { break }  // as mais velhas já sumiram também
            guard position < Double(Self.stackSize) else { break }
            let timeOpacity = age <= linger ? 1 : 1 - (age - linger) / fade
            stack.append(Pill(text: state.text, opacity: timeOpacity * Self.opacity(at: position), position: position, life: timeOpacity))
            let progress = min(max((t - versions[0].t) / Self.slide, 0), 1)
            position += 1 - (1 - progress) * (1 - progress) * (1 - progress)  // ease-out: cada pílula mais nova empurra um lugar
        }
        return stack
    }

    /// O que o preview mostra em `t`: as teclas da gravação, já no estilo novo; com `sample` e nenhuma à vista, a amostra.
    func preview(at t: Double, sample: Bool, style: KeystrokeStyle) -> [Pill] {
        let real = shown(at: t)
        return sample && real.isEmpty ? Self.sample(style) : real
    }

    /// Uma amostra parada das teclas, para a pessoa ver o estilo enquanto o edita: sempre 3 pílulas, com ⌃⌥⇧⌘P por cima.
    /// Passa pela mesma regra de sempre, então cliques, tamanho e cores valem nela: ⌫ ×3 e ⌘A embaixo, ou ⌘A e o clique.
    /// A permanência e o fade não valem: a amostra não some com o tempo.
    static func sample(_ style: KeystrokeStyle) -> [Pill] {
        let key = { (t: Double, label: String, modifiers: String?) in
            InputEvent(t: t, x: 0.5, y: 0.5, kind: .key, keyLabel: label, modifiers: modifiers)
        }
        let step = KeystrokeStyle.lineBreakDelays.lowerBound / 2  // o ⌫ junta até com a junção mais curta
        let events = [
            key(0, "⌫", nil), key(step, "⌫", nil), key(2 * step, "⌫", nil), key(3 * step, "A", "⌘"),
            InputEvent(t: 4 * step, x: 0.5, y: 0.5, kind: .down, clicks: 1),  // só com `showClicks`
            key(5 * step, "P", "⌃⌥⇧⌘"),
        ]
        var style = style
        style.linger = .infinity
        return KeystrokeTrack(events: events, style: style).shown(at: 5 * step + 2 * slide)  // o deslize da última já acabou
    }

    private static func opacity(at position: Double) -> Double {
        let i = min(Int(position), stackOpacity.count - 2)
        return stackOpacity[i] + (stackOpacity[i + 1] - stackOpacity[i]) * (position - Double(i))
    }
}
