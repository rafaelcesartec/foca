import AppKit
import AVFoundation
import ScreenCaptureKit
import Testing
@testable import Foca

// MARK: - Mídia sintética

/// Frame de tela como o ScreenCaptureKit entrega: 420v em IOSurface, com o status anexado.
private func screenFrame(at seconds: Double, width: Int = 320, height: Int = 240,
                         status: SCFrameStatus = .complete) throws -> CMSampleBuffer {
    var pixels: CVPixelBuffer?
    let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, attributes, &pixels)
    let image = try #require(pixels)
    var format: CMVideoFormatDescription?
    CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: image, formatDescriptionOut: &format)
    var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: time(seconds), decodeTimeStamp: .invalid)
    var buffer: CMSampleBuffer?
    CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: image, formatDescription: try #require(format),
                                             sampleTiming: &timing, sampleBufferOut: &buffer)
    let sample = try #require(buffer)
    let attachments = try #require(CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true))
    let dictionary = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
    let key = SCStreamFrameInfo.status.rawValue as CFString
    let value = NSNumber(value: status.rawValue)
    CFDictionarySetValue(dictionary, Unmanaged.passUnretained(key).toOpaque(), Unmanaged.passUnretained(value).toOpaque())
    return sample
}

/// PCM intercalado com todas as amostras em `level` (0 = silêncio), `frames` amostras a partir de `seconds`;
/// Float32 ou, com `int16`, Int16 como alguns microfones entregam.
private func audioBuffer(at seconds: Double, frames: Int = 1024, rate: Double = 48_000, channels: UInt32 = 2,
                         level: Float = 0, int16: Bool = false) throws -> CMSampleBuffer {
    let width: UInt32 = int16 ? 2 : 4
    var description = AudioStreamBasicDescription(
        mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
        mFormatFlags: (int16 ? kAudioFormatFlagIsSignedInteger : kAudioFormatFlagIsFloat) | kAudioFormatFlagIsPacked,
        mBytesPerPacket: width * channels, mFramesPerPacket: 1, mBytesPerFrame: width * channels,
        mChannelsPerFrame: channels, mBitsPerChannel: width * 8, mReserved: 0)
    var format: CMAudioFormatDescription?
    CMAudioFormatDescriptionCreate(allocator: nil, asbd: &description, layoutSize: 0, layout: nil,
                                   magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
    let length = frames * Int(width * channels)
    var block: CMBlockBuffer?
    CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: length, blockAllocator: nil,
                                       customBlockSource: nil, offsetToData: 0, dataLength: length,
                                       flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
    CMBlockBufferFillDataBytes(with: 0, blockBuffer: try #require(block), offsetIntoDestination: 0, dataLength: length)
    if level != 0 {
        let samples = frames * Int(channels)
        let bytes = int16 ? [Int16](repeating: Int16(level * 32_767), count: samples).withUnsafeBytes { Data($0) }
                          : [Float](repeating: level, count: samples).withUnsafeBytes { Data($0) }
        _ = bytes.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block!, offsetIntoDestination: 0, dataLength: length) }
    }
    var buffer: CMSampleBuffer?
    CMAudioSampleBufferCreateReadyWithPacketDescriptions(
        allocator: nil, dataBuffer: try #require(block), formatDescription: try #require(format), sampleCount: frames,
        presentationTimeStamp: time(seconds), packetDescriptions: nil, sampleBufferOut: &buffer)
    return try #require(buffer)
}

private func time(_ seconds: Double) -> CMTime { CMTime(seconds: seconds, preferredTimescale: 1_000_000_000) }

private func temporaryProject() throws -> Project {
    try Project.create(in: FileManager.default.temporaryDirectory.appending(path: "foca-testes-\(UUID().uuidString)"))
}

private func finish(_ writers: RecordingWriters, at seconds: Double) async -> RecordingWriters.Summary {
    await withCheckedContinuation { continuation in
        writers.finish(at: time(seconds)) { continuation.resume(returning: $0) }
    }
}

/// Grava ~1 s de tela a 30 fps (mais áudio, microfone e câmera) a partir de `t0` no relógio do host
/// e fecha em `t0 + 2`: a tela fica parada no último segundo, como acontece de verdade.
private func syntheticRecording(_ project: Project, t0: Double) async throws -> RecordingWriters.Summary {
    let queue = DispatchQueue(label: "teste")
    let writers = try RecordingWriters(project: project, width: 320, height: 240, systemAudio: true, queue: queue)
    // Antes do primeiro frame: áudio, câmera e um frame incompleto são descartados.
    writers.appendSystemAudio(try audioBuffer(at: t0 - 0.05))
    writers.appendScreen(try screenFrame(at: t0 - 0.03, status: .idle))
    writers.appendCamera(try screenFrame(at: t0 - 0.02, width: 640, height: 360))
    for i in 0..<30 {
        let t = t0 + Double(i) / 30
        writers.appendScreen(try screenFrame(at: t))
        writers.appendSystemAudio(try audioBuffer(at: t))
        writers.appendMicrophone(try audioBuffer(at: t, frames: 1470, rate: 44_100, channels: 1))
        writers.appendCamera(try screenFrame(at: t + 0.01, width: 640, height: 360))
        try await Task.sleep(for: .milliseconds(3))  // dá tempo ao codificador em tempo real
    }
    return await finish(writers, at: t0 + 2)
}

// MARK: - Relógio

@Test func padraoDoSistemaVemPrimeiroNaLista() {
    let list = [CaptureSources.Device(id: "cam", name: "SmartCam"), .init(id: "mac", name: "MacBook"), .init(id: "fifine", name: "fifine")]
    #expect(CaptureSources.defaultFirst(list, "fifine").map(\.id) == ["fifine", "cam", "mac"])
    // Sem padrão, ou com um que não está na lista, a ordem fica como veio.
    #expect(CaptureSources.defaultFirst(list, nil) == list && CaptureSources.defaultFirst(list, "outro") == list)
}

@Test func soAJanelaGravaComTransparencia() {
    #expect(RecordingWriters.screenSettings(width: 100, height: 100)[AVVideoCodecKey] as? AVVideoCodecType == .hevc)
    #expect(RecordingWriters.screenSettings(width: 100, height: 100, alpha: true)[AVVideoCodecKey] as? AVVideoCodecType == .hevcWithAlpha)
    // A foto do papel de parede deixa de fora os ícones da mesa (e o escudo de eventos, na mesma camada).
    #expect(CaptureEngine.isWallpaper(layer: -2147483624) && CaptureEngine.isWallpaper(layer: -2147483626))
    #expect(!CaptureEngine.isWallpaper(layer: -2147483603) && !CaptureEngine.isWallpaper(layer: 0))
}

