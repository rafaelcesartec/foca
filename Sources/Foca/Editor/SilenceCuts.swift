import AVFoundation
import CoreGraphics

/// Corte de silêncios: o vídeo é medido em janelas de `step` segundos e uma janela só é cortada se nela não há
/// fala, nem ação (clique, tecla, digitação, mouse andando), nem a tela mudando (vídeo tocando, rolagem). Assim
/// um silêncio em que a pessoa está mostrando algo fica.
enum SilenceCuts {
    static let step = 0.1
    /// Quanto antes e depois de cada passo do mouse a janela conta como mexendo.
    static let moveMargin = 0.2

    /// Trechos a cortar: sequências de janelas paradas de pelo menos `minimum` segundos, menos `padding` em cada
    /// ponta, para o corte não ficar seco.
    static func ranges(busy: [Bool], minimum: Double, padding: Double = 0.2) -> [TimeRange] {
        var cuts: [TimeRange] = []
        var i = 0
        while i < busy.count {
            guard !busy[i] else { i += 1; continue }
            var j = i
            while j < busy.count, !busy[j] { j += 1 }
            let start = Double(i) * step, end = Double(j) * step
            if end - start >= minimum {
                // No começo e no fim do vídeo não precisa de folga: não há fala para respirar.
                cuts.append(TimeRange(start: i == 0 ? start : start + padding, end: j == busy.count ? end : end - padding))
            }
            i = j
        }
        return cuts.filter { $0.duration > 0 }
    }

    /// Janelas com fala, pelo volume (RMS) de cada uma. O limite acompanha o ruído de fundo da gravação, e uma
    /// pausa curta dentro da fala (até 0,3 s) conta como fala.
    static func speech(_ rms: [Float]) -> [Bool] {
        guard !rms.isEmpty else { return [] }
        let threshold = speechThreshold(rms)
        return fillGaps(rms.map { $0 > threshold }, upTo: 3)
    }

    /// O volume acima do qual há fala: três vezes o ruído (o 20º percentil das janelas). A onda da voz usa o mesmo.
    nonisolated static func speechThreshold(_ rms: [Float]) -> Float {
        guard !rms.isEmpty else { return 0.006 }
        return max(rms.sorted()[rms.count / 5] * 3, 0.006)
    }

    /// Janelas com ação da pessoa: cliques, teclas e o cursor de texto (meio segundo em volta de cada um) e o
    /// mouse andando de verdade (mais de 1% da tela numa janela), não o tremor da mão.
    static func activity(_ events: [InputEvent], windows: Int) -> [Bool] {
        var busy = [Bool](repeating: false, count: windows)
        func mark(_ t: Double, around: Double) {
            let lo = max(0, Int(((t - around) / step).rounded(.down))), hi = min(windows - 1, Int(((t + around) / step).rounded(.up)))
            if lo <= hi { for k in lo...hi { busy[k] = true } }
        }
        var last: InputEvent?
        for event in events.sorted(by: { $0.t < $1.t }) {
            switch event.kind {
            case .down, .up, .key, .caret: mark(event.t, around: 0.5)
            case .move:
                if let last, hypot(event.x - last.x, event.y - last.y) > 0.01, event.t - last.t < step * 2 { mark(event.t, around: moveMargin) }
                last = event
            case .cursor: break
            }
        }
        return busy
    }

    /// Janelas em que a tela mudou: `differences[i]` é a diferença média entre a miniatura `i` e a seguinte,
    /// tiradas a cada `interval` segundos.
    static func changes(_ differences: [Float], interval: Double, windows: Int, threshold: Float = 0.01) -> [Bool] {
        var busy = [Bool](repeating: false, count: windows)
        for (i, difference) in differences.enumerated() where difference > threshold {
            let lo = Int(Double(i) * interval / step), hi = min(windows - 1, Int((Double(i + 1) * interval / step).rounded(.up)))
            if lo <= hi { for k in lo...hi { busy[k] = true } }
        }
        return busy
    }

    /// Os poupados guardam um instante da gravação, não o silêncio: mudar a pausa mínima ou a chave refaz os silêncios, e o
    /// que ainda contém o instante continua poupado.
    static func unspared(_ cuts: [TimeRange], spared: [Double]) -> [TimeRange] {
        cuts.filter { cut in !spared.contains(where: cut.contains) }
    }

