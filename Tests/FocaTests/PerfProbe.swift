import AppKit
import AVFoundation
import SwiftUI
import Foundation
import Testing
@testable import Foca

// Sondas de desempenho do editor com uma gravação longa: imprimem milissegundos, não cobram nada. A gravação só é lida
// (a interface edita uma cópia temporária dos .json).
//   FOCA_PERF=~/Movies/Foca\ Dev/x.foca swift test -c release --filter "sondaDesempenho|sondaInterface"
// Com FOCA_PERF_LOOP=tick|marker|select|zoom|pinch|scroll|scrollstep|seek, a interface repete só essa ação por 12 s e põe o pid em $TMPDIR/foca-perf-<ação>.pid,
// para o `sample` mostrar onde o tempo vai. Rode uma sonda por vez: juntas, disputam o decodificador e a thread principal.

private let perfProject = ProcessInfo.processInfo.environment["FOCA_PERF"].map { URL(filePath: $0) }

private func ms(_ start: ContinuousClock.Instant) -> String {
    let d = ContinuousClock.now - start
    return String(format: "%.0f ms", Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
}

@MainActor
private func seekTimes(_ player: AVPlayer, _ times: [Double], label: String) async {
    var total: [Double] = []
    for t in times {
        let start = ContinuousClock.now
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { _ in c.resume() }
        }
        let d = ContinuousClock.now - start
        total.append(Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
    }
    let sorted = total.sorted()
    print("[perf] \(label): mediana \(Int(sorted[sorted.count / 2])) ms, pior \(Int(sorted.last!)) ms, média \(Int(total.reduce(0, +) / Double(total.count))) ms")
}

@MainActor
@Test(.enabled(if: perfProject != nil))
func sondaDesempenho() async throws {
    let project = Project(folder: try #require(perfProject))
    var start = ContinuousClock.now
    let info = try project.loadInfo()
    let events = try project.loadEvents()
    let edits = try project.loadEdits(info: info, events: events, style: nil)
    print("[perf] ler info/eventos/edições: \(ms(start)) — \(events.count) eventos, \(edits.keep.count) trechos, duração \(Int(info.duration)) s")

    start = .now
    let video = try await EditedVideo.make(project: project, info: info, events: events, edits: edits)
    print("[perf] EditedVideo.make: \(ms(start))")

    start = .now
    _ = RenderState(info: info, events: events, edits: edits, sprites: [:])
    print("[perf] RenderState (cada edição): \(ms(start))")

    let duration = Timeline(keep: edits.keep).duration
    var rng = SystemRandomNumberGenerator()
    let jumps = (0..<15).map { _ in Double.random(in: 0..<duration, using: &rng) }
    let scrub = (0..<30).map { 600 + Double($0) * 0.1 }
    let back = (0..<15).map { 900 - Double($0) * 0.2 }

    // Vídeo editado, como no editor.
    let item = video.playerItem()
    let output = AVPlayerItemVideoOutput(pixelBufferAttributes: nil)
    item.add(output)
    let player = AVPlayer(playerItem: item)
    while item.status != .readyToPlay { try await Task.sleep(for: .milliseconds(10)) }
    await seekTimes(player, jumps, label: "editor: pulos aleatórios")
    await seekTimes(player, scrub, label: "editor: arrasto para frente (0,1 s)")
    await seekTimes(player, back, label: "editor: arrasto para trás (0,2 s)")
    // Da tecla de espaço ao primeiro quadro andando, em pontos diferentes do vídeo; o player como o do editor, que não espera encher a memória.
    player.automaticallyWaitsToMinimizeStalling = false
    for primed in [false, true] {
        var starts: [Double] = []
        for t in jumps.prefix(8) {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { _ in c.resume() }
            }
            // Com o `preroll`, o player já deixa os primeiros quadros e o som prontos enquanto está parado.
            if primed { _ = await player.preroll(atRate: 1) }
            let from = player.currentTime().seconds, s = ContinuousClock.now
            player.rate = 1
            while player.currentTime().seconds < from + 1.0 / 60, ContinuousClock.now - s < .seconds(3) { try await Task.sleep(for: .milliseconds(1)) }
            let d = ContinuousClock.now - s
            starts.append(Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
            player.rate = 0
        }
        print("[perf] começar a tocar\(primed ? " (com preroll)" : ""): mediana \(Int(starts.sorted()[starts.count / 2])) ms, pior \(Int(starts.max()!)) ms")
    }
    // Com a busca de silêncios decodificando a tela ao mesmo tempo.
    let busy = Task.detached { _ = try? await SilenceCuts.screenDifferences(project, duration: info.duration, interval: 0.25) { _ in } }
    try await Task.sleep(for: .seconds(2))
    await seekTimes(player, jumps, label: "editor + busca de silêncios: pulos")
    await seekTimes(player, back, label: "editor + busca de silêncios: arrasto para trás")
    busy.cancel()

    // Só a tela crua: separa decodificar de montar o quadro.
    let raw = AVPlayerItem(asset: AVURLAsset(url: project.screenURL))
    raw.add(AVPlayerItemVideoOutput(pixelBufferAttributes: nil))
    let rawPlayer = AVPlayer(playerItem: raw)
    while raw.status != .readyToPlay { try await Task.sleep(for: .milliseconds(10)) }
    await seekTimes(rawPlayer, jumps.map { min($0, info.duration - 1) }, label: "tela crua: pulos aleatórios")
    await seekTimes(rawPlayer, scrub, label: "tela crua: arrasto para frente")
    await seekTimes(rawPlayer, back, label: "tela crua: arrasto para trás")
}

// Interface: o editor de verdade numa janela fora da tela; mede a thread principal em cada ação.
//   FOCA_PERF=… swift test -c release --filter sondaInterface
@MainActor
@Test(.enabled(if: perfProject != nil))
func sondaInterface() async throws {
    let source = try #require(perfProject)
    let temp = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).foca")
    try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temp) }
    for name in try FileManager.default.contentsOfDirectory(atPath: source.path(percentEncoded: false)) {
        let from = source.appending(path: name), to = temp.appending(path: name)
        if name.hasSuffix(".json") { try FileManager.default.copyItem(at: from, to: to) }
        else { try FileManager.default.createSymbolicLink(at: to, withDestinationURL: from) }
    }
    let model = EditorModel(project: Project(folder: temp))
    var start = ContinuousClock.now
    await model.load()
    print("[ui] load: \(ms(start))")
    let info = try #require(model.info)
    let size = CGSize(width: 1512, height: 945)
    let view = NSHostingView(rootView: EditorContent(model: model, info: info).frame(width: size.width, height: size.height))
    view.frame = CGRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = view
    start = .now
    view.layoutSubtreeIfNeeded(); view.display()
    print("[ui] primeiro desenho: \(ms(start))")
    try await Task.sleep(for: .seconds(4))
    view.layoutSubtreeIfNeeded(); view.display()

    // FOCA_PERF_SHOTS=<pasta>: grava a janela em PNG no ajuste e com zoom, para conferir o desenho depois de mexer nas faixas.
    if let folder = ProcessInfo.processInfo.environment["FOCA_PERF_SHOTS"] {
        func scrollViews(_ v: NSView) -> [NSScrollView] { ((v as? NSScrollView).map { [$0] } ?? []) + v.subviews.flatMap(scrollViews) }
        // Além do começo, um ponto no meio com trechos de meio segundo em fila: é onde os blocos se empilham.
        for (name, zoom, at) in [("ajuste", 1.0, 0.0), ("zoom8", 8.0, 0.0), ("zoom40", 40.0, 0.0), ("meio4", 4.0, 0.18), ("meio12", 12.0, 0.19)] {
            model.setTimelineZoom(zoom); model.seek(to: 2); model.selection = .clip(1)
            view.layoutSubtreeIfNeeded(); view.display()
            if at > 0, let scroll = scrollViews(view).max(by: { ($0.documentView?.frame.width ?? 0) < ($1.documentView?.frame.width ?? 0) }),
               let content = scroll.documentView?.frame.width {
                scroll.contentView.scroll(to: NSPoint(x: content * at, y: 0))
                scroll.reflectScrolledClipView(scroll.contentView)
                view.layoutSubtreeIfNeeded(); view.display()
            }
            try await Task.sleep(for: .seconds(2))
            view.layoutSubtreeIfNeeded(); view.display()
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])?.write(to: URL(filePath: folder).appending(path: "\(name).png"))
        }
        model.close()
        return
    }
    func measure(_ label: String, times: Int = 20, _ action: (Int) -> Void) {
        var all: [Double] = []
        for i in 0..<times {
            let s = ContinuousClock.now
            action(i)
            view.layoutSubtreeIfNeeded(); view.display()
            let d = ContinuousClock.now - s
            all.append(Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
        }
        let sorted = all.sorted()
        let worst = all.firstIndex(of: sorted.last!) ?? 0  // a 1ª vez costuma ser só o aquecimento; repetida no meio, é um tranco
        print("[ui] \(label): mediana \(String(format: "%.1f", sorted[sorted.count / 2])) ms, pior \(String(format: "%.1f", sorted.last!)) ms (na \(worst + 1)ª de \(times))")
    }
    let d = model.duration
    func count(_ v: NSView) -> (all: Int, marks: Int) {
        v.subviews.reduce((1, String(describing: type(of: v)).contains("MarkView") ? 1 : 0)) { r, s in let c = count(s); return (r.all + c.all, r.marks + c.marks) }
    }
    func layers(_ l: CALayer) -> Int { 1 + (l.sublayers ?? []).reduce(0) { $0 + layers($1) } }
    print("[ui] NSViews \(count(view)), camadas \(layers(view.layer!))")
    var kinds: [String: Int] = [:]
    func tally(_ v: NSView) { kinds[String(describing: type(of: v)).prefix(80).description, default: 0] += 1; v.subviews.forEach(tally) }
    tally(view)
    for (k, n) in kinds.sorted(by: { $0.value > $1.value }).prefix(8) { print("[ui]   \(n) \(k)") }
    // FOCA_PERF_LOOP=<ação>: repete só ela por 12 s, para o `sample` pegar onde o tempo vai.
    if let loop = ProcessInfo.processInfo.environment["FOCA_PERF_LOOP"] {
        try "\(ProcessInfo.processInfo.processIdentifier)".write(to: FileManager.default.temporaryDirectory.appending(path: "foca-perf-\(loop).pid"), atomically: true, encoding: .utf8)
        let end = ContinuousClock.now + .seconds(12)
        var i = 0
        // "scroll": com zoom 8, anda uma tela por passo, e cada passo troca a janela que as faixas desenham.
        func all(_ v: NSView) -> [NSScrollView] { ((v as? NSScrollView).map { [$0] } ?? []) + v.subviews.flatMap(all) }
        var timeline: NSScrollView?
        if loop.hasPrefix("scroll") {
            model.setTimelineZoom(8)
            view.layoutSubtreeIfNeeded(); view.display()
            timeline = all(view).max { ($0.documentView?.frame.width ?? 0) < ($1.documentView?.frame.width ?? 0) }
        }
        while ContinuousClock.now < end {
            switch loop {
            case "scroll", "scrollstep":  // "scrollstep": passos de 60 pt, como o trackpad
                if let timeline, let content = timeline.documentView?.frame.width {
                    let page = timeline.contentSize.width, step = loop == "scroll" ? page * 1.01 : 60
                    timeline.contentView.scroll(to: NSPoint(x: Double(i % (loop == "scroll" ? 6 : 100)) * step + (content - page * 8) / 2, y: 0))
                    timeline.reflectScrolledClipView(timeline.contentView)
                }
            case "tick": model.clock.time += 1.0 / 30
            case "marker": model.clock.time = d * Double(i / 2 % 10 + 1) / 12; model.toggleMarker()
            case "select": model.selection = .clip(i * 30 % model.edits.keep.count)
            case "zoom": model.setTimelineZoom(1 + Double(i % 10) * 3)
            case "pinch": model.setTimelineZoom(1 + Double(i % 20) * 0.025)
            default: model.seek(to: Double(i % 20) * d / 20)
            }
            view.layoutSubtreeIfNeeded(); view.display()
            i += 1
        }
        model.close()
        return
    }
    measure("tick da reprodução (clock.time)", times: 60) { _ in model.clock.time += 1.0 / 30 }
    measure("pular (seek)") { i in model.seek(to: Double(i) * d / 20) }
    measure("skim (mouse sobre a linha)", times: 60) { i in model.clock.skim = d / 3 + Double(i) * 0.2 }
    measure("arrastar a agulha (scrub)", times: 60) { i in model.scrubSnapped(d / 2 + Double(i) * 0.2, pps: 2) }
    model.endScrub()
    // Par a par no mesmo instante: a vez par põe o marcador e a ímpar o tira.
    measure("pôr e tirar marcador (M)", times: 20) { i in model.clock.time = d * Double(i / 2 + 1) / 12; model.toggleMarker() }
    measure("selecionar trecho") { i in model.selection = .clip(i * 30 % model.edits.keep.count) }
    model.selection = nil
    measure("zoom da linha do tempo") { i in model.setTimelineZoom(1 + Double(i % 10) * 3) }
    model.setTimelineZoom(1)
    // A pinça de verdade anda aos poucos: perto do ajuste todos os trechos continuam montados; de 2× a 8× eles saem da janela.
    measure("pinça 1× → 1,5×", times: 20) { i in model.setTimelineZoom(1 + Double(i + 1) * 0.025) }
    measure("pinça 2× → 8×", times: 30) { i in model.setTimelineZoom(2 + Double(i + 1) * 0.2) }
    measure("pinça 8× → 2× (trechos entram)", times: 30) { i in model.setTimelineZoom(8 - Double(i + 1) * 0.2) }
    // Rolagem com zoom 8×: a janela das faixas troca a cada largura de tela, e trechos entram e saem.
    model.setTimelineZoom(8)
    view.layoutSubtreeIfNeeded(); view.display()
    func scrollers(_ v: NSView) -> [NSScrollView] { ((v as? NSScrollView).map { [$0] } ?? []) + v.subviews.flatMap(scrollers) }
    if let scroll = scrollers(view).max(by: { ($0.documentView?.frame.width ?? 0) < ($1.documentView?.frame.width ?? 0) }),
       let content = scroll.documentView?.frame.width, content > scroll.contentSize.width {
        let reach = content - scroll.contentSize.width
        // Um pulo para longe com a linha do tempo ampliada: todos os blocos à vista saem e outros entram.
        measure("pular a vista para longe em 8×", times: 6) { i in
            scroll.contentView.scroll(to: NSPoint(x: i % 2 == 0 ? reach : 0, y: 0))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        // Rolando aos poucos: a mediana é o passo comum; os piores são as trocas de janela (uma a cada largura de tela).
        var steps: [Double] = []
        for i in 0..<160 {
            let s = ContinuousClock.now
            scroll.contentView.scroll(to: NSPoint(x: min(reach, Double(i + 1) * 60), y: 0))
            scroll.reflectScrolledClipView(scroll.contentView)
            view.layoutSubtreeIfNeeded(); view.display()
            let d = ContinuousClock.now - s
            steps.append(Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
        }
        let sorted = steps.sorted()
        print("[ui] rolar 8× (60 pt por passo): mediana \(String(format: "%.1f", sorted[sorted.count / 2])) ms, \(sorted.filter { $0 > 16.7 }.count) de \(sorted.count) acima de um quadro (16,7 ms), 12 piores \(sorted.suffix(12).map { String(format: "%.0f", $0) }.joined(separator: " ")) ms")
        print("[ui] rolou até \(Int(scroll.contentView.bounds.minX)) de \(Int(reach)); vista \(Int(model.timelineVisible?.start ?? -1)) s")
        // Tocando, a vista vira uma página quando a agulha sai dela: uma largura de tela por vez.
        let from = scroll.contentView.bounds.minX
        measure("virar a página em 8× (tocando)", times: 8) { i in
            scroll.contentView.scroll(to: NSPoint(x: (from + Double(i + 1) * scroll.contentSize.width).truncatingRemainder(dividingBy: reach), y: 0))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    } else { print("[ui] rolar: não achei a rolagem horizontal") }
    model.setTimelineZoom(1)
    view.layoutSubtreeIfNeeded(); view.display()
    measure("dividir na agulha (edição)", times: 5) { i in model.seek(to: d / 7 * Double(i + 1) + 0.37); model.splitAtPlayhead() }
    measure("áreas de cursor (rolar, zoom, mexer)", times: 5) { _ in window.resetCursorRects() }

    // Aproximado: zoom 20×, poucos trechos à vista.
    model.setTimelineZoom(20); model.seek(to: d / 2)
    view.layoutSubtreeIfNeeded(); view.display()
    print("[ui] zoom 20: NSViews \(count(view))")
    measure("zoom 20: tick", times: 60) { _ in model.clock.time += 1.0 / 30 }
    measure("zoom 20: selecionar") { i in model.selection = .clip(400 + i) }
    model.setTimelineZoom(1)

    // O piso: o mesmo vídeo longo com um trecho só.
    model.change { $0.keep = [TimeRange(start: 0, end: info.duration)] }
    try await Task.sleep(for: .seconds(2))
    view.layoutSubtreeIfNeeded(); view.display()
    print("[ui] um trecho: NSViews \(count(view))")
    measure("um trecho: tick", times: 60) { _ in model.clock.time += 1.0 / 30 }
    measure("um trecho: pular") { i in model.seek(to: Double(i) * info.duration / 20) }
    measure("um trecho: zoom") { i in model.setTimelineZoom(1 + Double(i % 10) * 3) }
    model.close()
}

/// O gravador sem capturar nada: o que roda na thread principal a cada evento do mouse, e o que parar faz com os eventos
/// de uma gravação longa.
@Test(.enabled(if: perfProject != nil))
@MainActor
func sondaGravador() async throws {
    let events = try Project(folder: try #require(perfProject)).loadEvents()
    func time(_ label: String, times: Int = 1, _ work: () throws -> Void) rethrows {
        let s = ContinuousClock.now
        for _ in 0..<times { try work() }
        let d = ContinuousClock.now - s
        let ms = (Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15) / Double(times)
        print("[rec] \(label): \(String(format: ms < 1 ? "%.3f" : "%.1f", ms)) ms")
    }
    // Parar: os eventos da gravação, com três pausas feitas pelo menu.
    let last = events.last?.t ?? 0
    let pauses = [0.2, 0.5, 0.8].map { last * $0..<(last * $0 + 10) }
    var trimmed = events
    time("parar: tirar as idas ao menu (\(events.count) eventos)") {
        trimmed = EventRecorder.droppingMenuTrips(events, pauses: pauses, viaMouse: [true, true, true], resumedViaMouse: [true, true, true])
    }
    time("parar: fechar as pausas") { trimmed = EventRecorder.closingPauses(trimmed, pauses: pauses) }
    time("parar: alinhar ao primeiro quadro") { trimmed = EventRecorder.align(trimmed, start: 0) }
    let folder = FileManager.default.temporaryDirectory.appending(path: "foca-sonda-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try time("parar: gravar o events.json") { try Project(folder: folder).save(trimmed) }
    // Gravando: o que cada evento do mouse custa na thread principal.
    time("mouse: posição do evento", times: 5000) {
        _ = CaptureArea.global(appKit: NSEvent.mouseLocation, primaryHeight: NSScreen.screens.first?.frame.height ?? 0)
    }
    let store = CursorStore(folder: folder)
    time("cursor: ler e identificar (até 20×/s com o mouse andando)", times: 300) {
        if let cursor = NSCursor.currentSystem { _ = try? store.id(for: cursor.image, hotSpot: cursor.hotSpot) }
    }
    time("cursor: só ler o cursor do sistema", times: 300) { _ = NSCursor.currentSystem }
    let sample = Array(events.prefix(60))
    time("diário: 60 eventos (a cada 2 s)", times: 50) {
        var lines = Data()
        for event in sample { if let line = try? JSONEncoder().encode(event) { lines.append(line) } }
    }
}

/// O gravador de verdade, por alguns segundos: quanto demora para começar, quanto custa gravar e quantos quadros faltam.
/// Só roda com `FOCA_REC=<segundos>`: grava a tela principal numa pasta temporária, que apaga no fim, e precisa da
/// permissão de gravação de tela no terminal. Um quadrado girando no canto garante mudança em todo quadro.
/// `FOCA_REC_CAMERA=1` liga também a câmera e o microfone padrão (se já estiverem liberados).
@Test(.enabled(if: ProcessInfo.processInfo.environment["FOCA_REC"] != nil))
@MainActor
func sondaGravacao() async throws {
    let seconds = Double(ProcessInfo.processInfo.environment["FOCA_REC"] ?? "") ?? 10
    let withCamera = ProcessInfo.processInfo.environment["FOCA_REC_CAMERA"] == "1"
    guard CGPreflightScreenCaptureAccess() else { print("[rec] sem permissão de gravação de tela: nada foi medido"); return }
    func now() -> Double { RecordingSession.hostNow().seconds }
    func cpu() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
    }
    func stamp(_ label: String) { print("[rec] \(String(format: "%.1f", Date.now.timeIntervalSince1970)) \(label)") }

    _ = NSApplication.shared
    let window = NSWindow(contentRect: CGRect(x: 40, y: 40, width: 200, height: 200), styleMask: .borderless, backing: .buffered, defer: false)
    window.level = .floating
    window.contentView?.wantsLayer = true
    let square = CALayer()
    square.frame = CGRect(x: 50, y: 50, width: 100, height: 100)
    square.backgroundColor = NSColor.systemBlue.cgColor
    window.contentView?.layer?.addSublayer(square)
    let spin = CABasicAnimation(keyPath: "transform.rotation.z")
    spin.fromValue = 0; spin.toValue = Double.pi * 2; spin.duration = 1; spin.repeatCount = .infinity
    square.add(spin, forKey: "spin")
    window.orderFrontRegardless()
    CATransaction.flush()
    defer { window.close() }

    stamp("parado, só o quadrado girando")
    try await Task.sleep(for: .seconds(6))

    let folder = FileManager.default.temporaryDirectory.appending(path: "foca-sonda-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let project = Project(folder: folder)
    var config = RecordingConfig(target: .display(CGMainDisplayID()), countdown: 0, showsOwnApp: true)
    if withCamera {
        if AVCaptureDevice.authorizationStatus(for: .video) == .authorized { config.camera = AVCaptureDevice.default(for: .video)?.uniqueID }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized { config.microphone = AVCaptureDevice.default(for: .audio)?.uniqueID }
        print("[rec] câmera: \(config.camera != nil), microfone: \(config.microphone != nil)")
    }
    let t0 = now()
    let engine = try await CaptureEngine.make(config, project: project) { print("[rec] interrompida: \($0)") }
    let t1 = now()
    nonisolated(unsafe) var first: Double?
    engine.onFirstFrame { first = $0 }
    await engine.warmUpCamera()
    let t2 = now()
    try await engine.start()
    let t3 = now()
    stamp("gravando")
    let cpu0 = cpu()
    try await Task.sleep(for: .seconds(seconds))
    let used = cpu() - cpu0
    // Noutra mesa, o quadrado não muda a tela e a falta de quadros não é perda: a rodada não vale.
    print("[rec] quadrado na mesa ativa: \(window.isOnActiveSpace)")
    stamp("parando")
    let t4 = now()
    let summary = await engine.stop(at: RecordingSession.hostNow())
    let t5 = now()
    func ms(_ a: Double, _ b: Double) -> String { String(format: "%.0f ms", (b - a) * 1000) }
    print("[rec] preparar a captura (make): \(ms(t0, t1))")
    print("[rec] aquecer a câmera: \(ms(t1, t2))")
    print("[rec] ligar a captura (startCapture): \(ms(t2, t3))")
    print("[rec] do pedido de ligar ao primeiro quadro: \(first.map { ms(t2, $0) } ?? "nenhum quadro")")
    print("[rec] parar e fechar os arquivos: \(ms(t4, t5)), erro: \(summary.error ?? "nenhum")")
    print("[rec] CPU deste processo gravando: \(String(format: "%.1f", used / seconds * 100))% de um núcleo")

    // Os tempos dos quadros gravados, sem decodificar.
    for (name, url, nominal) in [("tela", project.screenURL, 1.0 / 60), ("câmera", project.cameraURL, 1.0 / 30)] {
        guard let track = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first,
              let cursor = track.makeSampleCursorAtFirstSampleInDecodeOrder() else { continue }
        var pts: [Double] = [], bytes = 0
        repeat {
            pts.append(cursor.presentationTimeStamp.seconds); bytes += Int(cursor.currentSampleStorageRange.length)
        } while cursor.stepInDecodeOrder(byCount: 1) == 1
        pts.sort()
        let gaps = zip(pts.dropFirst(), pts).map { $0 - $1 }
        let span = (pts.last ?? 0) - (pts.first ?? 0)
        let long = gaps.filter { $0 > nominal * 1.5 }
        let size = try await track.load(.naturalSize)
        print("[rec] \(name): \(Int(size.width))×\(Int(size.height)), \(pts.count) quadros em \(String(format: "%.1f", span)) s (\(String(format: "%.1f", Double(pts.count - 1) / max(span, 0.001))) por segundo), \(String(format: "%.1f", Double(bytes) * 8 / max(span, 0.001) / 1e6)) Mbps, \(long.count) intervalos longos, o maior \(String(format: "%.0f", (gaps.max() ?? 0) * 1000)) ms, \(Int((long.reduce(0, +) / nominal).rounded()) - long.count) quadros faltando")
    }
}