@Test func relogioDoHostEhOMesmoDosEventos() {
    // PTS do ScreenCaptureKit (relógio do host do CoreMedia) e NSEvent.timestamp/systemUptime vêm de mach_absolute_time.
    let host = RecordingSession.hostNow().seconds
    let uptime = ProcessInfo.processInfo.systemUptime
    #expect(abs(host - uptime) < 0.01)
}

@Test func eventosAlinhadosAoPrimeiroFrame() {
    let raw = [
        InputEvent(t: 99.0, x: 0.1, y: 0.1, kind: .move),
        InputEvent(t: 99.5, x: 0.2, y: 0.2, kind: .move),
        InputEvent(t: 99.6, x: 0, y: 0, kind: .cursor, cursor: "seta"),
        InputEvent(t: 99.7, x: 0.2, y: 0.2, kind: .down),  // clique antes do primeiro frame: some
        InputEvent(t: 101.0, x: 0.4, y: 0.4, kind: .key),
        InputEvent(t: 100.5, x: 0.3, y: 0.3, kind: .move),
    ]
    let events = EventRecorder.align(raw, start: 100)
    #expect(events == [
        InputEvent(t: 0, x: 0, y: 0, kind: .cursor, cursor: "seta"),
        InputEvent(t: 0, x: 0.2, y: 0.2, kind: .move),
        InputEvent(t: 0.5, x: 0.3, y: 0.3, kind: .move),
        InputEvent(t: 1.0, x: 0.4, y: 0.4, kind: .key),
    ])
}

// MARK: - Pausa

@Test func pausaDescartaODentroEAndaParaTrasODepois() {
    var spans = PausedSpans()
    spans.pause(at: time(10))
    #expect(spans.offset(for: time(9.9)) == .zero)  // atrasada, de antes da pausa: escrita normalmente
    #expect(spans.offset(for: time(11)) == nil)     // pausa aberta: tudo dali em diante cai
    spans.resume(at: time(12))
    #expect(spans.offset(for: time(5)) == .zero)
    #expect(spans.offset(for: time(11)) == nil)
    #expect(spans.offset(for: time(12))?.seconds == 2)
    #expect(spans.offset(for: time(20))?.seconds == 2)
    spans.pause(at: time(30))
    spans.resume(at: time(33))
    #expect(spans.offset(for: time(31)) == nil)
    #expect(spans.offset(for: time(25))?.seconds == 2)
    #expect(spans.offset(for: time(40))?.seconds == 5)  // as duas pausas somam
    #expect(spans.total.seconds == 5)
}

@Test func continuarPeloMenuTiraOMouseDeVoltaAteOPrimeiroCliqueOuTecla() {
    // Pausa de 100 a 110; a pessoa continuou pelo menu em 110.
    let events = [
        InputEvent(t: 109, x: 0.5, y: 0.5, kind: .key),           // dentro da pausa: não é desta regra
        InputEvent(t: 110.2, x: 0.1, y: 0.0, kind: .move),        // a mão saindo da barra de menus: sai
        InputEvent(t: 111, x: 0.4, y: 0.4, kind: .move),          // sai
        InputEvent(t: 111.5, x: 0.4, y: 0.4, kind: .cursor, cursor: "seta"),
        InputEvent(t: 112, x: 0.5, y: 0.5, kind: .down),          // voltou a trabalhar: o clique fica
        InputEvent(t: 112.1, x: 0.5, y: 0.5, kind: .up),
        InputEvent(t: 113, x: 0.6, y: 0.6, kind: .move),          // depois do clique tudo fica
        InputEvent(t: 120, x: 0.7, y: 0.7, kind: .move),          // passou dos 5 s: fica
    ]
    let kept = EventRecorder.droppingMenuTrips(events, pauses: [100..<110], viaMouse: [false], resumedViaMouse: [true])
    #expect(kept.map(\.t) == [109, 111.5, 112, 112.1, 113, 120])

    // Uma tecla também marca a volta ao trabalho.
    let typed = [
        InputEvent(t: 110.5, x: 0, y: 0, kind: .move),
        InputEvent(t: 111, x: 0, y: 0, kind: .key),
        InputEvent(t: 111.5, x: 0, y: 0, kind: .move),
    ]
    #expect(EventRecorder.droppingMenuTrips(typed, pauses: [100..<110], viaMouse: [false], resumedViaMouse: [true]).map(\.t) == [111, 111.5])

    // Sem clique nem tecla, só os 5 s seguintes saem.
    let idle = [InputEvent(t: 114.9, x: 0, y: 0, kind: .move), InputEvent(t: 115.1, x: 0, y: 0, kind: .move)]
    #expect(EventRecorder.droppingMenuTrips(idle, pauses: [100..<110], viaMouse: [false], resumedViaMouse: [true]).map(\.t) == [115.1])

    // Pelo atalho, ou numa pausa que acabou no parar (sem entrada em `resumedViaMouse`), nada sai.
    #expect(EventRecorder.droppingMenuTrips(events, pauses: [100..<110], viaMouse: [false], resumedViaMouse: [false]) == events)
    #expect(EventRecorder.droppingMenuTrips(events, pauses: [100..<110], viaMouse: [false]) == events)
}

@Test func audioQueTerminaDentroDaPausaEhDescartado() {
    var spans = PausedSpans()
    spans.pause(at: time(10))
    #expect(spans.offset(for: time(9.97), end: time(9.99)) == .zero)  // termina antes: escrito
    #expect(spans.offset(for: time(9.98), end: time(10.01)) == nil)   // cruza o início da pausa aberta
    spans.resume(at: time(12))
    #expect(spans.offset(for: time(9.98), end: time(10.01)) == nil)   // cruza o começo de uma fechada
    #expect(spans.offset(for: time(9.97), end: time(9.99)) == .zero)
    #expect(spans.offset(for: time(12), end: time(12.02))?.seconds == 2)  // começa na emenda: escrito
}

@Test func eventosDentroDaPausaSomemEOsDepoisAndamParaTras() {
    let events = [
        InputEvent(t: 5, x: 0, y: 0, kind: .move),
        InputEvent(t: 11, x: 0, y: 0, kind: .key),       // dentro da primeira pausa
        InputEvent(t: 14, x: 0, y: 0, kind: .key),
        InputEvent(t: 31, x: 0, y: 0, kind: .move),      // dentro da segunda
        InputEvent(t: 40, x: 0, y: 0, kind: .down),
    ]
    let kept = EventRecorder.closingPauses(events, pauses: [10..<12, 30..<33])
    #expect(kept.map(\.t) == [5, 12, 35])
    #expect(kept.map(\.kind) == [.move, .key, .down])
}

