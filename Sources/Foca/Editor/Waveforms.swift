import Foundation
import Observation

/// A forma da onda dos arquivos que a linha do tempo mostra, lida uma vez por arquivo.
@MainActor @Observable
final class Waveforms {
    static let shared = Waveforms()
    static let window = 0.05  // uma barra a cada 50 ms

    /// De 0 a 1 por janela (`normalized`); 0 é pausa.
    private(set) var levels: [URL: [Float]] = [:]
    @ObservationIgnored private var loading: Set<URL> = []

    /// `speech`: o arquivo é a voz, e a pausa é o que o corte de silêncios chama de silêncio.
    func load(_ url: URL, speech: Bool = false) async {
        guard levels[url] == nil, !loading.contains(url) else { return }
        loading.insert(url)
        defer { loading.remove(url) }
        guard let rms = try? await AudioLevels.rms(of: url, window: Self.window) else { return }
        levels[url] = Self.normalized(rms, floor: speech ? SilenceCuts.speechThreshold(rms) : nil)
    }

    /// Esquece as ondas lidas (o editor fechou): o próximo lê as dele.
    func clear() { levels = [:] }

    /// Menor altura da fala: a mais baixa ainda é relevo, e não se confunde com a linha da pausa.
    nonisolated static let minimumBody: Float = 0.15

    /// De 0 a 1, relativo ao 1% mais alto e não ao pico: uma tosse ou uma batida no microfone achatava a fala inteira.
    /// Com `floor` (a voz): em decibéis entre ele e o nível alto, para a fala baixa ter corpo, e até ele é pausa (0).
    /// Sem (a música): a raiz, que já mostra a parte baixa ao lado da alta.
    nonisolated static func normalized(_ rms: [Float], floor: Float? = nil) -> [Float] {
        let loud = max(rms.sorted().dropFirst(rms.count * 99 / 100).first ?? 0, 1e-4)
        guard let floor = floor.map({ max($0, 1e-6) }) else { return rms.map { min($0 / loud, 1).squareRoot() } }
        let range = log(max(loud / floor, 1.0001))
        return rms.map { $0 <= floor ? 0 : min(max(log($0 / floor) / range, minimumBody), 1) }
    }
}
