import Foundation

/// As legendas de uma gravação: as frases em cada idioma gerado e como aparecem. Opcional em `Edits`, então
/// edits.json de antes delas abre sem nada especial.
struct Captions: Codable, Equatable, Sendable {
    var visible = true
    var spoken: String                 // idioma da fala (BCP 47, "pt-BR"): o primeiro gerado
    var language: String               // o idioma mostrado no vídeo
    var tracks: [String: [Caption]]    // por idioma; tempos da gravação original, como os zooms
    var size = 1.0                     // multiplica o tamanho padrão do texto
    var karaoke = false                // destaca a palavra falada (sem `words` que batam com o texto, o tempo de cada palavra é estimado)
    var highlight = Captions.defaultHighlight  // "#RRGGBB" da palavra falada no destaque
    var textColor = "#FFFFFF"          // a letra; sem caixa, com a borda fina em volta
    var hasBox = false                 // a frase numa caixa de `boxColor`, no lugar da borda
    var boxColor = "#000000CC"         // "#RRGGBB" ou "#RRGGBBAA"
    var serif = false                  // letra com serifa (a do sistema, New York) no lugar da sem serifa
    var font: String? = nil            // a família instalada no Mac ("Helvetica Neue"); nil é a do sistema, e aí vale `serif`
    var weight = Weight.semibold
    var uppercase = false              // a frase toda em maiúsculas
    var strokeColor: String? = nil     // a borda, sem caixa; nil é a oposta à letra
    var highlightBox = false           // a palavra falada numa caixa de `highlight`, com a letra em `textColor`, no lugar de só mudar de cor
    /// Onde a pessoa arrastou a legenda: o centro dela no vídeo (0...1, origem em cima), em qualquer formato. nil é
    /// o lugar padrão de cada formato.
    var position: Position? = nil
    /// O mesmo para a legenda do som da tela (a do microfone usa `position`).
    var systemPosition: Position? = nil

    struct Position: Codable, Equatable, Sendable {
        var x: Double
        var y: Double
    }

    static let defaultHighlight = "#FFD133"  // o amarelo de sempre

    init(spoken: String, lines: [Caption]) {
        self.spoken = spoken
        language = spoken
        tracks = [spoken: lines]
    }

    /// As frases no ar no instante `t` da gravação, no idioma mostrado: no máximo uma por fonte, a do microfone (ou
    /// sem fonte) primeiro.
    func lines(at t: Double) -> [Caption] {
        let live = (tracks[language] ?? []).filter { $0.start <= t && t < $0.end }
        return [live.first { $0.source != .system }, live.first { $0.source == .system }].compactMap { $0 }
    }

    /// A primeira frase no ar no instante `t` (ver `lines(at:)`).
    func line(at t: Double) -> Caption? { lines(at: t).first }

    /// Junta as transcrições do microfone e do som da tela em ordem de início, cada frase com a sua fonte. O microfone
    /// capta o alto-falante: a frase dele que repete uma do som da tela (no mesmo tempo, com as mesmas palavras) sai, e
    /// fica a do som da tela, que é a fonte limpa.
    static func merged(microphone: [Caption], system: [Caption]) -> [Caption] {
        let system = system.map { line -> Caption in var line = line; line.source = .system; return line }
        let own = microphone.filter { m in !system.contains { m.echoes($0) } }
            .map { line -> Caption in var line = line; line.source = .microphone; return line }
        // No mesmo instante, o microfone vem primeiro.
        return (own + system).sorted { $0.start != $1.start ? $0.start < $1.start : $0.source == .microphone && $1.source == .system }
    }
}

extension Captions {
    // Campo que falta fica no padrão: um `captions` escrito à mão por um agente não derruba o edits.json inteiro.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tracks = try c.decodeIfPresent([String: [Caption]].self, forKey: .tracks) ?? [:]
        spoken = try c.decodeIfPresent(String.self, forKey: .spoken) ?? tracks.keys.sorted().first ?? ""
        language = try c.decodeIfPresent(String.self, forKey: .language) ?? spoken
        visible = try c.decodeIfPresent(Bool.self, forKey: .visible) ?? true
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? 1
        karaoke = try c.decodeIfPresent(Bool.self, forKey: .karaoke) ?? false
        highlight = try c.decodeIfPresent(String.self, forKey: .highlight) ?? Self.defaultHighlight
        look = try Look(from: decoder)  // os campos do visual moram no mesmo objeto
        position = try c.decodeIfPresent(Position.self, forKey: .position)
        systemPosition = try c.decodeIfPresent(Position.self, forKey: .systemPosition)
    }
}