@Test func pausaPeloMouseTiraSoOMouseDosCincoSegundosAntes() {
    let events = [
        InputEvent(t: 93.9, x: 0.5, y: 0.5, kind: .move),   // 6 s antes: fica
        InputEvent(t: 96, x: 0.5, y: 0.5, kind: .move),
        InputEvent(t: 98, x: 0.5, y: 0.5, kind: .key),      // tecla fica
        InputEvent(t: 99, x: 0.5, y: 0.5, kind: .caret),
        InputEvent(t: 99.2, x: 0.5, y: 0.5, kind: .cursor, cursor: "seta"),
        InputEvent(t: 99.8, x: 0.1, y: 0.0, kind: .down),   // o clique no menu
        InputEvent(t: 99.9, x: 0.1, y: 0.0, kind: .up),
    ]
    let viaMouse = EventRecorder.droppingMenuTrips(events, pauses: [100..<110], viaMouse: [true])
    #expect(viaMouse.map(\.t) == [93.9, 98, 99, 99.2])
    // Pelo atalho a pessoa pode estar trabalhando com o mouse até ali: nada sai.
    #expect(EventRecorder.droppingMenuTrips(events, pauses: [100..<110], viaMouse: [false]) == events)
    // Com duas pausas, cada uma vale pelo seu modo.
    let two = events + [InputEvent(t: 118, x: 0, y: 0, kind: .move)]
    let mixed = EventRecorder.droppingMenuTrips(two, pauses: [100..<110, 120..<125], viaMouse: [false, true])
    #expect(mixed.count == events.count)
    #expect(!mixed.contains { $0.t == 118 })
}

@Test func retimeDeAudioDeslocaTodasAsEntradasDeTiming() throws {
    // Quatro amostras, cada uma com a sua entrada de timing.
    let base = try audioBuffer(at: 100, frames: 4)
    var timings = (0..<4).map {
        CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 48_000), presentationTimeStamp: time(100 + Double($0) / 48_000),
                           decodeTimeStamp: .invalid)
    }
    var many: CMSampleBuffer?
    CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: base, sampleTimingEntryCount: 4,
                                          sampleTimingArray: &timings, sampleBufferOut: &many)
    let buffer = try #require(many)
    let moved = try #require(RecordingWriters.shifted(buffer, by: time(2.5)))

    var count: CMItemCount = 0
    CMSampleBufferGetSampleTimingInfoArray(moved, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count)
    #expect(count == 4)
    var after = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: count)
    CMSampleBufferGetSampleTimingInfoArray(moved, entryCount: count, arrayToFill: &after, entriesNeededOut: &count)
    for (i, timing) in after.enumerated() {
        #expect(abs(timing.presentationTimeStamp.seconds - (97.5 + Double(i) / 48_000)) < 1e-6)
    }
    // Sem deslocamento, a mesma amostra.
    #expect(RecordingWriters.shifted(buffer, by: .zero) === buffer)
}

/// ~1 s de tela a 30 fps a partir de `t0`, com `pause`/`resume` nos instantes pedidos (relativos a `t0`).
private func pausedRecording(_ project: Project, t0: Double, pauseAt: Double, resumeAt: Double?) async throws
    -> RecordingWriters.Summary {
    let writers = try RecordingWriters(project: project, width: 320, height: 240, systemAudio: true, queue: DispatchQueue(label: "teste"))
    for i in 0..<30 {
        let t = t0 + Double(i) / 30
        // Entre dois quadros: o do instante exato empataria com o da emenda.
        if abs(t - (t0 + pauseAt)) < 1e-9 { writers.pause(at: time(t - 0.005)) }
        if let resumeAt, abs(t - (t0 + resumeAt)) < 1e-9 { writers.resume(at: time(t - 0.005)) }
        writers.appendScreen(try screenFrame(at: t))
        writers.appendSystemAudio(try audioBuffer(at: t))
        try await Task.sleep(for: .milliseconds(3))
    }
    return await finish(writers, at: t0 + 2)
}

@Test func pausaEmendaOVideoSemBuraco() async throws {
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    let t0 = 9_000.0
    let summary = try await pausedRecording(project, t0: t0, pauseAt: 0.3, resumeAt: 0.6)
    #expect(summary.error == nil && summary.systemAudio)
    #expect(summary.pauses == [(t0 + 0.295)..<(t0 + 0.595)])
    // 2 s de gravação menos 0,3 s pausados.
    let screen = AVURLAsset(url: project.screenURL)
    #expect(abs(try await screen.load(.duration).seconds - 1.7) < 0.03)

    // Os eventos seguem o mesmo corte: o de dentro da pausa some, o de depois anda 0,3 s para trás.
    let raw = [
        InputEvent(t: t0 + 0.1, x: 0.5, y: 0.5, kind: .move),   // a ida ao menu: sai (pausa pelo mouse)
        InputEvent(t: t0 + 0.2, x: 0.5, y: 0.5, kind: .key),
        InputEvent(t: t0 + 0.4, x: 0.5, y: 0.5, kind: .key),    // dentro da pausa
        InputEvent(t: t0 + 0.8, x: 0.6, y: 0.4, kind: .key),
    ]
    try await RecordingSession.save(project, summary: summary, events: raw, cursors: [], createdAt: .now, pixelsPerPoint: 2,
                                    hasDesktop: true, pausedViaMouse: [true])
    let events = try project.loadEvents()
    #expect(events.map(\.kind) == [.key, .key])
    #expect(zip(events.map(\.t), [0.2, 0.5]).allSatisfy { abs($0 - $1) < 1e-6 })
}

@Test func pararPausadoTerminaNoInicioDaPausa() async throws {
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    let t0 = 9_100.0
    let summary = try await pausedRecording(project, t0: t0, pauseAt: 0.5, resumeAt: nil)
    #expect(summary.error == nil)
    #expect(summary.pauses == [(t0 + 0.495)..<(t0 + 2)])  // a pausa aberta fecha ao parar, para os eventos dela saírem
    #expect(abs(try await AVURLAsset(url: project.screenURL).load(.duration).seconds - 0.495) < 0.03)
}

// MARK: - Coordenadas

@Test func coordenadasNaTelaInteira() {
    // Tela secundária à direita da principal (1440x900), com origem do AppKit embaixo.
    let display = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
    let mouse = CaptureArea.global(appKit: CGPoint(x: 1440 + 960, y: 900 - 270), primaryHeight: 900)
    #expect(mouse == CGPoint(x: 2400, y: 270))
    #expect(CaptureArea(display).normalize(mouse) == CGPoint(x: 0.5, y: 0.25))
}

