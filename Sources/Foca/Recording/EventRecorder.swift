import AppKit
import Carbon.HIToolbox
import CryptoKit

/// Registra mouse, cliques, teclas, caret e formatos de cursor durante a gravação.
/// Os tempos ficam no relógio do host (segundos desde o boot, sem contar o sono), o mesmo do PTS dos frames:
/// `NSEvent.timestamp`, `ProcessInfo.systemUptime` e o relógio do host do CoreMedia vêm de `mach_absolute_time`.
/// Teclas e caret dependem da permissão de Acessibilidade; sem ela, só mouse e cliques.
@MainActor
final class EventRecorder {
    private let area: CaptureArea
    private let cursors: CursorStore
    private let caret: CaretTracker
    private var raw: [InputEvent] = []
    private var recentClicks: [InputEvent] = []  // só para o aviso, inclusive cliques descartados de outras janelas
    private var tap: CFMachPort?
    private var lastPoint: CGPoint = .zero
    // Atrasos pequenos do mouse físico não caracterizam um segundo ponteiro.
    private var independentPointer: Bool {
        let pointer = Self.pointer
        return hypot(lastPoint.x - pointer.x, lastPoint.y - pointer.y) > 8
    }

    func activityOutside(since: Double) -> Bool {
        Self.activityOutside(recentClicks, since: max(since, ProcessInfo.processInfo.systemUptime - 5))
    }

    nonisolated static func activityOutside(_ events: [InputEvent], since: Double) -> Bool {
        var clicks = 0
        for event in events.reversed() {
            if event.t < since { break }
            guard event.kind == .down else { continue }
            if event.isInside { return false }
            clicks += 1
            if clicks == 2 { return true }
        }
        return false
    }

    private var monitors: [Any] = []
    private var lastCursor: String?
    private var lastCursorCheck = -Double.infinity
    /// O rastro em disco para a gravação poder ser recuperada se o app cair: os eventos crus, um JSON por linha,
    /// descarregados a cada 2 s (nunca um a um). Perde até 2 s de eventos na queda, e o caret e os papéis dos cliques.
    private let journal: URL?
    private var journalFile: FileHandle?
    private var unwritten: [InputEvent] = []
    private var lastFlush = -Double.infinity
    /// Chamado com todos os cursores vistos quando aparece um formato novo.
    var onNewCursor: (([CursorImage]) -> Void)?

    init(area: CaptureArea, cursorsFolder: URL, journal: URL? = nil) {
        self.journal = journal
        self.area = area
        cursors = CursorStore(folder: cursorsFolder)
        caret = CaretTracker(area: area)
    }

    var cursorImages: [CursorImage] { cursors.images }