extension Captions {
    /// Os dois estilos do painel Legenda: a letra com a borda fina em volta, ou a frase numa caixa. Cada um tem o jeito
    /// normal (letra clara; borda ou caixa escura) e o invertido. O destaque da palavra falada (`karaoke`), o tamanho, a cor
    /// do destaque e o lugar não são estilo: ficam como a pessoa deixou. O `rawValue` é o nome no comando `foca`.
    enum Preset: String, CaseIterable, Sendable {
        case classic, box
    }

    enum Weight: String, Codable, CaseIterable, Sendable {
        case regular, semibold, heavy
    }

    /// O visual da legenda, o que um estilo guarda: letra, borda, caixa, fonte e o jeito do destaque. O padrão é a Clássica.
    struct Look: Codable, Equatable, Hashable, Sendable {
        var textColor = "#FFFFFF"
        var strokeColor: String? = nil
        var hasBox = false
        var boxColor = "#000000CC"
        var serif = false
        var font: String? = nil
        var weight = Weight.semibold
        var uppercase = false
        var highlightBox = false
    }

    var look: Look {
        get { Look(textColor: textColor, strokeColor: strokeColor, hasBox: hasBox, boxColor: boxColor, serif: serif, font: font,
                   weight: weight, uppercase: uppercase, highlightBox: highlightBox) }
        set { (textColor, strokeColor, hasBox, boxColor, serif, font, weight, uppercase, highlightBox) =
            (newValue.textColor, newValue.strokeColor, newValue.hasBox, newValue.boxColor, newValue.serif, newValue.font,
             newValue.weight, newValue.uppercase, newValue.highlightBox) }
    }

    /// O visual de um estilo fixo, normal ou invertido (as cores da letra e da borda ou caixa trocadas).
    static func look(_ preset: Preset, inverted: Bool) -> Look {
        // Sem caixa, a borda fina sai da cor oposta à da letra.
        Look(textColor: inverted ? "#000000" : "#FFFFFF", hasBox: preset == .box, boxColor: inverted ? "#FFFFFF" : "#000000CC")
    }

    /// O estilo fixo com que a legenda está; nil num visual próprio.
    var preset: Preset? {
        Preset.allCases.first { preset in [false, true].contains { look == Self.look(preset, inverted: $0) } }
    }

    /// Se a letra é escura (e a borda ou a caixa, clara): a chave "Inverter cores" do painel.
    var inverted: Bool {
        let value = UInt32(textColor.dropFirst().prefix(6), radix: 16) ?? 0xFFFFFF
        return 0.299 * Double(value >> 16 & 0xFF) + 0.587 * Double(value >> 8 & 0xFF) + 0.114 * Double(value & 0xFF) < 128
    }

    /// Põe o visual inteiro de um estilo fixo, normal ou invertido.
    mutating func apply(_ preset: Preset, inverted: Bool) { look = Self.look(preset, inverted: inverted) }
}

extension Captions.Look {
    // Campo que falta fica no padrão, e um peso desconhecido também: um estilo escrito à mão não derruba o arquivo.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Self()
        textColor = try c.decodeIfPresent(String.self, forKey: .textColor) ?? d.textColor
        strokeColor = try c.decodeIfPresent(String.self, forKey: .strokeColor)
        hasBox = try c.decodeIfPresent(Bool.self, forKey: .hasBox) ?? d.hasBox
        boxColor = try c.decodeIfPresent(String.self, forKey: .boxColor) ?? d.boxColor
        serif = try c.decodeIfPresent(Bool.self, forKey: .serif) ?? d.serif
        font = try c.decodeIfPresent(String.self, forKey: .font)
        weight = (try? c.decodeIfPresent(Captions.Weight.self, forKey: .weight)) ?? d.weight
        uppercase = try c.decodeIfPresent(Bool.self, forKey: .uppercase) ?? d.uppercase
        highlightBox = try c.decodeIfPresent(Bool.self, forKey: .highlightBox) ?? d.highlightBox
    }
}

struct Caption: Codable, Equatable, Hashable, Sendable {
    var start: Double
    var end: Double
    var text: String
    var words: [Word]? = nil  // tempo de cada palavra, da transcrição; some na tradução; ao corrigir o texto, cada palavra que ficou guarda o tempo
    var source: Edits.Source? = nil  // de onde veio a fala: o microfone (quem apresenta) ou o som da tela; nil numa legenda antiga