@Test func coordenadasSeguemAJanelaQueSeMove() {
    let window = CaptureArea(CGRect(x: 100, y: 100, width: 400, height: 300))
    let mouse = CGPoint(x: 300, y: 250)
    #expect(window.normalize(mouse) == CGPoint(x: 0.5, y: 0.5))
    window.current = CGRect(x: 200, y: 100, width: 400, height: 300)  // como vem do screenRect do frame
    #expect(window.normalize(mouse) == CGPoint(x: 0.25, y: 0.5))
}

// MARK: - Arquivos

@Test func gravacaoSinteticaGeraArquivosAlinhados() async throws {
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    let t0 = 5_000.0

    let summary = try await syntheticRecording(project, t0: t0)
    #expect(summary.error == nil)
    #expect(summary.start == time(t0))
    #expect(summary.systemAudio && summary.microphone && summary.camera)

    let screen = AVURLAsset(url: project.screenURL)
    #expect(abs(try await screen.load(.duration).seconds - 2) < 0.02)
    let video = try #require(try await screen.loadTracks(withMediaType: .video).first)
    // O último frame se estende até o fim: o vídeo não termina antes do clique em parar.
    #expect(abs(try await video.load(.timeRange).duration.seconds - 2) < 0.02)
    #expect(try await video.load(.naturalSize) == CGSize(width: 320, height: 240))
    #expect(try await screen.loadTracks(withMediaType: .audio).count == 1)

    let camera = AVURLAsset(url: project.cameraURL)
    #expect(try await camera.load(.isPlayable))
    #expect(abs(try await camera.load(.duration).seconds - 2) < 0.05)
    let microphone = AVURLAsset(url: project.microphoneURL)
    #expect(try await microphone.load(.isPlayable))
    #expect(try await microphone.loadTracks(withMediaType: .audio).count == 1)
}

@Test func semFramesNaoSobraArquivo() async throws {
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    let writers = try RecordingWriters(project: project, width: 320, height: 240, systemAudio: false, queue: DispatchQueue(label: "teste"))
    writers.appendScreen(try screenFrame(at: 1, status: .idle))
    let summary = await finish(writers, at: 2)
    #expect(summary.start == nil && summary.error != nil)
    #expect(!FileManager.default.fileExists(atPath: project.screenURL.path))
    await #expect(throws: FocaError.self) {
        try await RecordingSession.save(project, summary: summary, events: [], cursors: [], createdAt: .now, pixelsPerPoint: 2, hasDesktop: true)
    }
}

@Test func audioDoSistemaSemAmostrasNaoEstragaOVideo() async throws {
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    let writers = try RecordingWriters(project: project, width: 320, height: 240, systemAudio: true, queue: DispatchQueue(label: "teste"))
    writers.appendScreen(try screenFrame(at: 10))
    writers.appendScreen(try screenFrame(at: 10.5))
    writers.appendScreen(try screenFrame(at: 10.6, status: .idle))
    let summary = await finish(writers, at: 11)
    #expect(summary.error == nil && !summary.systemAudio && !summary.microphone && !summary.camera)
    #expect(abs(try await AVURLAsset(url: project.screenURL).load(.duration).seconds - 1) < 0.02)
}

/// O fone Bluetooth em chamada entrega a voz a 8, 16 ou 24 kHz.
@Test(arguments: [8_000.0, 16_000, 24_000, 48_000])
func vozGravaNaTaxaDoMicrofone(rate: Double) async throws {
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    let writers = try RecordingWriters(project: project, width: 320, height: 240, systemAudio: false, queue: DispatchQueue(label: "teste"))
    for i in 0..<30 {
        let t = 10 + Double(i) / 30
        writers.appendScreen(try screenFrame(at: t))
        writers.appendMicrophone(try audioBuffer(at: t, frames: Int(rate / 30), rate: rate, channels: 1, level: 0.1))
        try await Task.sleep(for: .milliseconds(3))
    }
    #expect(writers.lastMicrophoneSound != nil)
    let summary = await finish(writers, at: 11)
    #expect(summary.microphone)
    #expect(try await AVURLAsset(url: project.microphoneURL).load(.duration).seconds > 0.8)
}

@Test func vozQueNaoVaiParaOArquivoContaComoMuda() throws {
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    let writers = try RecordingWriters(project: project, width: 320, height: 240, systemAudio: false, queue: DispatchQueue(label: "teste"))
    try Data().write(to: project.microphoneURL)  // o escritor não abre por cima de um arquivo que já existe
    writers.appendScreen(try screenFrame(at: 10))
    for i in 0..<3 { writers.appendMicrophone(try audioBuffer(at: 10 + Double(i) / 30, frames: 1600, channels: 1, level: 0.1)) }
    #expect(writers.lastMicrophoneSound == nil)
}

@Test func eventosEInfoSalvosAoParar() async throws {
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    let t0 = 7_000.0
    let summary = try await syntheticRecording(project, t0: t0)
    let cursors = CursorStore(folder: project.cursorsFolder)
    let arrow = try cursors.id(for: square(.black), hotSpot: CGPoint(x: 1, y: 1))
    let raw = [
        InputEvent(t: t0 - 1, x: 0.5, y: 0.5, kind: .move),
        InputEvent(t: t0 - 1, x: 0.5, y: 0.5, kind: .cursor, cursor: arrow),
        InputEvent(t: t0 + 0.5, x: 0.6, y: 0.4, kind: .down),
        InputEvent(t: t0 + 0.6, x: 0.6, y: 0.4, kind: .up),
    ]
    let created = Date(timeIntervalSince1970: 1_800_000_000)
    try await RecordingSession.save(project, summary: summary, events: raw, cursors: cursors.images,
                                    createdAt: created, pixelsPerPoint: 2, hasDesktop: true)

    let info = try project.loadInfo()
    #expect(abs(info.duration - 2) < 0.02, "duração \(info.duration)")
    #expect(info.pixelWidth == 320 && info.pixelHeight == 240 && info.pixelsPerPoint == 2)
    #expect(info.hasSystemAudio && info.hasMicrophone && info.hasCamera)
    #expect(info.createdAt == created)
    #expect(info.cursors.map(\.id) == [arrow])
    let events = try project.loadEvents()
    #expect(events.map(\.kind) == [.cursor, .move, .down, .up])
    #expect(zip(events.map(\.t), [0, 0, 0.5, 0.6]).allSatisfy { abs($0 - $1) < 1e-6 })
    #expect(Library.projects(in: project.folder.deletingLastPathComponent()) == [project])
}