    /// Começa antes da captura: posição e cursor iniciais valem desde o primeiro frame (ver `align`).
    func start() {
        if let journal, FileManager.default.createFile(atPath: journal.path, contents: nil) {
            journalFile = try? FileHandle(forWritingTo: journal)
        }
        let now = ProcessInfo.processInfo.systemUptime
        lastPoint = Self.pointer
        record(.move, at: now)
        if area.window == nil || area.current.contains(lastPoint) { checkCursor(at: now, force: true) }
        caret.start()
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp, .rightMouseDragged,
                                           .rightMouseDown, .rightMouseUp, .keyDown]
        // O monitor global do AppKit perde ações enviadas direto ao processo por Computer Use.
        if AXIsProcessTrusted() {
            tap = CGEvent.tapCreate(tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                    eventsOfInterest: CGEventMask(mask.rawValue), callback: { _, type, event, context in
                guard let context else { return nil }
                MainActor.assumeIsolated {
                    let recorder = Unmanaged<EventRecorder>.fromOpaque(context).takeUnretainedValue()
                    if type == .tapDisabledByUserInput { return }
                    if type == .tapDisabledByTimeout {
                        if let tap = recorder.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                        return
                    }
                    let pid = pid_t(truncatingIfNeeded: event.getIntegerValueField(.eventTargetUnixProcessID))
                    if pid != getpid(), let input = NSEvent(cgEvent: event) {
                        recorder.handle(input, at: event.location, pid: pid)
                    }
                }
                return nil
            }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        }
        if let tap {
            CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        } else if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            let pid = event.cgEvent.map { pid_t(truncatingIfNeeded: $0.getIntegerValueField(.eventTargetUnixProcessID)) }
            self?.handle(event, at: event.cgEvent?.location ?? Self.pointer, pid: pid ?? 0)
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event, at: event.cgEvent?.location ?? Self.pointer, pid: getpid())
            return event
        }) {
            monitors.append(local)
        }
    }

    private static var pointer: CGPoint {
        CaptureArea.global(appKit: NSEvent.mouseLocation, primaryHeight: NSScreen.screens.first?.frame.height ?? 0)
    }

    private func handle(_ event: NSEvent, at point: CGPoint, pid: pid_t) {
        let accepted = area.accepts(pid: pid, windowID: event.windowNumber)
        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            let p = area.normalize(point)
            recentClicks.append(InputEvent(t: event.timestamp, x: accepted ? p.x : -1, y: p.y, kind: .down))
            if recentClicks.count > 2 { recentClicks.removeFirst() }
        }
        guard accepted else { return }
        // Uma tecla do agente pode trazer a posição do mouse físico em outro monitor.
        if event.type != .keyDown || area.window == nil { lastPoint = point }
        let kind: InputEvent.Kind
        var key: (label: String, modifiers: String?)?
        var clickModifiers: String?
        switch event.type {
        case .leftMouseDown, .rightMouseDown:
            kind = .down
            clickModifiers = Self.modifiers(of: event.modifierFlags)
            caret.nudge(after: [0.15, 0.4])
            caret.identify(at: point, t: event.timestamp, own: pid == getpid(),
                           menu: event.type == .rightMouseDown || event.modifierFlags.contains(.control))
        case .leftMouseUp, .rightMouseUp:
            kind = .up
        case .keyDown:
            let secure = IsSecureEventInputEnabled()
            guard !secure else { return }
            kind = .key
            key = Self.key(keyCode: event.keyCode, characters: event.charactersIgnoringModifiers, flags: event.modifierFlags,
                           repeating: event.isARepeat, secure: secure)
            // Atalho não é digitação e não move o caret.
            if event.modifierFlags.isDisjoint(with: [.command, .control]) {
                caret.nudge(after: [0.06, 0.2])
            } else if key == nil {
                return
            }
        default:
            kind = .move
        }
        record(kind, at: event.timestamp, clicks: kind == .down ? event.clickCount : nil, key: key, modifiers: clickModifiers)
        if kind != .key { checkCursor(at: event.timestamp, force: kind != .move) }
    }

    /// Para de registrar e devolve os eventos crus (t no relógio do host).
    func stop() -> [InputEvent] {
        if let tap { CFMachPortInvalidate(tap); self.tap = nil }
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        flush()
        try? journalFile?.close()
        journalFile = nil
        defer { raw = [] }
        let (samples, roles, menus) = caret.stop()
        // O papel do controle e o menu chegam depois, pela fila da Acessibilidade: juntam no clique do mesmo instante.
        let events = raw.map { event in
            var event = event
            if event.kind == .down, let control = roles[event.t] { (event.role, event.extent) = (control.role, control.extent) }
            if event.kind == .down { event.menu = menus[event.t] }
            return event
        }
        return events + samples
    }

    /// A tecla do evento para guardar ou mostrar, ou nil: entrada segura (campo de senha, nada é guardado), tecla segurada
    /// (só o primeiro apertar vira rótulo, para não encher o vídeo de pílulas) ou tecla sem o que mostrar.
    nonisolated static func key(keyCode: UInt16, characters: String?, flags: NSEvent.ModifierFlags, repeating: Bool,
                                secure: Bool) -> (label: String, modifiers: String?)? {
        guard !secure, !repeating else { return nil }
        if let characters, !characters.dropFirst().isEmpty { return nil }
        let modifiers = modifiers(of: flags)
        guard let label = KeyLabel.label(keyCode: keyCode, characters: characters, modifiers: modifiers ?? "") else { return nil }
        return (label, modifiers)
    }

    /// Os modificadores ligados ("⌃⌥⇧⌘"); nil = nenhum.
    nonisolated static func modifiers(of flags: NSEvent.ModifierFlags) -> String? {
        let text = KeyLabel.modifiers(control: flags.contains(.control), option: flags.contains(.option),
                                      shift: flags.contains(.shift), command: flags.contains(.command))
        return text.isEmpty ? nil : text
    }

    private func record(_ kind: InputEvent.Kind, at t: Double, cursor: String? = nil, clicks: Int? = nil,
                        key: (label: String, modifiers: String?)? = nil, modifiers: String? = nil) {
        let point = area.normalize(lastPoint)
        var event = InputEvent(t: t, x: point.x, y: point.y, kind: kind, cursor: cursor, clicks: clicks,
                               keyLabel: key?.label, modifiers: key?.modifiers ?? modifiers)
        if kind == .down && independentPointer { event.independentPointer = true }
        raw.append(event)
        guard journalFile != nil else { return }
        unwritten.append(event)
        if t - lastFlush >= 2 { flush(at: t) }
    }

    private func flush(at t: Double = -Double.infinity) {
        lastFlush = t
        guard let journalFile, !unwritten.isEmpty else { return }
        var lines = Data()
        for event in unwritten {
            guard let line = try? JSONEncoder().encode(event) else { continue }
            lines.append(line)
            lines.append(UInt8(ascii: "\n"))
        }
        unwritten = []
        try? journalFile.write(contentsOf: lines)  // disco cheio: a gravação segue; a recuperação fica sem estes eventos
    }

    /// `NSCursor.currentSystem` pede a imagem ao WindowServer: a 20 Hz basta para pegar as trocas de formato.
    private func checkCursor(at t: Double, force: Bool) {
        guard force || t - lastCursorCheck >= 0.05 else { return }
        lastCursorCheck = t
        guard !independentPointer else { return }
        let known = cursors.images.count
        guard let cursor = NSCursor.currentSystem,
              let id = try? cursors.id(for: cursor.image, hotSpot: cursor.hotSpot),
              id != lastCursor
        else { return }
        lastCursor = id
        if cursors.images.count != known { onNewCursor?(cursors.images) }
        record(.cursor, at: t, cursor: id)
    }

    /// A mão indo ao menu da foca e voltando: o mouse desse trajeto não é "mostrar algo".
    nonisolated static let menuTrip = 5.0

    /// Pausa pelo mouse: tira `.move`, `.down` e `.up` dos `menuTrip` s antes dela. Continuar pelo mouse: tira os `.move` dos
    /// `menuTrip` s depois da pausa, até o primeiro `.down` ou `.key` (a pessoa voltou a trabalhar). Teclas, caret e cursor
    /// ficam. `viaMouse[i]` e `resumedViaMouse[i]` dizem como `pauses[i]` começou e terminou.
    nonisolated static func droppingMenuTrips(_ events: [InputEvent], pauses: [Range<Double>], viaMouse: [Bool],
                                              resumedViaMouse: [Bool] = []) -> [InputEvent] {
        let going = zip(pauses, viaMouse).filter(\.1).map { ($0.0.lowerBound - menuTrip)..<$0.0.lowerBound }
        let coming = zip(pauses, resumedViaMouse).filter(\.1).map { pause, _ in
            let window = pause.upperBound..<(pause.upperBound + menuTrip)
            let back = events.filter { [.down, .key].contains($0.kind) && window.contains($0.t) }.map(\.t).min()
            return window.lowerBound..<(back ?? window.upperBound)
        }
        return events.filter { event in
            switch event.kind {
            case .move: !(going + coming).contains { $0.contains(event.t) }
            case .down, .up: !going.contains { $0.contains(event.t) }
            case .key, .caret, .cursor: true
            }
        }
    }

    /// Tira o que aconteceu dentro de uma pausa e anda para trás o que veio depois, pela soma das pausas anteriores:
    /// o mesmo deslocamento dos arquivos de mídia (`PausedSpans`).
    nonisolated static func closingPauses(_ events: [InputEvent], pauses: [Range<Double>]) -> [InputEvent] {
        events.compactMap { event in
            guard !pauses.contains(where: { $0.contains(event.t) }) else { return nil }
            var event = event
            event.t -= pauses.filter { $0.upperBound <= event.t }.reduce(0) { $0 + $1.upperBound - $1.lowerBound }
            return event
        }
    }

    /// Ordena e passa `t` para segundos desde o primeiro frame (`start`, relógio do host).
    /// O que aconteceu antes do primeiro frame some, menos o último estado de mouse, cursor e caret, que vale no 0.
    nonisolated static func align(_ raw: [InputEvent], start: Double) -> [InputEvent] {
        var initial: [InputEvent.Kind: InputEvent] = [:]
        var after: [InputEvent] = []
        for var event in raw.sorted(by: { $0.t < $1.t }) {
            event.t -= start
            if event.t >= 0 {
                after.append(event)
            } else if [.move, .cursor, .caret].contains(event.kind) {
                event.t = 0
                initial[event.kind] = event
            }
        }
        return [InputEvent.Kind.cursor, .move, .caret].compactMap { initial[$0] } + after
    }
}