    /// O trecho de `text` da palavra falada no instante `t`, para o karaokê. Nil antes da primeira palavra. Sem `words`
    /// que batam com o texto (à mão, tradução), estima o tempo dividindo [start, end] pelo tamanho de cada palavra.
    func spokenRange(at t: Double) -> NSRange? {
        var spans: [(range: NSRange, start: Double)] = []
        var at = 0
        if let words, words.map(\.text).joined(separator: " ") == text {
            for w in words {
                let n = (w.text as NSString).length
                spans.append((NSRange(location: at, length: n), w.start))
                at += n + 1
            }
        } else {
            let parts = text.split(separator: " ", omittingEmptySubsequences: false).map { $0.utf16.count }
            let total = Double(parts.reduce(0, +))
            var done = 0
            for n in parts {
                if n > 0 { spans.append((NSRange(location: at, length: n), start + (end - start) * Double(done) / total)) }
                at += n + 1
                done += n
            }
        }
        return spans.last(where: { $0.start <= t })?.range
    }
}

extension Caption {
    /// Esta frase (do microfone) é o eco de `other` (do som da tela): as duas se sobrepõem em pelo menos metade da mais
    /// curta, e pelo menos 60% das palavras desta estão em `other`, sem acento, maiúscula nem pontuação.
    fileprivate func echoes(_ other: Caption) -> Bool {
        let overlap = min(end, other.end) - max(start, other.start)
        guard overlap >= min(end - start, other.end - other.start) / 2 else { return false }
        func words(_ text: String) -> [String] {
            text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
                .split { !$0.isLetter && !$0.isNumber }.map(String.init)
        }
        let mine = words(text), theirs = Set(words(other.text))
        return !mine.isEmpty && Double(mine.filter(theirs.contains).count) >= 0.6 * Double(mine.count)
    }

    /// A fonte mais alta durante [start, end], pela média do volume das janelas de `window` segundos. O microfone capta o
    /// alto-falante: só o volume diz quem falou. Sem janelas de uma fonte, a outra vence.
    static func louder(start: Double, end: Double, microphone: [Float], system: [Float], window: Double) -> Edits.Source {
        func mean(_ levels: [Float]) -> Float? {
            let lo = max(0, Int(start / window)), hi = min(levels.count - 1, Int(end / window))
            guard lo <= hi else { return nil }
            return levels[lo...hi].reduce(0, +) / Float(hi - lo + 1)
        }
        guard let system = mean(system) else { return .microphone }
        guard let microphone = mean(microphone) else { return .system }
        // A voz principal é a de quem apresenta: uma música de fundo na tela não leva as frases dela.
        return system > microphone * 2 ? .system : .microphone
    }

    /// A frase como aparece depois dos cortes: só as palavras que começam num trecho mantido.
    func kept(in keep: [TimeRange]) -> Caption {
        guard let words, words.map(\.text).joined(separator: " ") == text else { return self }
        var line = self
        line.words = words.filter { w in keep.contains { $0.contains(w.start) } }
        line.text = line.words!.map(\.text).joined(separator: " ")
        return line
    }
}

extension Captions {
    /// Só para mostrar: some a frase cujas palavras foram todas cortadas; a sem palavras (à mão, tradução) fica.
    func kept(in keep: [TimeRange]) -> Captions {
        var shown = self
        shown.tracks = tracks.mapValues { $0.map { $0.kept(in: keep) }.filter { $0.words?.isEmpty != true } }
        return shown
    }
}

extension Edits {
    /// Uma frase por ocorrência no vídeo editado. Voltar na gravação começa outra cópia da frase.
    func editedCaptions(_ line: Caption) -> [Caption] {
        let timed = line.words.map { $0.map(\.text).joined(separator: " ") == line.text } ?? false
        var result: [Caption] = []
        var at = 0.0, lastEnd = -Double.infinity
        for clip in keep {
            defer { at += clip.editedDuration }
            let lo = max(line.start, clip.start), hi = min(line.end, clip.end)
            guard lo < hi else { continue }
            func edited(_ t: Double) -> Double { at + (t - clip.start) / clip.speed }
            let start = edited(lo), end = edited(hi)
            if let last = result.last, abs(last.end - start) < 1e-9, lo >= lastEnd {
                result[result.count - 1].end = end
            } else {
                result.append(Caption(start: start, end: end, text: line.text, words: timed ? [] : nil, source: line.source))
            }
            lastEnd = hi
            if timed, let words = line.words {
                for word in words where clip.contains(word.start) {
                    result[result.count - 1].words?.append(Word(text: word.text, start: edited(word.start), end: edited(min(word.end, clip.end))))
                }
            }
        }
        if timed {
            result.removeAll { $0.words?.isEmpty == true }
            for i in result.indices { result[i].text = result[i].words?.map(\.text).joined(separator: " ") ?? "" }
        }
        return result
    }
}

/// Uma palavra falada, com o tempo na gravação.
struct Word: Codable, Equatable, Hashable, Sendable {
    var text: String
    var start: Double
    var end: Double
}