// MARK: - Cursores

private func square(_ color: NSColor, size: CGFloat = 16) -> NSImage {
    NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
        color.setFill()
        rect.fill()
        return true
    }
}

@Test func cursoresRepetidosSaoSalvosUmaVez() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "foca-cursores-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = CursorStore(folder: folder)

    let first = try store.id(for: square(.black), hotSpot: CGPoint(x: 2, y: 3))
    let again = try store.id(for: square(.black), hotSpot: CGPoint(x: 2, y: 3))  // outro objeto, mesma imagem
    let otherHotspot = try store.id(for: square(.black), hotSpot: CGPoint(x: 8, y: 8))
    let otherImage = try store.id(for: square(.white), hotSpot: CGPoint(x: 2, y: 3))
    #expect(first == again)
    #expect(Set([first, otherHotspot, otherImage]).count == 3)
    #expect(store.images.count == 3)
    #expect(store.images[0] == CursorImage(id: first, width: 16, height: 16, hotspotX: 2, hotspotY: 3))

    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    #expect(files == [first, otherHotspot, otherImage].map { "\($0).png" }.sorted())
    // Imagem vetorial sai em 2x, para ficar nítida em tela Retina.
    let png = try #require(NSBitmapImageRep(data: Data(contentsOf: folder.appending(path: "\(first).png"))))
    #expect(png.pixelsWide == 32 && png.pixelsHigh == 32)
    // E o desenho ocupa os 32 px, não 16 px num canto (o cursor saía com 1/escala do tamanho).
    #expect((png.colorAt(x: 31, y: 0)?.alphaComponent ?? 0) > 0.9)
    #expect((png.colorAt(x: 0, y: 31)?.alphaComponent ?? 0) > 0.9)
}

@MainActor
@Test func cursorDoSistemaESalvoNitido() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "foca-seta-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = CursorStore(folder: folder)
    // A seta (NSCursor.arrow) vem vazia fora de um app; a mão passa pelo mesmo caminho.
    let arrow = NSCursor.pointingHand
    let id = try store.id(for: arrow.image, hotSpot: arrow.hotSpot)
    let png = try #require(NSBitmapImageRep(data: Data(contentsOf: folder.appending(path: "\(id).png"))))
    // O desenho tem que ocupar a imagem na escala dela, não 1/escala num canto: medimos a altura do que aparece.
    var top = png.pixelsHigh, bottom = -1
    for y in 0..<png.pixelsHigh { for x in 0..<png.pixelsWide where (png.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.1 {
        top = min(top, y); bottom = max(bottom, y) } }
    let scale = Double(png.pixelsHigh) / arrow.image.size.height
    #expect(Double(bottom - top + 1) > arrow.image.size.height * scale * 0.3, "desenho de \(bottom - top + 1) px numa imagem de \(png.pixelsHigh)")
}


@Test func soACameraGravaOsQuadrosDelaComoOVideoPrincipal() async throws {
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    // Sem tamanho: o vídeo nasce com o do primeiro quadro, seja qual for o formato que o aparelho entrega.
    let writers = try RecordingWriters(project: project, width: nil, height: nil, systemAudio: false, queue: DispatchQueue(label: "teste"))
    // Quadros da câmera não trazem o status do ScreenCaptureKit; appendScreen os descartaria.
    for i in 0..<30 {
        let frame = try screenFrame(at: 1 + Double(i) / 30, width: 640, height: 360)
        let attachments = try #require(CMSampleBufferGetSampleAttachmentsArray(frame, createIfNecessary: false))
        CFDictionaryRemoveAllValues(unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self))
        writers.appendFrame(frame)
    }
    let summary = await finish(writers, at: 2)
    #expect(summary.error == nil && summary.start == time(1))
    let track = try #require(try await AVURLAsset(url: project.screenURL).loadTracks(withMediaType: .video).first)
    #expect(try await track.load(.naturalSize) == CGSize(width: 640, height: 360))
}

@MainActor
@Test func janelaExcluidaFicaForaDoFiltroMesmoAntesDeAparecerEComOFocaVisivel() async throws {
    let normal = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 120), styleMask: .borderless,
                          backing: .buffered, defer: false)
    let mirror = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 120, height: 120),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    normal.isReleasedWhenClosed = false
    mirror.isReleasedWhenClosed = false
    mirror.sharingType = .none
    defer { normal.close(); mirror.close() }

    // Antes de mostrar (como na contagem regressiva), o ID já existe no WindowServer e no SCShareableContent.
    let mirrorID = CGWindowID(mirror.windowNumber)
    let normalID = CGWindowID(normal.windowNumber)
    let content = try await SCShareableContent.currentProcess
    let excluded = CaptureEngine.excludedWindows(in: content.windows, alwaysExcluding: [mirrorID]).map(\.windowID)
    #expect(excluded == [mirrorID])
    #expect(!excluded.contains(normalID))

    if let display = content.displays.first {
        let filter = CaptureEngine.displayFilter(display: display, content: content, alwaysExcluding: [mirrorID])
        #expect(filter(false).style == .display)
        #expect(filter(true).style == .display)
    }

    // Depois que aparece e some, o ID continua o mesmo que já estava excluído no filtro.
    mirror.orderFrontRegardless()
    #expect(CGWindowID(mirror.windowNumber) == mirrorID)
    mirror.orderOut(nil)
    #expect(CGWindowID(mirror.windowNumber) == mirrorID)
}

@MainActor
@Test func mouseNasJanelasDoProprioFocaEntraNoRastro() throws {
    // Gravando o editor do Foca, o cursor ficava parado: só os eventos dos outros apps eram registrados.
    _ = NSApplication.shared
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let area = CaptureArea(CGRect(x: 0, y: 0, width: 4000, height: 4000))
    let recorder = EventRecorder(area: area, cursorsFolder: folder)
    recorder.start()
    let t = ProcessInfo.processInfo.systemUptime + 1000  // um instante que só este evento tem
    let event = try #require(NSEvent.mouseEvent(with: .mouseMoved, location: .zero, modifierFlags: [], timestamp: t,
                                                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
    NSApp.sendEvent(event)  // o monitor local vê o evento no despacho, como no laço do app
    let events = recorder.stop()
    #expect(events.contains { $0.kind == .move && abs($0.t - t) < 0.001 })
}

// MARK: - Nunca perder uma gravação

