import AVFoundation
import Observation
import SwiftUI

struct FilmstripID: Equatable {
    let url: URL
    let timeline: Timeline
    let shown: Bool  // ligar as miniaturas carrega o que faltou enquanto estavam escondidas
}

/// Miniaturas de um vídeo ao longo do tempo editado, geradas fora da thread principal.
@MainActor @Observable
final class Filmstrip {
    private(set) var images: [Int: CGImage] = [:]
    private(set) var step = 0.0    // segundos entre miniaturas
    private(set) var count = 0
    private(set) var aspect = 0.0  // largura / altura dos quadros

    /// As miniaturas já geradas, pelo instante da gravação (em quartos de segundo): um corte muda o tempo editado, não
    /// o quadro da gravação, então quase todas servem de novo.
    @ObservationIgnored private var cache: [Int: CGImage] = [:]
    @ObservationIgnored private var cachedURL: URL?
    private static let cacheLimit = 600  // ~30 MB de miniaturas por tira

    // shortcut: número fixo de miniaturas por vídeo; com a linha do tempo muito ampliada elas se repetem.
    // Gerar por faixa visível se isso incomodar.
    func load(_ url: URL, timeline: Timeline, height: Double) async {
        let duration = timeline.duration
        guard duration > 0 else { return }
        if !images.isEmpty {
            // Durante o arrasto de uma borda, `timeline` muda a cada pixel: só gera quando parar.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
        }
        if cachedURL != url { (cache, cachedURL) = ([:], url) }
        let newCount = min(150, max(1, Int(duration / 0.5)))
        let newStep = duration / Double(newCount)
        let times = (0..<newCount).map { timeline.sourceTime((Double($0) + 0.5) * newStep) }
        // Do que já foi gerado, o quadro mais perto de cada miniatura (até meio passo ou meio segundo dele).
        let reach = Int((min(newStep / 2, 0.5) * 4).rounded(.down))
        var ready: [Int: CGImage] = [:], missing: [(index: Int, time: Double)] = []
        for (i, t) in times.enumerated() {
            let key = Self.key(t)
            if let found = (0...reach).lazy.flatMap({ [key - $0, key + $0] }).compactMap({ self.cache[$0] }).first {
                ready[i] = found
            } else {
                missing.append((i, t))
            }
        }
        // Tudo de uma vez: os novos índices não se misturam com os velhos (que eram de outros quadros); onde falta, o
        // velho fica até o novo chegar, para a faixa não piscar.
        func publish(_ found: [Int: CGImage]) {
            step = newStep
            count = newCount
            if aspect == 0, let any = found.values.first { aspect = Double(any.width) / Double(max(any.height, 1)) }
            images = images.filter { $0.key < newCount }.merging(found) { _, new in new }
        }
        if !ready.isEmpty { publish(ready) }
        guard !missing.isEmpty else { return }
        var batch: [Int: CGImage] = [:]
        for await (index, time, image) in Self.generate(url, missing: missing, step: newStep, height: height) {
            guard !Task.isCancelled else { return }
            if cache.count >= Self.cacheLimit { cache = [:] }
            cache[Self.key(time)] = image
            batch[index] = image
            // Em lotes: cada imagem publicada sozinha redesenhava a faixa, até 150 vezes por corte.
            if batch.count >= 15 { publish(batch); batch = [:] }
        }
        if !Task.isCancelled, !batch.isEmpty { publish(batch) }
    }

    /// Solta as miniaturas (a linha do tempo saiu da tela): o SwiftUI ainda segura a tira um tempo depois de o editor fechar.
    func release() { (images, cache, cachedURL) = ([:], [:], nil) }

    private static func key(_ time: Double) -> Int { Int((time * 4).rounded()) }

    /// Gera as miniaturas que faltam; devolve cada uma com o instante da gravação que ela mostra.
    private nonisolated static func generate(_ url: URL, missing: [(index: Int, time: Double)], step: Double,
                                             height: Double) -> AsyncStream<(Int, Double, CGImage)> {
        AsyncStream { continuation in
            let task = Task.detached(priority: .utility) {
                let asset = AVURLAsset(url: url)
                guard let assetDuration = try? await asset.load(.duration).seconds, assetDuration > 0 else {
                    continuation.finish()
                    return
                }
                let generator = AVAssetImageGenerator(asset: asset)
                generator.maximumSize = CGSize(width: height * 8, height: height * 2)  // Retina
                generator.appliesPreferredTrackTransform = true
                let tolerance = CMTime(seconds: min(step / 2, 0.5), preferredTimescale: 600)
                generator.requestedTimeToleranceBefore = tolerance
                generator.requestedTimeToleranceAfter = tolerance
                // Câmera pode terminar um pouco antes da tela: limita ao fim real do arquivo.
                let limit = max(0, assetDuration - 0.05)
                var slots: [Int64: [Int]] = [:]
                for (i, t) in missing {
                    slots[CMTime(seconds: min(t, limit), preferredTimescale: 600).value, default: []].append(i)
                }
                let times = slots.keys.sorted().map { CMTime(value: $0, timescale: 600) }
                for await result in generator.images(for: times) {
                    if Task.isCancelled { break }
                    guard let image = try? result.image else { continue }
                    let key = CMTimeConvertScale(result.requestedTime, timescale: 600, method: .default).value
                    for i in slots[key] ?? [] {
                        continuation.yield((i, Double(key) / 600, image))
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

struct FilmstripRow: View {
    let filmstrip: Filmstrip
    let pps: Double
    let visible: CGRect
    var x = 0.0
    let width: Double

    var body: some View {
        let span = visibleSpan(x: x, width: width, visible: visible)
        let images = filmstrip.images
        let step = filmstrip.step
        let count = filmstrip.count
        let aspect = filmstrip.aspect
        Canvas { context, size in
            guard pps > 0, step > 0, count > 0, aspect > 0, size.width > 0 else { return }
            let tile = size.height * aspect
            let origin = x + span.lowerBound
            context.clip(to: Path(CGRect(origin: .zero, size: size)))
            var gx = (origin / tile).rounded(.down) * tile
            while gx < origin + size.width {
                let sampleX = min(max(gx + tile / 2, x), x + max(width - 1e-6, 0))
                let index = Self.frameIndex(at: sampleX / pps, step: step, count: count)
                if let image = images[index] ?? images[index - 1] {
                    context.draw(Image(decorative: image, scale: 1),
                                 in: CGRect(x: gx - origin, y: 0, width: tile, height: size.height))
                }
                gx += tile
            }
        }
        .drawn(in: span)
        .allowsHitTesting(false)
        .background(Color.black.opacity(0.25))
    }

    static func frameIndex(at editedTime: Double, step: Double, count: Int) -> Int {
        min(max(Int(editedTime / step), 0), count - 1)
    }
}
