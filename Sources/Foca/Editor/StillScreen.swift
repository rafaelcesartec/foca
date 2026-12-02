import Foundation

/// Onde a tela ficou parada, para a câmera automática (`Edits.autoCamera`): sem clique, tecla, mouse andando, imagem
/// mudando nem som da tela por pelo menos `Edits.autoCameraAfter` segundos. O microfone não conta: falar para a câmera
/// é justamente quando ela deve aparecer. O mouse fora da área gravada (noutro monitor, fora da janela) também não
/// conta: quem foi conferir algo na outra tela não está mostrando nada no vídeo.
enum StillScreen {
    /// Trechos parados: janelas sem nada acontecendo de pelo menos `Edits.autoCameraAfter` segundos, menos a folga em
    /// cada ponta. Uma mexida mais curta que `Edits.autoCameraBump` sem nada em `deliberate` (clique, tecla, cursor de
    /// texto) nem som conta como parada: senão a tela piscava no meio da câmera.
    static func ranges(actions: [Bool], screen: [Bool], sound: [Bool] = [], deliberate: [Bool] = []) -> [TimeRange] {
        func flag(_ flags: [Bool], _ i: Int) -> Bool { flags.indices.contains(i) && flags[i] }
        var busy = actions.indices.map { actions[$0] || screen[$0] || flag(sound, $0) }
        var i = 0
        while i < busy.count {
            guard busy[i] else { i += 1; continue }
            var j = i
            while j < busy.count, busy[j] { j += 1 }
            let firm = (i..<j).contains { flag(deliberate, $0) || flag(sound, $0) }
            // A mexida conta sem a folga que `activity` põe em volta do mouse andando, e sem a janela do arredondamento.
            let moving = Double(j - i - 1) * SilenceCuts.step - 2 * SilenceCuts.moveMargin
            if moving < Edits.autoCameraBump, !firm { for k in i..<j { busy[k] = false } }
            i = j
        }
        return SilenceCuts.ranges(busy: busy, minimum: Edits.autoCameraAfter, padding: Edits.autoCameraPadding)
    }

    /// Janelas com a pessoa mexendo dentro da área gravada: clique, tecla, cursor de texto e mouse andando lá fora não
    /// contam (numa tecla, `x`/`y` é onde o mouse está).
    static func actions(_ events: [InputEvent], windows: Int) -> [Bool] {
        SilenceCuts.activity(events.filter(\.isInside), windows: windows)
    }

    /// As janelas de `actions` que a pessoa fez de propósito: clique, tecla e cursor de texto, sem o mouse andando.
    static func deliberate(_ events: [InputEvent], windows: Int) -> [Bool] {
        SilenceCuts.activity(events.filter { $0.isInside && $0.kind != .move }, windows: windows)
    }

    /// Janelas com som da tela: qualquer coisa acima do silêncio digital, sem o limite que acompanha o ruído (uma
    /// música de fundo constante é som tocando).
    static func sound(_ rms: [Float]) -> [Bool] { rms.map { $0 > 0.006 } }

    /// Os trechos parados de `still.json`; sem ele, mede e grava. A medição lê os quadros (lenta): roda uma vez.
    @concurrent
    static func load(_ project: Project, info: RecordingInfo, events: [InputEvent],
                     progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> [TimeRange] {
        if let cached = project.loadStill() { return cached }  // de uma versão anterior da regra, dá nil e mede de novo
        let ranges = try await analyze(project, info: info, events: events, progress: progress)
        try JSONEncoder.foca.encode(StillCache(ranges: ranges)).write(to: project.stillURL, options: .atomic)
        return ranges
    }

    /// Mede a ação da pessoa, a tela mudando e o som da tela e devolve os trechos parados (segundos da gravação).
    /// `progress` recebe de 0 a 1, de qualquer thread; cancelar a Task para a medição.
    @concurrent
    static func analyze(_ project: Project, info: RecordingInfo, events: [InputEvent],
                        progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> [TimeRange] {
        guard info.hasCamera else { throw FocaError.message(String(localized: "Esta gravação não tem câmera: não há para onde trocar quando a tela parar.")) }
        // Sem o mouse não há como saber se a pessoa está mostrando algo: tudo pareceria parado.
        guard events.contains(where: { $0.kind == .move }) else {
            throw FocaError.message(String(localized: "Esta gravação não tem eventos de mouse; não dá para saber quando a tela ficou parada."))
        }
        let windows = Int((info.duration / SilenceCuts.step).rounded(.up))
        guard windows > 0 else { return [] }
        // shortcut: o som conta como um bloco só (0 a 10%); medir dentro de AudioLevels se demorar em gravações longas.
        let sound = info.hasSystemAudio ? Self.sound(try await AudioLevels.rms(of: project.screenURL, window: SilenceCuts.step)) : []
        progress(0.1)
        let differences = try await SilenceCuts.screenDifferences(project, duration: info.duration, interval: 0.25) {
            progress(0.1 + 0.9 * $0)
        }
        return ranges(actions: actions(events, windows: windows),
                      screen: SilenceCuts.changes(differences, interval: 0.25, windows: windows), sound: sound,
                      deliberate: deliberate(events, windows: windows))
    }
}