/// Uma gravação curta e leve (6 quadros, com som do sistema, microfone e câmera) que termina em `t0 + 0,5`: só o necessário
/// para ter os arquivos, sem pesar na codificação em tempo real dos outros testes que rodam juntos.
private func shortRecording(_ project: Project, t0: Double) async throws -> RecordingWriters.Summary {
    let writers = try RecordingWriters(project: project, width: 160, height: 120, systemAudio: true, queue: DispatchQueue(label: "teste"))
    for i in 0..<6 {
        let t = t0 + Double(i) / 30
        writers.appendScreen(try screenFrame(at: t, width: 160, height: 120))
        writers.appendSystemAudio(try audioBuffer(at: t))
        writers.appendMicrophone(try audioBuffer(at: t, frames: 1470, rate: 44_100, channels: 1))
        writers.appendCamera(try screenFrame(at: t + 0.01, width: 160, height: 120))
        try await Task.sleep(for: .milliseconds(3))
    }
    return await finish(writers, at: t0 + 0.5)
}

@Test func gravacaoCortadaNoMeioAindaAbreAteOUltimoFragmento() async throws {
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    let writers = try RecordingWriters(project: project, width: 320, height: 240, systemAudio: true, queue: DispatchQueue(label: "teste"))
    let t0 = 5_000.0
    for i in 0..<90 {  // 3 s de mídia: passa do intervalo de fragmento (2 s)
        let t = t0 + Double(i) / 30
        writers.appendScreen(try screenFrame(at: t))
        writers.appendSystemAudio(try audioBuffer(at: t, frames: 1600, rate: 48_000, level: 0.1))
        writers.appendMicrophone(try audioBuffer(at: t, frames: 1470, rate: 44_100, channels: 1, level: 0.1))
        try await Task.sleep(for: .milliseconds(3))
    }
    // Sem `finish`: é o app que caiu. O escritor grava os fragmentos em segundo plano; espera o primeiro chegar ao disco.
    func duration(_ url: URL) async -> Double { (try? await AVURLAsset(url: url).load(.duration).seconds) ?? 0 }
    var screen = 0.0, microphone = 0.0
    for _ in 0..<40 where screen <= 0 || microphone <= 0 {
        try await Task.sleep(for: .milliseconds(100))
        screen = await duration(project.screenURL)
        microphone = await duration(project.microphoneURL)
    }
    #expect(screen > 0 && microphone > 0)
}

@Test func microfoneMudoSoDepoisDeTresSegundosSemSomForaDePausa() {
    let silent = { (last: Double?, since: Double, now: Double, paused: Bool) in
        RecordingSession.isQuiet(last: last, since: since, now: now, paused: paused)
    }
    #expect(!silent(nil, 100, 102.9, false))   // ainda dentro dos 3 s do começo
    #expect(silent(nil, 100, 103, false))       // nunca houve som
    #expect(!silent(110, 100, 112, false))      // a pausa de fala é curta
    #expect(silent(110, 100, 113.5, false))
    #expect(!silent(nil, 100, 200, true))       // pausado não é mudo
    #expect(!silent(50, 200, 202, false))       // voltou de uma pausa em 200: o relógio recomeça ali
    #expect(silent(50, 200, 203, false))
}

@Test func picoDoMicrofoneLeFloat32EInt16() throws {
    #expect(RecordingWriters.peak(try audioBuffer(at: 0)) <= RecordingWriters.silenceFloor)
    #expect(abs(RecordingWriters.peak(try audioBuffer(at: 0, level: 0.25)) - 0.25) < 1e-6)
    let quiet = try audioBuffer(at: 0, channels: 1, level: 0.00001, int16: true)  // −100 dBFS: menos que 1 do Int16
    #expect(RecordingWriters.peak(quiet) <= RecordingWriters.silenceFloor)
    #expect(abs(RecordingWriters.peak(try audioBuffer(at: 0, channels: 1, level: 0.5, int16: true)) - 0.5) < 1e-3)
}

@Test func gravarExigeDoisGigabytesLivres() {
    #expect(RecordingSession.spaceError(available: 1_200_000_000) != nil)
    #expect(RecordingSession.spaceError(available: 1_999_999_999) != nil)
    #expect(RecordingSession.spaceError(available: 2_000_000_000) == nil)
}

@Test func espacoEmExFATUsaAMedidaSimples() {
    #expect(RecordingSession.freeSpace(important: 0, plain: 3_200_000_000) == 3_200_000_000)  // HD externo: o macOS responde 0
    #expect(RecordingSession.freeSpace(important: 9_000_000_000, plain: 1_000_000_000) == 9_000_000_000)  // APFS: conta o que dá para liberar
    #expect(RecordingSession.freeSpace(important: 0, plain: 0) == 0)  // cheio de verdade continua cheio
    #expect(RecordingSession.freeSpace(important: nil, plain: nil) == nil)
}

@Test func cameraContaSoOQuadroQueFoiParaOArquivo() throws {
    for works in [true, false] {
        let project = try temporaryProject()
        defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
        let writers = try RecordingWriters(project: project, width: 320, height: 240, systemAudio: false, queue: DispatchQueue(label: "teste"))
        if !works { try Data().write(to: project.cameraURL) }  // o escritor não abre por cima de um arquivo que já existe
        writers.appendScreen(try screenFrame(at: 10))
        #expect(writers.lastCameraImage == nil)
        writers.appendCamera(try screenFrame(at: 10.1, width: 640, height: 360))
        #expect((writers.lastCameraImage != nil) == works)
    }
}

@Test func notificacoesSaoDoCentroDeNotificacoes() {
    #expect(CaptureEngine.isNotificationCenter(bundleID: "com.apple.notificationcenterui"))
    #expect(!CaptureEngine.isNotificationCenter(bundleID: "com.apple.finder") && !CaptureEngine.isNotificationCenter(bundleID: nil))
}

@Test func qualidadeMaximaDaTelaPreservaSRGBEATransparencia() throws {
    for alpha in [false, true] {
        for maximum in [false, true] {
            let settings = RecordingWriters.screenSettings(width: 1920, height: 1080, alpha: alpha, maximumQuality: maximum)
            let compression = try #require(settings[AVVideoCompressionPropertiesKey] as? [String: Any])
            let colors = try #require(settings[AVVideoColorPropertiesKey] as? [String: String])
            #expect(settings[AVVideoCodecKey] as? AVVideoCodecType == (alpha ? .hevcWithAlpha : .hevc))
            #expect(compression[AVVideoAverageBitRateKey] as? Int == (maximum ? 37_324_800 : 12_441_600))
            #expect(colors[AVVideoTransferFunctionKey] == (maximum ? AVVideoTransferFunction_IEC_sRGB : AVVideoTransferFunction_ITU_R_709_2))
        }
    }
}

