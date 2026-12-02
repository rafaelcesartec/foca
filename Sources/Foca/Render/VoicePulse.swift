import Foundation
import Synchronization

/// O quanto a pessoa está falando em cada instante, de 0 a 1, para o orbe pulsar com a voz. Medido uma vez por arquivo do
/// microfone, no tempo da gravação; o orbe usa a mesma voz na ordem do vídeo editado (`edited`).
struct VoicePulse: Sendable {
    static let rate = 30.0  // medidas por segundo; o meio é interpolado
    /// O quanto o líquido do orbe anda por segundo calado; falando, anda até `calm + stir`.
    static let calm = 0.35, stir = 2.0

    /// O nível cru de cada medida, antes de amaciar: é dele que a voz é refeita na ordem do vídeo editado.
    let targets: [Float]
    let levels: [Float]
    /// Quanto o líquido já andou em cada medida: a voz acelera, o silêncio deixa devagar, sem nunca voltar.
    let travels: [Float]

    /// Onde fica a fala típica da gravação, de 0 a 1: o resto (até `shout` dB acima dela) é para a voz alta e o grito.
    static let speech: Float = 0.45, shout: Float = 18

    /// `rms`: o volume em janelas de `1 / rate` segundos, medido em decibéis como o ouvido ouve. O chão (o ruído da sala)
    /// vira 0, a fala típica da gravação vira `speech` e um grito (`shout` dB acima dela) vira 1: falar normal e berrar
    /// ficam bem diferentes. Sobe na hora e acalma devagar (uns 2 s), como água depois de uma batida: parar de falar
    /// e o líquido parar junto parecia artificial.
    init(rms: [Float]) {
        let decibels = rms.map { 20 * log10(max($0, 1e-6)) }
        let sorted = decibels.sorted()
        // O chão é o trecho mais quieto: quem fala quase sem pausa teria a própria voz num percentil maior.
        let floor = sorted.isEmpty ? 0 : sorted[Int(Double(sorted.count - 1) * 0.05)]
        let gate = floor + 6  // abaixo disso é a sala, não a voz
        let voiced = sorted.filter { $0 > gate }
        let typical = voiced.isEmpty ? gate : voiced[voiced.count / 2]
        self.init(targets: typical - gate > 1 ? decibels.map { db in
            db <= gate ? 0
                : db <= typical ? (db - gate) / (typical - gate) * Self.speech
                : min(Self.speech + (db - typical) / Self.shout * (1 - Self.speech), 1)
        } : rms.map { _ in 0 })
    }

    /// `targets`: o nível cru de cada medida. Amacia (sobe na hora, acalma devagar) e soma o quanto o líquido andou.
    init(targets: [Float]) {
        self.targets = targets
        var level: Float = 0
        levels = targets.map { target in
            level += (target - level) * (target > level ? 0.6 : 0.035)
            return level
        }
        var travel: Float = 0
        travels = levels.map { level in
            defer { travel += Float((Self.calm + Self.stir * Double(level)) / Self.rate) }
            return travel
        }
    }

    /// A mesma voz na ordem do vídeo editado (`keep`: os trechos como tocam, cada um na velocidade dele), com o tempo
    /// contado no vídeo editado. O orbe só ouve o som: num corte o líquido não pula nem para de repente, acalma devagar,
    /// como faria ouvindo o vídeo pronto.
    func edited(_ keep: [TimeRange]) -> VoicePulse {
        var edited: [Float] = [], at = 0.0  // `at`: onde o trecho começa no vídeo editado
        for clip in keep {
            var k = Int((at * Self.rate).rounded(.up))
            while Double(k) / Self.rate < at + clip.editedDuration {
                let i = Int((clip.start + (Double(k) / Self.rate - at) * clip.speed) * Self.rate)
                edited.append(targets.indices.contains(i) ? targets[i] : 0)
                k += 1
            }
            at += clip.editedDuration
        }
        return VoicePulse(targets: edited)
    }

    /// Quanto o líquido do orbe já andou em `t`; sem voz medida, anda no ritmo calado.
    static func travel(_ voice: VoicePulse?, at t: Double) -> Double {
        guard let voice, voice.travels.count > 1, let last = voice.travels.last else { return calm * t }
        let end = Double(voice.travels.count - 1) / rate
        guard t < end else { return Double(last) + calm * (t - end) }
        return voice.sample(voice.travels, at: t)
    }

    /// O nível em `t` (segundos da gravação ou, na voz de `edited`, do vídeo editado); fora do arquivo, 0.
    func level(at t: Double) -> Double {
        Int(max(0, t) * Self.rate) + 1 < levels.count ? sample(levels, at: t) : 0
    }

    private func sample(_ values: [Float], at t: Double) -> Double {
        let position = max(0, t) * Self.rate
        let i = min(Int(position), values.count - 2)
        let f = Float(position - Double(i))
        return Double(values[i] + (values[i + 1] - values[i]) * f)
    }

    /// Uma leitura por arquivo (e data): o editor e a exportação pedem a mesma voz e esperam a mesma leitura.
    private static let loads = Mutex<[String: Task<VoicePulse?, Never>]>([:])

    /// A voz de `url`; nil se o arquivo não dá para ler (o orbe fica no ritmo calado).
    static func load(_ url: URL) async -> VoicePulse? {
        let date = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let key = "\(url.path)|\(date)"
        let task = loads.withLock { cache in
            if let known = cache[key] { return known }
            if cache.count >= 8 { cache = [:] }  // abas de várias gravações: não cresce sem fim
            let task = Task.detached(priority: .utility) {
                (try? await AudioLevels.rms(of: url, window: 1 / rate)).map(VoicePulse.init(rms:))
            }
            cache[key] = task
            return task
        }
        return await task.value
    }
}