    /// Clicar num silêncio: poupado, volta ao corte (saem os instantes dentro dele); senão fica poupado pelo meio dele.
    static func toggling(_ cut: TimeRange, in spared: [Double]) -> [Double] {
        spared.contains(where: cut.contains) ? spared.filter { !cut.contains($0) } : spared + [(cut.start + cut.end) / 2]
    }

    private static func fillGaps(_ flags: [Bool], upTo gap: Int) -> [Bool] {
        var result = flags
        var lastTrue: Int?
        for (i, flag) in flags.enumerated() where flag {
            if let lastTrue, i - lastTrue - 1 <= gap { for k in lastTrue..<i { result[k] = true } }
            lastTrue = i
        }
        return result
    }

    // MARK: Medição (lê os arquivos da gravação)

    /// O que a medição acha em cada janela de `step` segundos. Não depende da pausa mínima nem da chave "Manter quando eu
    /// mexo na tela": mede-se uma vez, e o painel conta os silêncios na hora enquanto a pessoa ajusta.
    struct Measure: Equatable, Sendable {
        var speech: [Bool]
        var activity: [Bool]  // ação ou tela mudando; vazio quando não se olhou a tela (gravação só da câmera)

        /// Os trechos a cortar com esta pausa mínima.
        func cuts(minimum: Double, keepActivity: Bool) -> [TimeRange] {
            let busy = keepActivity && !activity.isEmpty ? zip(speech, activity).map { $0 || $1 } : speech
            return SilenceCuts.ranges(busy: busy, minimum: minimum)
        }
    }

    /// Mede fala, ação e mudanças na tela (a tela só com `watchingScreen`, a parte demorada). `progress` recebe de 0 a 1,
    /// de qualquer thread; cancelar a Task para a medição.
    @concurrent
    static func measure(_ project: Project, info: RecordingInfo, events: [InputEvent], watchingScreen: Bool = true,
                        progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> Measure {
        let windows = Int((info.duration / step).rounded(.up))
        guard windows > 0 else { return Measure(speech: [], activity: []) }
        // Sem eventos de mouse (gravação só da câmera), o "screen.mov" é o rosto: mexer nele não é mostrar algo.
        let watchScreen = watchingScreen && !events.isEmpty
        // shortcut: o áudio conta como um bloco só (0 a 20%); se demorar em gravações longas, medir dentro de AudioLevels.
        var talking = try await speech(volume(project, info: info, windows: windows))
        progress(watchScreen ? 0.2 : 1)
        talking = Array((talking + [Bool](repeating: false, count: max(0, windows - talking.count))).prefix(windows))
        guard watchScreen else { return Measure(speech: talking, activity: []) }
        let actions = activity(events, windows: windows)
        let screen = changes(try await screenDifferences(project, duration: info.duration, interval: 0.25) { progress(0.2 + 0.8 * $0) },
                             interval: 0.25, windows: windows)
        return Measure(speech: talking, activity: (0..<windows).map { actions[$0] || screen[$0] })
    }

    /// Mede e devolve os trechos a cortar de uma vez: o caminho do comando `foca`.
    static func analyze(_ project: Project, info: RecordingInfo, events: [InputEvent], minimum: Double,
                        keepActivity: Bool, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> [TimeRange] {
        try await measure(project, info: info, events: events, watchingScreen: keepActivity, progress: progress)
            .cuts(minimum: minimum, keepActivity: keepActivity)
    }

    /// RMS de cada janela, do microfone (o sem ruído, se já feito) ou, sem ele, do áudio do sistema. Sem áudio, tudo é silêncio.
    private static func volume(_ project: Project, info: RecordingInfo, windows: Int) async throws -> [Float] {
        guard info.hasMicrophone || info.hasSystemAudio else { return [Float](repeating: 0, count: windows) }
        let rms = try await AudioLevels.rms(of: info.hasMicrophone ? project.microphone(denoised: true) : project.screenURL, window: step)
        return (0..<windows).map { $0 < rms.count ? rms[$0] : 0 }
    }

    /// Diferença média de brilho entre miniaturas seguidas da tela, a cada `interval` segundos.
    static func screenDifferences(_ project: Project, duration: Double, interval: Double,
                                          progress: (Double) -> Void) async throws -> [Float] {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: project.screenURL))
        generator.maximumSize = CGSize(width: 64, height: 64)
        generator.requestedTimeToleranceBefore = CMTime(seconds: interval / 2, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: interval / 2, preferredTimescale: 600)
        let times = stride(from: 0, to: duration, by: interval).map { CMTime(seconds: $0, preferredTimescale: 600) }
        var thumbnails: [[UInt8]] = []
        for await result in generator.images(for: times) {
            try Task.checkCancellation()
            progress(Double(thumbnails.count + 1) / Double(max(times.count, 1)))
            guard let image = try? result.image else { thumbnails.append([]); continue }
            thumbnails.append(gray(image))
        }
        return zip(thumbnails, thumbnails.dropFirst()).map { a, b in
            guard a.count == b.count, !a.isEmpty else { return 0 }
            return Float(zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / Float(a.count) / 255
        }
    }

    private static func gray(_ image: CGImage) -> [UInt8] {
        let w = 32, h = 20
        var pixels = [UInt8](repeating: 0, count: w * h)
        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return pixels
    }
}

extension Edits {
    /// Deixa só o que está dentro de `ranges` (tempos da gravação, sem se sobrepor), tocando na ordem deles: um pode
    /// vir antes de outro anterior na gravação. Os cortes que já existem dentro de cada um continuam; os áudios trazidos
    /// vão junto com o conteúdo. Se nada sobrasse, fica exatamente `ranges`.
    mutating func keepOnly(_ ranges: [TimeRange]) {
        let sorted = ranges.sorted { $0.start < $1.start }
        let inside = keepParts { _, piece in
            sorted.compactMap { range in
                let overlap = TimeRange(start: max(piece.start, range.start), end: min(piece.end, range.end))
                return overlap.duration >= Self.minClip ? overlap : nil
            }
        }
        guard inside else { keep = ranges; return }
        // Cada trecho que sobrou cabe num intervalo só: vai na ordem dos intervalos e, dentro de um, na de antes.
        let group = keep.map { clip in ranges.firstIndex { $0.start <= clip.start && clip.end <= $0.end } ?? 0 }
        reorderClips(keep.indices.sorted { (group[$0], $0) < (group[$1], $1) })
    }

