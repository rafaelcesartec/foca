import Foundation

// MARK: Áudios importados

/// Músicas e efeitos, por cima do som. Os tempos são do vídeo editado: cortar, apagar, aparar e duplicar trechos
/// empurram o que vem depois (`rippleMedia`); reordenar não.
// Os apresentadores usam os mesmos clipes, com imagem e voz ligadas no tempo editado.
enum MediaKind: Sendable {
    case audio

    var clips: WritableKeyPath<Edits, [MediaClip]> { \.sounds }
}

extension Edits {
    /// Põe `file` (com `fileLength` segundos) a partir de `t`, até o fim dele ou do vídeo, na faixa `lane` ou, se ela
    /// está ocupada ali (ou sem faixa), na primeira livre a partir dela; nunca cai numa faixa de voz dublada (de um
    /// projeto que veio de outra versão do Foca). Devolve o índice.
    @discardableResult
    mutating func addMedia(_ kind: MediaKind, file: String, fileLength: Double, at t: Double, videoDuration: Double,
                           lane: Int? = nil) -> Int {
        let start = min(max(0, t), max(0, videoDuration - Self.minClip))
        let length = max(Self.minClip, min(fileLength, videoDuration - start))
        self[keyPath: kind.clips].append(MediaClip(file: file, start: start, length: length,
                                                   lane: freeLane(kind, TimeRange(start: start, end: start + length), from: lane ?? 0)))
        return self[keyPath: kind.clips].count - 1
    }

    /// A primeira faixa, a partir de `first`, sem nada tocando em `range` e só com música e efeito (sem voz dublada);
    /// uma faixa sem clipes serve.
    func freeLane(_ kind: MediaKind, _ range: TimeRange, from first: Int = 0, presenter: Bool = false) -> Int {
        let clips = self[keyPath: kind.clips]
        var lane = first
        while !clips.allSatisfy({ $0.lane != lane || ($0.language == nil && ($0.presenter != nil) == presenter && !($0.start < range.end && range.start < $0.start + $0.length)) }) {
            lane += 1
        }
        return lane
    }

    /// Troca o arquivo do clipe `i` sem tirar do lugar: mesmo começo, faixa, volume e fades. Se tocava o arquivo inteiro (ou até o fim do vídeo), passa a tocar o novo inteiro; aparado,
    /// continua aparado, dentro do novo.
    mutating func replaceMedia(_ kind: MediaKind, _ i: Int, file: String, fileLength: Double, oldFileLength: Double,
                               videoDuration: Double) {
        guard self[keyPath: kind.clips].indices.contains(i) else { return }
        var clip = self[keyPath: kind.clips][i]
        let whole = clip.offset < 0.01 && (abs(clip.length - oldFileLength) < 0.05 || clip.start + clip.length >= videoDuration - 0.05)
        clip.file = file
        if whole {
            clip.offset = 0
            clip.length = max(Self.minClip, min(fileLength, videoDuration - clip.start))
        } else {
            clip.offset = min(clip.offset, max(0, fileLength - Self.minClip))
            clip.length = max(Self.minClip, min(clip.length, fileLength - clip.offset, videoDuration - clip.start))
        }
        self[keyPath: kind.clips][i] = clip
    }

    /// As faixas de música e efeito (as de voz dublada, de um projeto de outra versão, não aparecem nem misturam com elas).
    var soundLanes: [Int] { Set(sounds.filter { $0.language == nil }.map(\.lane)).sorted() }

    /// Uma faixa nova, abaixo das que existem.
    func newLane(_ kind: MediaKind) -> Int { (self[keyPath: kind.clips].map(\.lane).max() ?? -1) + 1 }

    /// Depois de cortes, aparos e reordenar: os áudios que ficariam no fim do vídeo ou depois dele voltam
    /// para onde dá para ver e clicar (o mesmo limite de `moveMedia`), e o que passou a encavalar com um clipe de índice
    /// menor da mesma faixa desce para a próxima faixa livre a partir da dela (não muda quem fica por cima).
    /// Fica fora de `rippleMedia`, que roda uma vez por pedaço tirado.
    mutating func settleMedia() {
        let last = max(0, Timeline(keep: keep).duration - Self.minClip)
        var clips = sounds
        for i in clips.indices {
            clips[i].start = min(clips[i].start, last)
            let c = clips[i]
            let busy = { (lane: Int) in clips[..<i].contains {
                $0.lane == lane && (($0.presenter == nil) != (c.presenter == nil) || $0.start < c.span.end && c.start < $0.span.end)
            } }
            while busy(clips[i].lane) { clips[i].lane += 1 }
        }
        sounds = clips
    }

    /// Os limites de um clipe na faixa dele: o fim do vizinho de antes e o começo do vizinho de depois (`.infinity` sem
    /// vizinho). Só conta quem está de um lado ou do outro: quem já encavala (edits.json antigo, ripple) não trava.
    private func mediaBounds(_ kind: MediaKind, _ i: Int) -> (lo: Double, hi: Double) {
        let clips = self[keyPath: kind.clips], clip = clips[i]
        let others = clips.indices.filter { $0 != i && clips[$0].lane == clip.lane }.map { clips[$0] }
        return (others.filter { $0.start + $0.length <= clip.start + 1e-9 }.map { $0.start + $0.length }.max() ?? 0,
                others.filter { $0.start >= clip.start + clip.length - 1e-9 }.map(\.start).min() ?? .infinity)
    }

    /// Move o clipe `i` sem sair do vídeo; para ao encostar no vizinho da faixa, sem pular por cima.
    mutating func moveMedia(_ kind: MediaKind, _ i: Int, toStart start: Double, videoDuration: Double) {
        guard self[keyPath: kind.clips].indices.contains(i) else { return }
        let b = mediaBounds(kind, i), length = self[keyPath: kind.clips][i].length
        self[keyPath: kind.clips][i].start = max(0, b.lo, min(start, b.hi - length, videoDuration - Self.minClip))
    }