@Test func camera1080pGastaMaisBitrateQue720p() throws {
    func bitrate(_ w: Int, _ h: Int) throws -> Int {
        let compression = try #require(RecordingWriters.cameraSettings(width: w, height: h)[AVVideoCompressionPropertiesKey] as? [String: Any])
        return try #require(compression[AVVideoAverageBitRateKey] as? Int)
    }
    #expect(try bitrate(1920, 1080) > 8_000_000)
    #expect(try bitrate(1280, 720) == 4_000_000)
}

@Test func eventosParciaisSeAlinhamComAsPausasDoManifesto() throws {
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    var manifest = PartialRecording(createdAt: Date(timeIntervalSince1970: 1_800_000_000), kind: .screen, pixelsPerPoint: 2,
                                    hasDesktop: false, displaySize: nil, start: 100)
    manifest.pauses = [110..<112]
    manifest.openPause = 120  // o app caiu pausado: tudo dali em diante sai
    try project.save(manifest)
    #expect(try project.loadPartial() == manifest)

    // O diário tem a última linha cortada pela queda.
    let lines = [InputEvent(t: 105, x: 0.1, y: 0.1, kind: .move), InputEvent(t: 111, x: 0.2, y: 0.2, kind: .key),
                 InputEvent(t: 115, x: 0.3, y: 0.3, kind: .key), InputEvent(t: 121, x: 0.4, y: 0.4, kind: .key)]
        .map { String(decoding: try! JSONEncoder().encode($0), as: UTF8.self) }
    try (lines.joined(separator: "\n") + "\n{\"t\":130,\"x\":0.5").write(to: project.partialEventsURL, atomically: true, encoding: .utf8)
    let events = project.loadPartialEvents()
    #expect(events.count == 4)

    let aligned = EventRecorder.align(EventRecorder.closingPauses(events, pauses: manifest.allPauses), start: manifest.start)
    #expect(aligned.map(\.kind) == [.move, .key])  // o de dentro da pausa fechada e o de depois da aberta saem
    #expect(zip(aligned.map(\.t), [5, 13]).allSatisfy { abs($0 - $1) < 1e-9 })  // 105 - 100 = 5, e 115 - 100 - 2 de pausa
}

@Test func gravacaoInterrompidaVoltaComEventosAlinhados() async throws {
    let project = try temporaryProject()
    let library = project.folder.deletingLastPathComponent()
    defer { try? FileManager.default.removeItem(at: library) }
    let t0 = 8_000.0
    // Os arquivos de mídia existem, mas o app caiu antes do `recording.json`: só há o manifesto e o diário.
    _ = try await shortRecording(project, t0: t0)
    var manifest = PartialRecording(createdAt: Date(timeIntervalSince1970: 1_800_000_000), kind: .screen, pixelsPerPoint: 2,
                                    hasDesktop: true, displaySize: nil, start: t0)
    manifest.maximumQuality = true
    manifest.marks = [RecordingMark(t: 0.1, text: "Abrir"), RecordingMark(t: 99, text: "Além do arquivo recuperado")]
    manifest.cursors = [CursorImage(id: "seta", width: 12, height: 16, hotspotX: 1, hotspotY: 1)]
    try project.save(manifest)
    let journal = [InputEvent(t: t0 + 0.5, x: 0.6, y: 0.4, kind: .down), InputEvent(t: t0 + 0.6, x: 0.6, y: 0.4, kind: .up)]
        .map { String(decoding: try! JSONEncoder().encode($0), as: UTF8.self) }
    try (journal.joined(separator: "\n") + "\n").write(to: project.partialEventsURL, atomically: true, encoding: .utf8)
    #expect(Library.interrupted(in: library) == [project] && Library.projects(in: library).isEmpty)

    #expect(await RecordingSession.recoverInterrupted(in: library) == 1)
    let info = try project.loadInfo()
    #expect(info.duration > 0.2 && info.hasSystemAudio && info.hasMicrophone && info.hasCamera)
    #expect(info.createdAt == manifest.createdAt && info.cursors.map(\.id) == ["seta"])
    #expect(info.maximumQuality)
    #expect(info.marks == [RecordingMark(t: 0.1, text: "Abrir")])
    #expect(Edits.initial(info: info, events: []).markers == [0.1])
    #expect(zip(try project.loadEvents().map(\.t), [0.5, 0.6]).allSatisfy { abs($0 - $1) < 1e-6 })
    #expect(!FileManager.default.fileExists(atPath: project.partialInfoURL.path))
    #expect(!FileManager.default.fileExists(atPath: project.partialEventsURL.path))
    #expect(Library.interrupted(in: library).isEmpty && Library.projects(in: library) == [project])
}

@Test func gravacaoSemVideoQueAbreFicaComoEstaNaRecuperacao() async throws {
    let project = try temporaryProject()
    let library = project.folder.deletingLastPathComponent()
    defer { try? FileManager.default.removeItem(at: library) }
    try project.save(PartialRecording(createdAt: .now, kind: .screen, pixelsPerPoint: 2, hasDesktop: true, displaySize: nil, start: 1))
    try Data("não é um filme".utf8).write(to: project.screenURL)
    #expect(await RecordingSession.recoverInterrupted(in: library) == 0)
    #expect(FileManager.default.fileExists(atPath: project.screenURL.path) && FileManager.default.fileExists(atPath: project.partialInfoURL.path))
}

@Test func salvaMesmoComErroDoEscritorSeOVideoAbreEApagaOOpcionalQueNaoAbre() async throws {
    // Disco cheio no fim: o escritor acusa erro, mas o fragmentado abre. Antes a gravação inteira era apagada.
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    var summary = try await shortRecording(project, t0: 8_500)
    summary.error = "No space left on device"
    summary.microphone = false  // o escritor do microfone não fechou, mas o arquivo abre
    summary.camera = false      // o da câmera não fechou e o arquivo ficou ilegível
    try Data("lixo".utf8).write(to: project.cameraURL)
    try await RecordingSession.save(project, summary: summary, events: [], cursors: [], createdAt: .now, pixelsPerPoint: 2, hasDesktop: true)
    let info = try project.loadInfo()
    #expect(info.duration > 0.2 && info.hasMicrophone && !info.hasCamera)
    #expect(!FileManager.default.fileExists(atPath: project.cameraURL.path))
}

// MARK: - Teclas