    /// O que cortar `cuts` tiraria agora: quantos pegam em algo mantido e quantos segundos o vídeo perde.
    func silencePreview(_ cuts: [TimeRange]) -> (count: Int, saved: Double) {
        var after = self
        after.cut(cuts)
        return (cutsTouchingKeep(cuts), Timeline(keep: keep).duration - Timeline(keep: after.keep).duration)
    }

    /// Os silêncios de `cuts` (tempos da gravação) que pegam em algo mantido, com onde aparecem no vídeo editado; um
    /// silêncio fica (`spared`) quando contém um dos instantes que a pessoa poupou (`SilenceCuts.toggling`).
    func silenceMarks(_ cuts: [TimeRange], spared: [Double]) -> [(cut: TimeRange, pieces: [TimeRange], spared: Bool)] {
        cuts.compactMap { cut in
            let pieces = editedPieces(of: cut)
            return pieces.isEmpty ? nil : (cut, pieces, spared.contains(where: cut.contains))
        }
    }

    /// Quantos de `cuts` tiram algo dos trechos mantidos.
    func cutsTouchingKeep(_ cuts: [TimeRange]) -> Int {
        cuts.count { c in keep.contains { $0.start < c.end && c.start < $0.end } }
    }

    /// Tira `cuts` (tempos da gravação) dos trechos mantidos, de onde eles aparecerem. O que sobrar menor que `minClip`
    /// some. Falso, sem mudar nada, se não sobraria trecho nenhum.
    @discardableResult
    mutating func cut(_ cuts: [TimeRange]) -> Bool {
        keepParts { _, range in
            var pieces = [range]
            for cut in cuts {
                pieces = pieces.flatMap { piece -> [TimeRange] in
                    guard cut.start < piece.end, piece.start < cut.end else { return [piece] }
                    return [TimeRange(start: piece.start, end: cut.start), TimeRange(start: cut.end, end: piece.end)]
                        .filter { $0.duration >= Self.minClip }
                }
            }
            return pieces
        }
    }
}
