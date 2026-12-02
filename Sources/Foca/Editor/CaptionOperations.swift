import Foundation

// MARK: Legendas

/// Frases da legenda mexidas na linha do tempo. Mudam o idioma mostrado e as traduções alinhadas a ele (mesmo
/// número de frases, como a tradução frase a frase deixa); o texto de cada idioma só muda no próprio idioma.
extension Edits {
    static let minCaption = 0.3

    /// A frase `i` do idioma mostrado e o espaço livre entre as vizinhas da mesma fonte (tempo da gravação): frases de
    /// fontes diferentes podem se sobrepor, as da mesma não.
    private func captionBounds(_ i: Int, duration: Double) -> (line: Caption, lo: Double, hi: Double)? {
        guard let captions, let lines = captions.tracks[captions.language], lines.indices.contains(i) else { return nil }
        let system = lines[i].source == .system
        let before = lines[..<i].last { ($0.source == .system) == system }
        let after = lines[(i + 1)...].first { ($0.source == .system) == system }
        return (lines[i], before?.end ?? 0, after?.start ?? duration)
    }

    /// Os idiomas com as frases alinhadas às do idioma mostrado. Um idioma com voz própria (blocos de voz) tem o tempo
    /// da voz dele: mexer nele não arrasta os outros, nem os outros o arrastam.
    var alignedCaptionLanguages: [String] {
        guard let captions, let count = captions.tracks[captions.language]?.count else { return [] }
        let own = voiceLanguages
        if own.contains(captions.language) { return [captions.language] }
        return captions.tracks.keys.filter { captions.tracks[$0]?.count == count && !own.contains($0) }
    }

    private mutating func setCaption(_ i: Int, start: Double, end: Double) {
        for language in alignedCaptionLanguages {
            guard let line = captions?.tracks[language]?[i] else { continue }
            // As palavras acompanham a frase: mesma posição relativa dentro do novo intervalo.
            let stretch = (end - start) / max(line.end - line.start, 1e-9)
            captions?.tracks[language]?[i].words = line.words?.map {
                Word(text: $0.text, start: start + ($0.start - line.start) * stretch, end: start + ($0.end - line.start) * stretch)
            }
            captions?.tracks[language]?[i].start = start
            captions?.tracks[language]?[i].end = end
        }
    }

    /// Arrasta a frase `i` inteira para começar em `start`, sem invadir as vizinhas.
    mutating func moveCaption(_ i: Int, toStart start: Double, duration: Double) {
        guard let (line, lo, hi) = captionBounds(i, duration: duration) else { return }
        let length = line.end - line.start
        let s = max(lo, min(start, hi - length))
        setCaption(i, start: s, end: s + length)
    }

    /// Muda o início e/ou o fim da frase `i`, com no mínimo `minCaption` e sem invadir as vizinhas.
    mutating func resizeCaption(_ i: Int, start: Double? = nil, end: Double? = nil, duration: Double) {
        guard let (line, lo, hi) = captionBounds(i, duration: duration) else { return }
        if let start, let end {  // as duas pontas: primeiro a que cresce, para uma não travar na outra
            for edge in end > line.end ? [false, true] : [true, false] {
                resizeCaption(i, start: edge ? start : nil, end: edge ? nil : end, duration: duration)
            }
            return
        }
        let s = start.map { max(lo, min($0, line.end - Self.minCaption)) } ?? line.start
        let e = end.map { min(hi, max($0, s + Self.minCaption)) } ?? line.end
        setCaption(i, start: s, end: e)
    }

    /// Troca o texto da frase `i` só no idioma mostrado.
    mutating func setCaptionText(_ i: Int, _ text: String) {
        guard let language = captions?.language, captions?.tracks[language]?.indices.contains(i) == true else { return }
        guard let line = captions?.tracks[language]?[i] else { return }
        captions?.tracks[language]?[i].text = text
        captions?.tracks[language]?[i].words = line.words.map { old in
            // Tirar à mão a repetição que o corte já tirou: casa com as palavras que aparecem, não com a 1ª ocorrência, que está no corte.
            let shown = line.kept(in: keep).words ?? old
            let base = !shown.isEmpty && text.split(whereSeparator: \.isWhitespace).count <= shown.count ? shown : old
            return Self.retimed(base, to: text, line: line)
        }
    }