/// Os formatos de cursor vistos na gravação, cada um salvo uma vez em `cursors/<id>.png`.
/// O id vem do conteúdo (pixels, tamanho e hotspot): o mesmo formato visto de novo reaproveita o arquivo.
final class CursorStore {
    let folder: URL
    private(set) var images: [CursorImage] = []

    init(folder: URL) { self.folder = folder }

    func id(for image: NSImage, hotSpot: CGPoint) throws -> String {
        // Maior representação disponível; imagens vetoriais (pixelsWide 0) saem em 2x.
        let best = image.representations.map { CGFloat($0.pixelsWide) / max(image.size.width, 1) }.max() ?? 0
        let scale = best > 0 ? best : 2
        // Desenha num bitmap de tamanho conhecido: o resultado não depende da tela em que o Foca está.
        guard image.size.width >= 1, image.size.height >= 1,
              let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(image.size.width * scale), pixelsHigh: Int(image.size.height * scale),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap)
        else { throw FocaError.message(String(localized: "Cursor sem imagem.")) }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        // O contexto do bitmap é em pixels: desenhar no tamanho em pontos deixava o cursor num canto, 1/escala do tamanho.
        image.draw(in: CGRect(x: 0, y: 0, width: bitmap.pixelsWide, height: bitmap.pixelsHigh))
        NSGraphicsContext.restoreGraphicsState()

        var hash = SHA256()
        hash.update(bufferPointer: UnsafeRawBufferPointer(start: bitmap.bitmapData, count: bitmap.bytesPerRow * bitmap.pixelsHigh))
        hash.update(data: Data("\(bitmap.pixelsWide)x\(bitmap.pixelsHigh) \(image.size) \(hotSpot)".utf8))
        let id = hash.finalize().prefix(8).map { String(format: "%02x", $0) }.joined()
        guard !images.contains(where: { $0.id == id }) else { return id }

        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw FocaError.message(String(localized: "Não foi possível salvar a imagem do cursor."))
        }
        try png.write(to: folder.appending(path: "\(id).png"), options: .atomic)
        images.append(CursorImage(id: id, width: image.size.width, height: image.size.height,
                                  hotspotX: hotSpot.x, hotspotY: hotSpot.y))
        return id
    }
}