    /// Arrastar um clipe da faixa `lane` `rows` faixas para baixo (negativo: para cima), na ordem em que aparecem, só entre
    /// as faixas de música. Passar da última vira uma faixa nova; não sobe além da primeira.
    /// `rows` volta limitado a isso.
    func lane(_ kind: MediaKind, from lane: Int, rows: Int) -> (lane: Int, rows: Int) {
        let lanes = soundLanes
        let at = lanes.firstIndex(of: lane) ?? 0, to = min(max(at + rows, 0), lanes.count)
        return (to < lanes.count ? lanes[to] : newLane(kind), to - at)
    }

    /// Leva o clipe `i` para a faixa `lane`, começando em `start` (dentro do vídeo), se ali não encavala com ninguém
    /// dela. Devolve se levou.
    @discardableResult
    mutating func moveMedia(_ kind: MediaKind, _ i: Int, toLane lane: Int, start: Double, videoDuration: Double) -> Bool {
        let clips = self[keyPath: kind.clips]
        guard clips.indices.contains(i) else { return false }
        guard !clips.contains(where: { $0.lane == lane && ($0.presenter == nil) != (clips[i].presenter == nil) }) else { return false }
        let s = min(max(0, start), max(0, videoDuration - Self.minClip)), end = s + clips[i].length
        guard !clips.indices.contains(where: { $0 != i && clips[$0].lane == lane && clips[$0].start < end && s < clips[$0].start + clips[$0].length })
        else { return false }
        self[keyPath: kind.clips][i].lane = lane
        self[keyPath: kind.clips][i].start = s
        return true
    }

    /// Apara pelo começo (`start`, sem passar do começo do arquivo) ou pelo fim (`end`, sem passar do fim dele nem do
    /// fim do vídeo).
    mutating func resizeMedia(_ kind: MediaKind, _ i: Int, start: Double? = nil, end: Double? = nil, fileLength: Double,
                              videoDuration: Double) {
        guard self[keyPath: kind.clips].indices.contains(i) else { return }
        var clip = self[keyPath: kind.clips][i]
        if let start, let end {  // as duas pontas: primeiro a que cresce, para uma não travar na outra
            for edge in end > clip.start + clip.length ? [false, true] : [true, false] {
                resizeMedia(kind, i, start: edge ? start : nil, end: edge ? nil : end, fileLength: fileLength,
                            videoDuration: videoDuration)
            }
            return
        }
        let clipEnd = clip.start + clip.length, b = mediaBounds(kind, i)
        if let start {
            let s = min(max(start, clip.start - clip.offset, b.lo), clipEnd - Self.minClip)
            clip.offset += s - clip.start
            clip.start = s
            clip.length = clipEnd - s
        }
        if let end {
            clip.length = max(min(end, clip.start + fileLength - clip.offset, videoDuration, b.hi), clip.start + Self.minClip) - clip.start
        }
        self[keyPath: kind.clips][i] = clip
    }

    /// Corta o clipe `i` em dois em `t` (tempo editado). O primeiro fica com o fade de entrada, o segundo com o de
    /// saída. Devolve o índice da segunda parte, ou nil se `t` está fora dele ou rente a uma ponta.
    @discardableResult
    mutating func splitMedia(_ kind: MediaKind, _ i: Int, at t: Double) -> Int? {
        guard self[keyPath: kind.clips].indices.contains(i) else { return nil }
        var first = self[keyPath: kind.clips][i]
        guard t - first.start >= Self.minClip, first.start + first.length - t >= Self.minClip else { return nil }
        var second = first
        first.length = t - first.start
        first.fadeOut = 0
        first.fadeIn = min(first.fadeIn, first.length)
        second.offset += t - second.start
        second.length -= t - second.start
        second.start = t
        second.fadeIn = 0
        second.fadeOut = min(second.fadeOut, second.length)
        self[keyPath: kind.clips][i] = first
        self[keyPath: kind.clips].insert(second, at: i + 1)
        return i + 1
    }

    /// Fade de entrada e/ou de saída do clipe `i`, que juntos não passam do tamanho dele.
    mutating func setFade(_ kind: MediaKind, _ i: Int, in fadeIn: Double? = nil, out fadeOut: Double? = nil) {
        guard self[keyPath: kind.clips].indices.contains(i) else { return }
        var clip = self[keyPath: kind.clips][i]
        // Com os dois, a entrada não esbarra na saída antiga, que vai ser trocada.
        if let fadeIn { clip.fadeIn = min(max(0, fadeIn), clip.length - (fadeOut == nil ? clip.fadeOut : 0)) }
        if let fadeOut { clip.fadeOut = min(max(0, fadeOut), clip.length - clip.fadeIn) }
        self[keyPath: kind.clips][i] = clip
    }

    /// Fade do som da gravação no começo e/ou no fim do vídeo editado.
    mutating func setRecordingFade(in fadeIn: Double? = nil, out fadeOut: Double? = nil) {
        let length = Timeline(keep: keep).duration
        if let fadeIn { audio.fadeIn = min(max(0, fadeIn), length - (fadeOut == nil ? audio.fadeOut : 0)) }
        if let fadeOut { audio.fadeOut = min(max(0, fadeOut), length - audio.fadeIn) }
    }

    mutating func deleteMedia(_ kind: MediaKind, _ i: Int) {
        guard self[keyPath: kind.clips].indices.contains(i) else { return }
        self[keyPath: kind.clips].remove(at: i)
    }
}