    /// As palavras do texto novo com o tempo das antigas: a que não mudou guarda o seu; a que trocou palavras
    /// ("Hyper Frame" → "HyperFrames") vai do início da primeira ao fim da última; a digitada fica no tempo da vizinha
    /// (o `end` dela engoliria a pausa que o cut-silences tira, e a palavra sumiria no corte).
    private static func retimed(_ old: [Word], to text: String, line: Caption) -> [Word] {
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        let diff = tokens.difference(from: old.map(\.text))
        var removed: [Int] = [], inserted = Set<Int>()
        for change in diff {
            switch change {
            case .remove(let offset, _, _): removed.append(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        removed.sort()
        var result: [Word] = []
        var k = 0  // próxima palavra antiga ainda não usada
        for (j, token) in tokens.enumerated() {
            if !inserted.contains(j) {
                while removed.contains(k) { k += 1 }  // palavra antiga trocada que ficou para trás
                result.append(Word(text: token, start: old[k].start, end: old[k].end))
                k += 1
                continue
            }
            // As palavras antigas removidas neste ponto dão o tempo ao token novo.
            var gone: [Word] = []
            while removed.contains(k) { gone.append(old[k]); k += 1 }
            if let first = gone.first, let last = gone.last {
                result.append(Word(text: token, start: first.start, end: last.end))
            } else if let prev = result.last {
                result.append(Word(text: token, start: prev.start, end: prev.end))
            } else if k < old.count {
                result.append(Word(text: token, start: old[k].start, end: old[k].end))
            } else {
                result.append(Word(text: token, start: line.start, end: line.end))
            }
        }
        return result
    }

    static let newCaptionLength = 2.0

    /// Legendas novas. As primeiras, no vertical, com a palavra falada destacada: é o jeito que se acompanha no celular. As frases
    /// escritas à mão que não pisam na fala nova ficam, e o tamanho, o visual inteiro (`look`) e o lugar das legendas de antes passam.
    mutating func startCaptions(spoken: String, lines: [Caption], visible: Bool = true) {
        let manual = captions.flatMap { $0.tracks[$0.spoken] }?.filter { m in
            m.words == nil && !lines.contains { $0.start < m.end && m.start < $0.end }
        } ?? []
        var new = Captions(spoken: spoken, lines: (lines + manual).sorted { $0.start < $1.start })
        new.karaoke = frame.aspect == .vertical
        new.visible = visible
        if let old = captions {
            (new.size, new.highlight, new.position, new.systemPosition) = (old.size, old.highlight, old.position, old.systemPosition)
            // O destaque também: a proporção já o liga ao passar para o 9:16 (`setAspect`).
            (new.look, new.karaoke) = (old.look, old.karaoke)
        }
        captions = new
    }

    /// Uma frase nova, vazia, em `t` (tempo da gravação), no idioma mostrado; sem legendas ainda, cria as legendas no
    /// idioma `language`. Dura `length` (2 s), ou até a frase seguinte (`Edits.newBlock`). Nil se `t` cai dentro de outra
    /// frase do microfone (a nova é dele; uma do som da tela pode ficar por baixo) ou se não há espaço. Fica só no idioma mostrado: as traduções têm outra quantidade de frases a partir daqui.
    @discardableResult
    mutating func addCaption(at t: Double, length: Double = newCaptionLength, duration: Double, language: String) -> Int? {
        if captions == nil { startCaptions(spoken: language, lines: []) }
        guard let shown = captions?.language, let lines = captions?.tracks[shown],
              // Frase sem palavra que aparece (cortada pelo texto ou pelos silêncios) some da faixa e não ocupa lugar.
              let block = Self.newBlock(at: t, occupied: lines.filter { $0.source != .system && $0.kept(in: keep).words?.isEmpty != true }
                                            .map { TimeRange(start: $0.start, end: $0.end) },
                                        length: length, minimum: Self.minCaption, limit: duration) else { return nil }
        let i = lines.firstIndex { $0.start > block.start } ?? lines.count
        captions?.tracks[shown]?.insert(Caption(start: block.start, end: block.end, text: ""), at: i)
        return i
    }

    /// A fonte da frase `i` do idioma mostrado: a da frase de mesmo índice no idioma falado, quando o mostrado está
    /// alinhado a ele (a tradução frase a frase). Um idioma com voz própria tem outro tempo e outra contagem.
    func captionSource(_ i: Int) -> Edits.Source? {
        guard let captions, let shown = captions.tracks[captions.language], let spoken = captions.tracks[captions.spoken],
              shown.count == spoken.count, spoken.indices.contains(i),
              captions.language == captions.spoken || !voiceLanguages.contains(captions.language) else { return nil }
        return spoken[i].source
    }

    /// Grava `sources` (uma por frase do idioma falado) no falado e nos idiomas alinhados a ele (mesmo número de
    /// frases), menos os de voz própria. Não faz nada se o número de frases já mudou.
    mutating func applyCaptionSources(_ sources: [Edits.Source?]) {
        guard let spoken = captions?.spoken, captions?.tracks[spoken]?.count == sources.count else { return }
        let own = voiceLanguages
        for language in captions?.tracks.keys.filter({ $0 == spoken || !own.contains($0) }) ?? []
        where captions?.tracks[language]?.count == sources.count {
            for i in sources.indices { captions?.tracks[language]?[i].source = sources[i] }
        }
    }

    /// Divide a frase `i` em duas no instante `t` (tempo da gravação), no idioma mostrado e nas traduções alinhadas, como
    /// apagar: cada metade fica com as palavras que começam do seu lado (o karaokê continua batendo com o texto); sem
    /// palavras, o texto se reparte na proporção do tempo. Falso com `t` a menos de `minCaption` de uma ponta.
    @discardableResult
    mutating func splitCaption(_ i: Int, at t: Double) -> Bool {
        guard captionSplittable(i, at: t) else { return false }
        for language in alignedCaptionLanguages {
            guard let line = captions?.tracks[language]?[safe: i] else { continue }
            let (left, right) = Self.split(line, at: t)
            captions?.tracks[language]?[i] = left
            captions?.tracks[language]?.insert(right, at: i + 1)
        }
        return true
    }

    /// Se a frase `i` se divide em `t`: dentro dela, com `minCaption` de cada lado.
    func captionSplittable(_ i: Int, at t: Double) -> Bool {
        guard let (line, _, _) = captionBounds(i, duration: .infinity) else { return false }
        return t - line.start >= Self.minCaption - 1e-9 && line.end - t >= Self.minCaption - 1e-9
    }

    private static func split(_ line: Caption, at t: Double) -> (Caption, Caption) {
        var left = line, right = line
        left.end = t
        right.start = t
        if let words = line.words, words.map(\.text).joined(separator: " ") == line.text, words.count > 1 {
            // Pelo menos uma palavra de cada lado: a frase não fica sem texto.
            let k = min(max(words.filter { $0.start < t }.count, 1), words.count - 1)
            left.words = words[..<k].map { Word(text: $0.text, start: $0.start, end: min($0.end, t)) }
            right.words = words[k...].map { Word(text: $0.text, start: max($0.start, t), end: $0.end) }
            left.text = left.words!.map(\.text).joined(separator: " ")
            right.text = right.words!.map(\.text).joined(separator: " ")
        } else {
            let tokens = line.text.split(whereSeparator: \.isWhitespace).map(String.init)
            let share = (t - line.start) / max(line.end - line.start, 1e-9)
            let k = tokens.count > 1 ? min(max(Int((Double(tokens.count) * share).rounded()), 1), tokens.count - 1) : tokens.count
            left.text = tokens[..<k].joined(separator: " ")
            right.text = tokens[k...].joined(separator: " ")
            (left.words, right.words) = (nil, nil)
        }
        return (left, right)
    }

    /// A frase com que a `i` se junta: a próxima da mesma fonte (as de fontes diferentes podem se sobrepor), nil sem ela.
    func captionJoinTarget(_ i: Int) -> Int? {
        guard let captions, let lines = captions.tracks[captions.language], lines.indices.contains(i) else { return nil }
        let system = lines[i].source == .system
        return lines.indices.first { $0 > i && (lines[$0].source == .system) == system }
    }

    /// Junta a frase `i` com a próxima da mesma fonte, no idioma mostrado e nas traduções alinhadas: o texto e as palavras
    /// emendados, do começo de uma ao fim da outra. Falso sem a próxima.
    @discardableResult
    mutating func joinCaption(_ i: Int) -> Bool {
        guard let j = captionJoinTarget(i) else { return false }
        for language in alignedCaptionLanguages {
            guard let a = captions?.tracks[language]?[safe: i], let b = captions?.tracks[language]?[safe: j] else { continue }
            var joined = a
            joined.end = b.end
            joined.text = [a.text, b.text].filter { !$0.isEmpty }.joined(separator: " ")
            joined.words = a.words.flatMap { first in b.words.map { first + $0 } }  // sem as palavras de uma, o karaokê estima
            captions?.tracks[language]?[i] = joined
            captions?.tracks[language]?.remove(at: j)
        }
        return true
    }

    /// Apaga a frase `i` do idioma mostrado e das traduções alinhadas.
    mutating func deleteCaption(_ i: Int) {
        guard captionBounds(i, duration: .infinity) != nil else { return }
        for language in alignedCaptionLanguages { captions?.tracks[language]?.remove(at: i) }
    }

    /// Limpar: sem frases e só o idioma falado, mantendo o visual (tamanho, cor, posição). Legenda que nunca foi gerada
    /// passa a existir vazia, para não ser gerada sozinha de novo ao abrir.
    mutating func clearCaptions() {
        guard let spoken = captions?.spoken else { return startCaptions(spoken: Transcriber.defaultLanguage, lines: []) }
        captions?.tracks = [spoken: []]
        captions?.language = spoken
    }
}