@Test func teclaGravadaGuardaORotuloEOsModificadoresNaOrdemDoMacOS() {
    func key(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags = [], repeating: Bool = false, secure: Bool = false) -> String? {
        EventRecorder.key(keyCode: code, characters: characters, flags: flags, repeating: repeating, secure: secure)
            .map { $0.label + "|" + ($0.modifiers ?? "-") }
    }
    #expect(key(40, "k", [.command]) == "K|⌘")
    #expect(key(40, "k", [.command, .option, .shift, .control]) == "K|⌃⌥⇧⌘")
    #expect(key(0, "a") == "a|-")
    #expect(key(0, "bloco inserido") == nil)
    #expect(key(0, "A", [.shift, .capsLock]) == "A|⇧")  // caps lock não é modificador de atalho
    #expect(key(123, "\u{F702}", [.function, .numericPad]) == "←|-")  // setas trazem flags que o macOS acrescenta
    #expect(key(36, "\r") == "↩|-" && key(53, "\u{1B}") == "⎋|-" && key(49, " ") == "␣|-" && key(96, "\u{F708}") == "F5|-")
    #expect(key(0, "a", repeating: true) == nil)  // tecla segurada: só o primeiro apertar
    #expect(key(0, "a", secure: true) == nil && key(40, "k", [.command], secure: true) == nil)  // campo de senha: nada
}

@Test func teclasDoDiarioParcialLevamORotuloEGravacaoAntigaSemEleContinuaAbrindo() throws {
    let event = InputEvent(t: 3, x: 0.5, y: 0.5, kind: .key, keyLabel: "K", modifiers: "⌘")
    #expect(try JSONDecoder().decode(InputEvent.self, from: JSONEncoder().encode(event)) == event)
    let old = try JSONDecoder().decode(InputEvent.self, from: Data(#"{"t":3,"x":0.5,"y":0.5,"kind":"key"}"#.utf8))
    #expect(old.keyLabel == nil && old.modifiers == nil)
    // O que não tem rótulo (senha, antigo) não ganha modificador à toa: sai do JSON.
    let plain = String(decoding: try JSONEncoder().encode(InputEvent(t: 3, x: 0.5, y: 0.5, kind: .key)), as: UTF8.self)
    #expect(!plain.contains("keyLabel") && !plain.contains("modifiers"))
}

@Test func previaMantemUltimoQuadroAceitoEDescontaPausas() async throws {
    let project = try temporaryProject()
    defer { try? FileManager.default.removeItem(at: project.folder.deletingLastPathComponent()) }
    let writers = try RecordingWriters(project: project, width: 320, height: 240, systemAudio: false, queue: DispatchQueue(label: "previa"))
    writers.appendScreen(try screenFrame(at: 10, status: .idle))
    #expect(writers.preview() == nil)
    writers.appendScreen(try screenFrame(at: 11))
    let frame = try #require(writers.preview())
    #expect(frame.time == 0 && frame.image.extent.size == CGSize(width: 320, height: 240))
    writers.pause(at: time(12))
    writers.appendScreen(try screenFrame(at: 13))
    #expect(writers.preview()?.time == 0)
    writers.resume(at: time(15))
    #expect(writers.preview()?.time == 1)
    // Sob carga o codificador pode recusar o quadro seguinte à retomada.
    let next = try screenFrame(at: 16)
    let deadline = ContinuousClock.now + .seconds(1)
    repeat {
        try await Task.sleep(for: .milliseconds(5))
        writers.appendScreen(next)
    } while writers.preview()?.time == 1 && ContinuousClock.now < deadline
    #expect(writers.preview()?.time == 2)
    writers.appendScreen(try screenFrame(at: 17, status: .idle))
    #expect(writers.preview()?.time == 2)
    _ = await finish(writers, at: 18)
    #expect(writers.preview() == nil)
}

@Test func avisoDeAtividadeForaExigeDoisCliquesRecentesSemCliqueDentro() {
    let first = InputEvent(t: 2, x: -0.3, y: 0, kind: .down)
    let second = InputEvent(t: 3, x: 1.2, y: 0, kind: .down)
    let inside = InputEvent(t: 4, x: 0.2, y: 0.3, kind: .down)
    #expect(!EventRecorder.activityOutside([first], since: 1))
    #expect(EventRecorder.activityOutside([first, second], since: 1))
    #expect(!EventRecorder.activityOutside([first, second], since: 2.5))
    #expect(!EventRecorder.activityOutside([first, second, inside], since: 1))
}

@Test func contagemEsperaAJanelaMasComecaLogoNaTelaInteira() {
    #expect(!RecordingConfig(target: .window(151)).startsCountdownDuringSetup)
    #expect(RecordingConfig(target: .display(1)).startsCountdownDuringSetup)
    #expect(RecordingConfig(target: .camera).startsCountdownDuringSetup)
    #expect(!RecordingConfig(target: .display(1), countdown: 0).startsCountdownDuringSetup)
}

@Test func organizadorVisualDistingueAMiniaturaDeUmaJanelaPequena() {
    let strip = CGRect(x: 16, y: 478, width: 148, height: 161)
    #expect(StageManager.isThumbnail(strip, overlays: [strip]))
    #expect(StageManager.isThumbnail(strip.insetBy(dx: 10, dy: 5), overlays: [strip]))
    #expect(!StageManager.isThumbnail(strip, overlays: []))
    #expect(!StageManager.isThumbnail(strip.offsetBy(dx: 80, dy: 0), overlays: [strip]))
    #expect(!StageManager.isThumbnail(CGRect(x: 0, y: 32, width: 1275, height: 924), overlays: [strip]))
}

@Test func janelaGravadaFiltraEventosDeOutraJanelaOuProcesso() {
    let area = CaptureArea(CGRect(x: -1280, y: 608, width: 1280, height: 800), window: (42, 71))
    #expect(area.accepts(pid: 71, windowID: 42))
    #expect(area.accepts(pid: 71, windowID: 0))  // tecla sem número de janela
    #expect(area.accepts(pid: 0, windowID: 42))
    #expect(!area.accepts(pid: 0, windowID: 0))
    #expect(!area.accepts(pid: 71, windowID: 43))
    #expect(!area.accepts(pid: 72, windowID: 42))
    #expect(area.normalize(CGPoint(x: -1067, y: 748)) == CGPoint(x: 213.0 / 1280, y: 140.0 / 800))
}

@Test func marcaDescontaAsPausasDesdeOPrimeiroQuadro() throws {
    let manifest = PartialRecording(createdAt: .now, kind: .window, pixelsPerPoint: 2, hasDesktop: true,
                                    displaySize: nil, start: 100, pauses: [101..<103, 106..<109])
    #expect(manifest.markTime(at: 111) == 6)
    let old = try JSONDecoder().decode(PartialRecording.self, from: JSONEncoder().encode(manifest))
    #expect(old.marks == nil)
}
