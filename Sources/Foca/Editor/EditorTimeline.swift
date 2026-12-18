import SwiftUI

/// Linha do tempo em tempo editado: régua, miniaturas, trechos e zooms. Ampliável com ⌘+/⌘− ou
/// pinça, rolável na horizontal.
struct EditorTimeline: View {
    let model: EditorModel
    let info: RecordingInfo
    /// O que está à vista, exato a cada passo da rolagem; só a régua, a agulha e os rótulos leem isso enquanto rola.
    @State private var viewport = TimelineViewport()
    /// O que as faixas desenham: a vista com uma largura de folga de cada lado. Só muda quando a rolagem sai dela: mudar
    /// a cada passo redesenhava miniaturas, ondas e blocos de todas as faixas e travava o trackpad.
    @State private var window = CGRect.zero
    @State private var width = 0.0  // largura da vista; muda só ao redimensionar
    /// Zoom pela roda ou pela pinça: o tempo que fica parado sob o ponteiro, onde ele está na tela e quando foi o passo.
    /// Nos passos seguintes o tempo vem daqui, não da vista: ela só se atualiza depois de rolar, e lida a cada um dos
    /// ~120 passos por segundo do trackpad fazia o ponto sob o mouse andar segundos.
    @State private var anchor: (time: Double, screen: Double, at: Date)?
    @State private var position = ScrollPosition(edge: .leading)
    @State private var filmstrip = Filmstrip()
    @State private var cameraFilmstrip = Filmstrip()
    @State private var markerCache = MarkerCache()
    @State private var pinchStart: Double?
    @State private var dropping: Double?  // x de um arquivo sendo arrastado fora das faixas de Áudio
    /// Rolando (trackpad, barra ou rolagem automática): o conteúdo anda sob o mouse parado, e o skim pediria um quadro a
    /// cada passo.
    @State private var scrolling = false
    /// Mouse sobre a linha do tempo: só assim ela pega a roda e o trackpad. O monitor ouve a janela inteira, e o
    /// retângulo da vista de AppKit não servia para saber: o arrasto lateral em outro painel rolava a linha do tempo e os
    /// passos da rolagem vertical do inspetor sumiam.
    @AppStorage("editor.timelineHeight") private var panelHeight = EditorContent.standardTimeline
    @State private var pointerOver = false
    @AppStorage(Self.thumbnailsKey) private var showsThumbnails = true

    static let thumbnailsKey = "editor.showThumbnails"

    /// O que a faixa de trechos monta com a vista em `rect`: ela e pelo menos meia largura de folga de cada lado, presa a
    /// uma grade de um oitavo da largura. Muda a cada oitavo de tela rolado, e os grupos de trechos entram um por vez; todos
    /// na troca da janela grande, de uma vez, travavam a rolagem.
    nonisolated static func nearWindow(_ rect: CGRect) -> CGRect {
        let grid = max(rect.width / 8, 1)
        return CGRect(x: (rect.minX / grid).rounded(.down) * grid - rect.width / 2, y: rect.minY, width: rect.width * 2 + grid, height: rect.height)
    }
    // Mais altas que as de antes (44 e 28): o dono achava as faixas estreitas para trabalhar; 66 e 42 ficaram altas demais.
    static let filmHeight = 56.0
    static let laneHeight = 36.0  // zoom, legenda e áudio

    /// A altura que a régua, as faixas (`lanes`: as além da de Gravação) e a rolagem para o lado ocupam: o painel não
    /// estica além disso, que seria só vazio. A rolagem para o lado conta mesmo escondida (vídeo inteiro à vista): senão
    /// o painel mudaria de altura no meio da pinça.
    static func contentHeight(lanes: Int) -> Double {
        8 + 20 + 2 + filmHeight + Double(lanes) * (6 + laneHeight) + 8 + 20
    }

    var body: some View {
        let duration = model.duration
        let pps = fitPPS * model.timelineZoom
        // Régua, cabeça e a rolagem para o lado ficam fixas; com mais faixas do que cabem, elas rolam na vertical.
        let labels = TrackLabels.width
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Color.clear.frame(width: labels + 1)  // a coluna dos nomes + 1 do divisor
                ruler(duration: duration, pps: pps)
            }
            .frame(height: 20)
            .padding(.top, 8)
            ScrollView(.vertical) {
                HStack(spacing: 0) {
                    TrackLabels(model: model, showsCamera: showsCamera, filmHeight: Self.filmHeight, showsCaptions: showsCaptions)
                        .frame(width: labels)
                    Rectangle()
                        .fill(Design.Surface.divider)
                        .frame(width: 1)
                    scroller(duration: duration, pps: pps)
                        .padding(.horizontal, 8)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            // Só a vertical: a rolagem para o lado esmaeceria a agulha e as alças dos trechos, e a régua fixa não esmaece junto.
            .softScrollEdge()
            // A rolagem para o lado fica embaixo e fixa, fora da rolagem das faixas: é onde os editores de vídeo a põem.
            if model.timelineZoom > 1 {
                TimelineOverview(model: model, viewport: viewport, pps: pps) { x in
                    viewport.lastUserScroll = .now
                    position.scrollTo(x: x)
                }
                .padding(.leading, labels + 9).padding(.trailing, 8).padding(.bottom, 4)
            }
        }
        // Um arquivo solto fora das faixas de Áudio (na régua, numa faixa ou no vazio embaixo) entra numa faixa nova. O x
        // passa para o conteúdo das faixas: sem a coluna dos nomes, o divisor e o recuo, com o que já rolou.
        .contentShape(Rectangle())
        .onDrop(of: [.fileURL], delegate: AudioDrop(model: model, pps: pps, lane: nil, at: $dropping,
                                                    shift: viewport.rect.minX - labels - 1 - 8))
        // A mesma função sempre: uma nova a cada redesenho refazia todas as alças de todas as faixas.
        .environment(\.timelineEdgeDrag, viewport.edgeDrag)
        .onHover { pointerOver = $0 }
        .onDisappear { filmstrip.release(); cameraFilmstrip.release() }
        .onChange(of: (showsCamera ? 1 : 0) + 1 + (showsCaptions ? 1 : 0) + model.edits.soundLanes.count, initial: true) { old, lanes in
            model.timelineLanes = lanes
            panelHeight = EditorContent.timelineHeight(panelHeight, lanes: old, to: lanes)
        }
    }

    /// Quanto rolar por quadro (pt): até 15 colado na borda, linear nos 100 pt de dentro; `pointer` é x na área visível.
    static func edgeScrollStep(pointer: Double, width: Double) -> Double {
        if pointer < 100 { return -15 * (1 - max(0, pointer) / 100) }
        if pointer > width - 100 { return 15 * (1 - max(0, width - pointer) / 100) }
        return 0
    }

    private func ruler(duration: Double, pps: Double) -> some View {
        let cache = markerCache
        cache.update(model.edits, marks: model.info?.marks ?? [])
        return RulerWithHead(clock: model.clock, pps: pps, viewport: viewport, duration: duration)
            .frame(height: 20)
            .overlay(alignment: .topLeading) { SkimLine(clock: model.clock, pps: pps, viewport: viewport).padding(.top, 9) }
            .overlay(alignment: .bottomLeading) { NarrowSelectionMarks(model: model, pps: pps, viewport: viewport) }
            .overlay(alignment: .topLeading) { RulerMarkers(model: model, cache: cache, revision: cache.revision, pps: pps, viewport: viewport) }
            .contentShape(Rectangle())
            // Clicar ou arrastar na régua leva a agulha junto (com o ímã).
            .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { value in
                let dragging = abs(value.translation.width) > 2
                // O clique vai para o marcador: o botão dele (que só existe sob o mouse) trata; sem botão (a rolagem trouxe
                // o marcador para baixo do mouse parado), aqui. Arrastar a partir dele continua movendo a agulha.
                if !dragging, let marker = cache.marker(at: viewport.rect.minX + value.startLocation.x, pps: pps) {
                    if viewport.marker != marker { model.seek(to: marker) }
                    return
                }
                let x = viewport.rect.minX + value.location.x
                model.scrubSnapped(x / max(pps, 1e-6), pps: pps)
                viewport.edgeDrag(dragging ? x : nil)
            }.onEnded { _ in model.endScrub(); viewport.edgeDrag(nil) })
            .clickable()
            // Na régua também: a linha mostra onde a agulha vai parar antes de clicar ou de pegar a cabeça dela.
            .onContinuousHover { phase in
                viewport.pointerTime = if case .active(let p) = phase { (viewport.rect.minX + p.x) / max(pps, 1e-6) } else { nil }
                let marker: Double? = if case .active(let p) = phase { cache.marker(at: viewport.rect.minX + p.x, pps: pps) } else { nil }
                if viewport.marker != marker { viewport.marker = marker }
                guard !scrolling else { return }
                if case .active = phase, NSEvent.pressedMouseButtons == 0 {
                    model.skim(to: marker ?? viewport.pointerTime)
                } else { model.skim(to: nil) }
            }
            .overlay(alignment: .topLeading) { PlayheadHead(model: model, pps: pps, viewport: viewport) }
            .overlay(alignment: .topLeading) { RangeRuler(model: model, pps: pps, viewport: viewport) }
            .background(RightClickCatcher { model.rangeMenu(at: viewport.pointerTime) })
            .simultaneousGesture(pinch)
            // Sem as faixas embaixo, a régua rola na horizontal (dois dedos) sozinha.
            .background(ScrollWheelCatcher { event, x in wheel(event, x: x, pps: pps, duration: duration, scrollsSideways: true) })
            .padding(.horizontal, 8)
            .clipped()  // a cabeça sai 8 pt para os lados em t = 0 e no fim
    }

    private var showsCamera: Bool { info.hasCamera && info.kind != .camera && model.showsCameraStrip }
    private var showsCaptions: Bool { info.hasMicrophone || model.edits.captions != nil }

    private func scroller(duration: Double, pps: Double) -> some View {
        let timeline = Timeline(keep: model.edits.keep)
        return ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 6) {
                // Gravação: uma faixa só para tela, câmera e os dois sons, em trechos com as miniaturas da tela dentro.
                // Onde a tela está desligada (no trecho, na faixa ou pela câmera automática) aparece a câmera.
                let screenOff = model.edits.offPieces(.screen, hasCamera: info.hasCamera)
                ZStack(alignment: .leading) {
                    ZStack(alignment: .leading) {
                    Group {
                        if showsThumbnails, info.hasCamera, !screenOff.isEmpty {
                            FilmstripRow(filmstrip: cameraFilmstrip, pps: pps, visible: window, width: duration * pps)
                        } else if !screenOff.isEmpty {
                            Design.TrackColor.camera.opacity(0.3)
                        }
                    }
                    .clipShape(Design.shape(Design.Radius.track))
                    // Sem miniaturas, cor lisa.
                    Group {
                        if showsThumbnails {
                            FilmstripRow(filmstrip: filmstrip, pps: pps, visible: window, width: duration * pps)
                        } else {
                            Color.accentColor.opacity(0.3)
                        }
                    }
                    .clipShape(Design.shape(Design.Radius.track))
                    .mask { OffHoles(pieces: screenOff, pps: pps) }
                    }
                    // As miniaturas são uma tira só: recortadas no formato de cada trecho, não aparecem no vão entre eles.
                    .mask { ClipShapes(keep: model.edits.keep, pps: pps) }
                    CameraOnlyPieces(pieces: screenOff, pps: pps)
                    ClipsTrack(model: model, pps: pps, visible: window, thumbnails: showsThumbnails)
                }
                .frame(height: Self.filmHeight)
                .overlay(alignment: .leading) { TrimPreview(model: model, pps: pps, visible: window) }
                .task(id: FilmstripID(url: model.project.screenURL, timeline: timeline, shown: showsThumbnails)) {
                    if showsThumbnails { await filmstrip.load(model.project.screenURL, timeline: timeline, height: Self.filmHeight) }
                }
                .task(id: FilmstripID(url: model.project.cameraURL, timeline: timeline,
                                      shown: showsCamera || (showsThumbnails && info.hasCamera && !screenOff.isEmpty))) {
                    if showsCamera || (showsThumbnails && info.hasCamera && !screenOff.isEmpty) {
                        await cameraFilmstrip.load(model.project.cameraURL, timeline: timeline, height: Self.filmHeight)
                    }
                }
                if showsCamera {
                    FilmstripRow(filmstrip: cameraFilmstrip, pps: pps, visible: window, width: duration * pps)
                        .mask { OffHoles(pieces: model.edits.offPieces(.camera, hasCamera: true), pps: pps) }
                        .background(Design.Surface.well)
                        .clipShape(Design.shape(Design.Radius.clip))
                        .frame(height: Self.laneHeight)
                        .overlay(alignment: .leading) { TrimPreview(model: model, pps: pps, visible: window) }
                        .overlay {
                            Color.clear.contentShape(Rectangle()).clickable()
                                .onTapGesture { point in model.seek(to: point.x / max(pps, 1e-6)) }
                        }
                }
                ZoomTrack(model: model, pps: pps, sourceDuration: info.duration, visible: window)
                    .frame(height: EditorTimeline.laneHeight)
                // O rótulo dela na coluna dos ícones tem a mesma condição, para as duas colunas ficarem alinhadas.
                if showsCaptions {
                    CaptionTrack(model: model, pps: pps, sourceDuration: info.duration, visible: window)
                        .frame(height: EditorTimeline.laneHeight)
                }
                ForEach(model.edits.soundLanes, id: \.self) { lane in
                    MediaTrack(model: model, pps: pps, kind: .audio, lane: lane, visible: window)
                        .frame(height: EditorTimeline.laneHeight)
                }
                // Só com um arquivo sendo arrastado: o ♪ da barra, ⇧⌘I e o clique duplo numa faixa de Áudio fazem o resto.
                if model.draggingFile {
                    AddTrackRow().frame(height: 36)
                }
            }
            .padding(.top, 2)
            .padding(.bottom, 8)
            .frame(width: max(duration * pps, width), alignment: .leading)
            .overlay {
                if model.rangeTool && model.gifWindow == nil {
                    RangeDrag(model: model, pps: pps)
                }
            }
            .coordinateSpace(.named(timelineSpace))
            .onContinuousHover(coordinateSpace: .named(timelineSpace)) { phase in
                viewport.pointerTime = if case .active(let p) = phase { p.x / max(pps, 1e-6) } else { nil }
                guard !scrolling else { return }
                // Botão apertado solta o skim, como o início de um gesto.
                if case .active(let p) = phase, NSEvent.pressedMouseButtons == 0 { model.skim(to: p.x / max(pps, 1e-6)) } else { model.skim(to: nil) }
            }
            // Onde entra o arquivo arrastado fora das faixas de Áudio.
            .overlay(alignment: .topLeading) {
                if let x = dropping {
                    Rectangle().fill(Color.accentColor).frame(width: 1.5).offset(x: x - 0.75).allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topLeading) { GIFWindowOverlay(model: model, pps: pps) }
            .overlay(alignment: .topLeading) { RangeOverlay(model: model, pps: pps, visible: window) }
            .overlay(alignment: .topLeading) { SkimLine(clock: model.clock, pps: pps) }
            .overlay(alignment: .topLeading) { Playhead(model: model, pps: pps) }
            // A guia do ímã: onde o que está sendo arrastado grudou. Por cima da agulha: grudada nela, a guia a cobre.
            .overlay(alignment: .topLeading) {
                if let guide = model.snapGuide {
                    Rectangle()
                        .fill(Design.TrackColor.snapGuide)
                        .frame(width: 2)
                        .offset(x: guide * pps - 1)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .scrollPosition($position)
        // Arrasto da barra de rolagem.
        .onScrollPhaseChange { _, phase in
            if phase == .interacting || phase == .decelerating {
                viewport.lastUserScroll = .now
                anchor = nil  // a pessoa rolou: o tempo guardado já não está sob o ponteiro
            }
            scrolling = phase != .idle
            if scrolling { model.skim(to: nil) }
        }
        .onScrollGeometryChange(for: CGRect.self) { $0.visibleRect } action: { _, rect in
            viewport.rect = rect
            model.timelineVisible = TimeRange(start: rect.minX / max(pps, 1e-6), end: rect.maxX / max(pps, 1e-6))
            // Comparar com `window.width / 3` falhava pelo arredondamento e trocava a janela a cada passo.
            let resized = rect.width != width
            if resized { width = rect.width }
            if resized || rect.minX < window.minX || rect.maxX > window.maxX {
                window = rect.insetBy(dx: -rect.width, dy: 0)
                viewport.window = window
            }
            let near = Self.nearWindow(rect)
            if viewport.near != near { viewport.near = near }
        }
        .environment(viewport)
        .simultaneousGesture(pinch)
        // ⌘ ou ⌥ + roda: zoom do tempo em volta do ponteiro. ⇧ + roda: rola na horizontal.
        .background(ScrollWheelCatcher { event, x in wheel(event, x: x, pps: pps, duration: duration) })
        // Botão direito num bloco: o menu dele, com o que dá para fazer agora.
        .background(RightClickCatcher {
            // Dentro do intervalo vale o menu dele: o do item escolheria o item, e escolher tira o intervalo.
            if let menu = model.rangeMenu(at: viewport.pointerTime) { return menu }
            guard let item = model.hovered else { return nil }
            model.contextClick(item)
            return model.contextMenu(for: item)
        })
        // O zoom muda pela barra, pelo menu, pela pinça ou pela roda: mantém à vista o ponto certo.
        .onChange(of: model.timelineZoom) { old, new in
            guard old > 0 else { return }
            let pps = fitPPS * new
            if let a = anchor, a.at.timeIntervalSinceNow > -Self.anchorLife {
                let x = Self.anchoredOffset(time: a.time, screen: a.screen, pps: pps,
                                            content: max(model.duration * pps, width), width: width)
                position.scrollTo(x: x)
                anchor?.time = (x + a.screen) / max(pps, 1e-6)  // presa numa ponta, a âncora passa a ser o que ficou sob o ponteiro
            } else {
                position.scrollTo(x: max(0, model.clock.time * pps - width / 2))
            }
        }
        .onChange(of: model.timelineFocus) { _, span in
            guard let span else { return }
            model.timelineFocus = nil
            viewport.lastUserScroll = .now  // a agulha fora da vista não puxa de volta
            let focus = Self.focus(on: span, duration: model.duration, width: width, maxZoom: model.timelineMaxZoom)
            // A âncora faz a mudança de escala rolar até o mesmo lugar, em vez de centrar na agulha.
            anchor = ((focus.offset + width / 2) / max(fitPPS * focus.zoom, 1e-6), width / 2, .now)
            model.setTimelineZoom(focus.zoom)
            position.scrollTo(x: focus.offset)
        }
        .onChange(of: pps) { _, pps in
            model.timelineVisible = TimeRange(start: viewport.rect.minX / max(pps, 1e-6), end: viewport.rect.maxX / max(pps, 1e-6))
        }
        .onChange(of: fitPPS, initial: true) { _, fit in
            model.timelineMaxZoom = fit > 0 ? max(400 / fit, 1) : 1
        }
        .background {
            FollowPlayhead(clock: model.clock, pps: pps, viewport: viewport) { position.scrollTo(x: $0) }
        }
        // Arrasto perto da borda: continua rolando com o mouse parado, até soltar ou sair da faixa.
        .task(id: viewport.edgePointer == nil) {
            while let s = viewport.edgePointer, !Task.isCancelled {
                let visible = viewport.rect
                let content = max(model.duration * fitPPS * model.timelineZoom, visible.width)  // ao vivo: o arrasto pode esticar o vídeo
                // Gesto cancelado sem onEnded deixaria o laço preso: sem botão apertado, ele para.
                guard NSEvent.pressedMouseButtons != 0 else { viewport.edgePointer = nil; break }
                let x = min(max(0, visible.minX + Self.edgeScrollStep(pointer: s, width: visible.width)), content - visible.width)
                if x != visible.minX {  // nas pontas não há o que rolar: nada de reavaliar a linha do tempo a 60 Hz
                    position.scrollTo(x: x)
                    viewport.lastUserScroll = .now
                    // Refaz o arrasto no mesmo lugar do mouse: o item continua sob o ponteiro enquanto a vista rola.
                    if let window = NSApp.keyWindow, let drag = NSEvent.mouseEvent(
                        with: .leftMouseDragged, location: window.mouseLocationOutsideOfEventStream, modifierFlags: NSEvent.modifierFlags,
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                        eventNumber: 0, clickCount: 1, pressure: 1) { window.postEvent(drag, atStart: false) }
                }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    /// Pinça no trackpad: amplia em volta dos dedos, na régua e nas faixas.
    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if pinchStart == nil { pinchStart = model.timelineZoom }
                viewport.lastUserScroll = .now
                zoom(to: (pinchStart ?? model.timelineZoom) * value.magnification, around: value.startLocation.x)
            }
            .onEnded { _ in pinchStart = nil }
    }

    /// Quanto tempo depois de um passo de zoom o próximo ainda continua o mesmo zoom (e usa a mesma âncora).
    private static let anchorLife = 0.3

    /// Amplia para `target` mantendo parado o tempo sob `x` (x na área visível).
    private func zoom(to target: Double, around x: Double) {
        let pps = max(fitPPS * model.timelineZoom, 1e-6)
        let time = anchor.flatMap { $0.at.timeIntervalSinceNow > -Self.anchorLife ? $0.time + (x - $0.screen) / pps : nil }
            ?? (viewport.rect.minX + x) / pps
        anchor = (time, x, .now)
        model.setTimelineZoom(target)
    }

    /// "Ampliar até a seleção": a escala (1 = ajustar à janela) e a rolagem que põem `span` no meio, com 5% de folga de
    /// cada lado; curto demais para o zoom máximo, fica no meio do que se vê.
    nonisolated static func focus(on span: TimeRange, duration: Double, width: Double, maxZoom: Double) -> (zoom: Double, offset: Double) {
        let zoom = min(max(duration / max(span.duration * 1.1, 1e-6), 1), max(maxZoom, 1))
        let pps = width / max(duration, 0.1) * zoom
        return (zoom, anchoredOffset(time: (span.start + span.end) / 2, screen: width / 2, pps: pps,
                                     content: max(duration * pps, width), width: width))
    }

    /// Onde rolar para o tempo `time` ficar em `screen` (x na área visível), sem passar das pontas do conteúdo.
    nonisolated static func anchoredOffset(time: Double, screen: Double, pps: Double, content: Double, width: Double) -> Double {
        min(max(0, time * pps - screen), max(0, content - width))
    }

    /// Escala que mostra o vídeo inteiro; não dá para reduzir além dela.
    private var fitPPS: Double { width / max(model.gestureDuration ?? model.duration, 0.1) }

    /// Roda do mouse sobre a linha do tempo. Devolve se tratou o evento (senão ele segue para a rolagem normal).
    private func wheel(_ event: NSEvent, x: Double, pps: Double, duration: Double, scrollsSideways: Bool = false) -> Bool {
        guard pointerOver else { return false }
        // O trackpad manda uns 120 eventos por segundo: gravar a hora em todos redesenhava a linha do tempo inteira a cada
        // um e travava a rolagem. Uma vez a cada 0,25 s basta para a agulha não puxar a vista de volta.
        if viewport.lastUserScroll.timeIntervalSinceNow < -0.25 { viewport.lastUserScroll = .now }
        let visible = viewport.rect
        let dy = event.scrollingDeltaY, dx = event.scrollingDeltaX
        // Trackpad manda deltas pequenos e muitos; a roda, poucos e grandes.
        let precise = event.hasPreciseScrollingDeltas
        if !event.modifierFlags.intersection([.command, .option]).isEmpty {
            let target = min(max(model.timelineZoom * exp(dy * (precise ? 0.01 : 0.15)), 1), max(model.timelineMaxZoom, 1))
            guard target != model.timelineZoom else { return true }  // no limite não há o que ampliar
            zoom(to: target, around: x)
            return true
        }
        // Na régua o trackpad rola de lado só quando o gesto é mais lateral que vertical.
        let sideways = event.modifierFlags.contains(.shift) && dx == 0 && dy != 0 ? dy : (scrollsSideways && abs(dx) > abs(dy) ? dx : 0)
        if sideways != 0 {
            anchor = nil  // rolou de lado: o tempo guardado já não está sob o ponteiro
            let content = max(duration * pps, visible.width)
            position.scrollTo(x: min(max(0, visible.minX - sideways * (precise ? 1 : 12)), content - visible.width))
            return true
        }
        return false
    }
}

/// Recebe a roda do mouse sobre a linha do tempo antes da rolagem: `handle` diz onde está o ponteiro (x na área
/// visível) e se tratou o evento. Não pega cliques.
private struct ScrollWheelCatcher: NSViewRepresentable {
    let handle: (NSEvent, Double) -> Bool

    func makeNSView(context: Context) -> CatcherView { CatcherView() }
    func updateNSView(_ view: CatcherView, context: Context) { view.handle = handle }

    final class CatcherView: NSView {
        var handle: ((NSEvent, Double) -> Bool)?
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                let handled = MainActor.assumeIsolated { () -> Bool in
                    guard let self, event.window === self.window else { return false }
                    let point = self.convert(event.locationInWindow, from: nil)
                    return self.visibleRect.contains(point) && self.handle?(event, point.x) == true
                }
                return handled ? nil : event
            }
        }
    }
}

let timelineSpace = "linha do tempo"

private struct EdgeDragKey: EnvironmentKey {
    static let defaultValue: @MainActor (Double?) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Um arrasto na linha do tempo avisa onde está o ponteiro (x no conteúdo das faixas), ou nil ao soltar.
    /// Chave manual: o `@Entry` avisa que closure não é comparável.
    var timelineEdgeDrag: @MainActor (Double?) -> Void {
        get { self[EdgeDragKey.self] }
        set { self[EdgeDragKey.self] = newValue }
    }
}

/// Só esta camada acompanha a agulha enquanto o botão está em foco.
private struct TrimPreview: View {
    let model: EditorModel
    let pps: Double
    let visible: CGRect

    var body: some View {
        if let action = model.previewTrim,
           let cut = model.edits.trimmedRange(atEdited: model.clock.time, keepAfter: action == .trimStart) {
            let x = max(visible.minX, cut.start * pps), end = min(visible.maxX, cut.end * pps)
            if end > x {
                let tint = Design.TrackColor.silence
                tint.opacity(0.35)
                    .overlay { Stripes().stroke(tint, lineWidth: 1.5) }
                    .frame(width: end - x)
                    .clipped()
                    .offset(x: x)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// A linha sob o ponteiro ao passar o mouse com o vídeo parado. Separada: só ela redesenha a cada movimento.
private struct SkimLine: View {
    let clock: PlayheadClock
    let pps: Double
    var viewport: TimelineViewport?  // na régua, que não rola: quanto a vista das faixas já rolou

    var body: some View {
        let shift = viewport?.rect.minX ?? 0
        if let t = clock.skim, !clock.isPlaying {
            Rectangle().fill(.primary.opacity(0.4)).frame(width: 1).frame(maxHeight: .infinity)
                .offset(x: t * pps - shift - 0.5)
                .allowsHitTesting(false)
        }
    }
}

/// O ícone de cada faixa, fora da rolagem e alinhado com ela, sem clique (os ajustes ficam no inspetor); o nome fica no
/// balão e no VoiceOver. Mostrar ou esconder a legenda no vídeo fica no topo da aba Legenda.
private struct TrackLabels: View {
    static let width = 40.0

    let model: EditorModel
    let showsCamera: Bool
    let filmHeight: Double
    let showsCaptions: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            label("Gravação", "display").frame(height: filmHeight)
            if showsCamera { label("Câmera", "video").frame(height: EditorTimeline.laneHeight) }
            label("Zoom", InspectorGroup.zoom.symbol).frame(height: EditorTimeline.laneHeight)
            // O rótulo tem a mesma condição da faixa, para as duas colunas ficarem alinhadas.
            if showsCaptions { label("Legendas", "captions.bubble").frame(height: EditorTimeline.laneHeight) }
            ForEach(model.edits.soundLanes, id: \.self) { lane in
                let presenter = model.edits.sounds.contains { $0.lane == lane && $0.presenter != nil }
                label(presenter ? "Apresentador" : "Áudio", presenter ? "person.crop.circle" : "music.note")
                    .frame(height: EditorTimeline.laneHeight)
            }
            if model.draggingFile { Color.clear.frame(height: 36) }  // a linha de soltar numa faixa nova
        }
        .padding(.top, 2)
        .padding(.bottom, 8)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func label(_ title: LocalizedStringResource, _ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .medium))
            .frame(width: 14)
            .tooltip(title)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isHeader)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Durante a reprodução, rola a linha do tempo uma página quando o cursor sai da área visível, menos até 1 s depois de
/// a pessoa rolar ou dar zoom; pausado, anda só o bastante para mostrar o cursor.
/// Fica separado porque lê o relógio a cada tick.
private struct FollowPlayhead: View {
    let clock: PlayheadClock
    let pps: Double
    let viewport: TimelineViewport
    let scroll: (Double) -> Void

    var body: some View {
        Color.clear
            .onChange(of: clock.time) { _, time in
                let visible = viewport.rect
                // Com o botão apertado só a rolagem da borda move a vista; senão ela briga com o arrasto.
                guard pps > 0, visible.width > 0, NSEvent.pressedMouseButtons == 0 else { return }
                let x = time * pps
                if clock.isPlaying {
                    if (x > visible.maxX - 24 || x < visible.minX), Date.now.timeIntervalSince(viewport.lastUserScroll) >= 1 {
                        scroll(max(0, x - 24))
                    }
                } else if x > visible.maxX {
                    scroll(x - visible.width + 24)
                } else if x < visible.minX {
                    scroll(max(0, x - 24))
                }
            }
    }
}

// MARK: - Régua

/// Os marcadores com a posição e o texto prontos, refeitos só quando os cortes, as marcações ou as notas mudam: o
/// redesenho da rolagem e do zoom reaproveita tudo. Fora da observação de propósito: é uma memória, não um estado.
@MainActor private final class MarkerCache {
    private var keep: [TimeRange]?
    private var markers: [Double] = []
    private var marks: [RecordingMark] = []
    private var names: [RecordingMark] = []
    private(set) var times: [Double] = []
    private(set) var texts: [String?] = []
    private(set) var titles: [String] = []  // o que o VoiceOver lê de cada um
    private(set) var revision = 0  // sobe a cada lista nova: é o que faz a régua se redesenhar (`RulerMarkers`)

    func update(_ edits: Edits, marks: [RecordingMark]) {
        guard keep != edits.keep || markers != edits.markers || self.marks != marks || names != edits.markerNames else { return }
        keep = edits.keep; markers = edits.markers; self.marks = marks; names = edits.markerNames
        revision += 1
        let positions = edits.markerPositions(marks)
        times = positions.map(\.t)
        texts = positions.map(\.text)
        titles = positions.map { String(localized: RulerMarker.title($0.text, at: $0.t)) }
    }

    /// O marcador cuja área de clique tem `x` (no conteúdo).
    func marker(at x: Double, pps: Double) -> Double? {
        let near = Ruler.markerRange(times, pps: pps, visible: CGRect(x: x - 12, y: 0, width: 24, height: 0))
        return near.first { Ruler.markerSlot(times, $0, pps: pps).hit.contains(x) }.map { times[$0] }
    }
}

/// Os marcadores à vista, num desenho só: cada botão custava oito vistas de AppKit a cada passo do zoom e da rolagem. Só
/// o que está sob o mouse (`TimelineViewport.marker`) tem botão, com a dica e o menu dele.
private struct RulerMarkers: View {
    let model: EditorModel
    let cache: MarkerCache
    /// A memória é a mesma referência antes e depois de um marcador entrar ou sair: sem um valor que muda, o SwiftUI
    /// via a peça igual e a régua só mostrava o marcador novo na rolagem ou no zoom seguinte.
    let revision: Int
    let pps: Double
    let viewport: TimelineViewport

    var body: some View {
        let visible = viewport.rect, hovered = viewport.marker
        let shown = Ruler.markerRange(cache.times, pps: pps, visible: visible)
        ZStack(alignment: .topLeading) {
            Canvas { context, size in
                var glyph = context.resolve(Image(systemName: "bookmark.fill"))
                glyph.shading = .color(.orange)
                for i in shown where cache.times[i] != hovered {
                    context.draw(glyph, at: CGPoint(x: cache.times[i] * pps - visible.minX, y: size.height / 2))
                }
            }
            .frame(width: visible.width, height: 20)
            .allowsHitTesting(false)
            .accessibilityChildren {
                HStack(spacing: 0) {
                    ForEach(shown.filter { cache.times[$0] != hovered }, id: \.self) { i in
                        Button(cache.titles[i]) { model.seek(to: cache.times[i]) }
                            .accessibilityAction(named: "Nome do marcador…") { model.namingMarker = cache.times[i] }
                            .accessibilityAction(named: "Remover marcador") { model.removeMarker(at: cache.times[i]) }
                    }
                }
            }
            // O campo do nome tem âncora própria, sempre montada: o botão do marcador some quando o mouse sai de cima
            // dele, e um popover que já nasce aberto junto com a vista não aparece.
            let naming = model.namingMarker.flatMap { t in cache.times.firstIndex(of: t).map { (time: t, index: $0) } }
            Color.clear.frame(width: 1, height: 20).allowsHitTesting(false)
                .popover(isPresented: Binding(get: { naming != nil }, set: { if !$0 { model.namingMarker = nil } }), arrowEdge: .bottom) {
                    if let naming {
                        MarkerNameField(text: cache.texts[naming.index] ?? "") { model.nameMarker(at: naming.time, $0) }
                    }
                }
                .offset(x: (naming?.time ?? 0) * pps - visible.minX)
            if let i = shown.first(where: { cache.times[$0] == hovered }) {
                let slot = Ruler.markerSlot(cache.times, i, pps: pps)
                RulerMarker(model: model, time: cache.times[i], x: slot.x, hit: slot.hit, text: cache.texts[i])
                    .offset(x: slot.hit.lowerBound - visible.minX)
            }
        }
    }
}

/// O botão do marcador sob o mouse; `x` e `hit` no conteúdo da linha do tempo.
private struct RulerMarker: View {
    let model: EditorModel
    let time: Double
    let x: Double
    let hit: Range<Double>
    let text: String?

    static func title(_ text: String?, at time: Double) -> LocalizedStringResource {
        if let text { "\(text) · \(formatTime(time))" } else { "Marcador em \(formatTime(time))" }
    }

    var body: some View {
        let title = Self.title(text, at: time)
        // Sempre destacado: ele só existe com o mouse em cima.
        Button { model.seek(to: time) } label: {
            Image(systemName: "bookmark.fill")
                .foregroundStyle(.orange)
                .scaleEffect(1.2)
                .frame(width: 20, height: 20)
                .background(.orange.opacity(0.2), in: Design.shape(Design.Radius.clip))
                .offset(x: x - hit.lowerBound - 10)
                .frame(width: hit.upperBound - hit.lowerBound, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).clickable()
        .accessibilityLabel(title)
        .tooltip(title)
        .contextMenu {
            Button(EditorShortcut.markerName.title) { model.namingMarker = time }
            Button("Remover marcador") { model.removeMarker(at: time) }
        }
    }
}

/// O campo do nome de um marcador, no popover: Return ou um clique fora guardam; Esc desiste.
private struct MarkerNameField: View {
    @State var text: String
    let commit: (String) -> Void
    @State private var original: String?
    @State private var cancelled = false
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TextField("Nome do marcador", text: $text)
            .textFieldStyle(.plain)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Design.Surface.well, in: Design.shape(Design.Radius.track))
            .overlay(Design.shape(Design.Radius.track).strokeBorder(Design.Surface.rim, lineWidth: 0.5))
            .focused($focused)
            .focusedValue(\.typing, true)  // senão as letras e o Esc vão para os atalhos do editor
            .onSubmit { dismiss() }
            .onExitCommand { cancelled = true; dismiss() }
            .frame(width: 220)
            .padding(Design.Space.md)
            .onAppear { original = text }
            .task { focused = true }  // no onAppear o campo ainda não está na janela e o foco não pega
            .onDisappear { if !cancelled, text != original { commit(text) } }
    }
}

struct Ruler: View {
    let pps: Double
    let viewport: TimelineViewport
    let duration: Double
    var hidden: Int?  // o traço (em passos menores) cujo rótulo fica sob a cabeça da agulha

    /// Os marcadores (tempos em ordem) com o x no conteúdo entre `visible.minX` e `visible.maxX`: dois buscas binárias.
    nonisolated static func markerRange(_ times: [Double], pps: Double, visible: CGRect) -> Range<Int> {
        func first(where past: (Double) -> Bool) -> Int {
            var lo = 0, hi = times.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if past(times[mid] * pps) { hi = mid } else { lo = mid + 1 }
            }
            return lo
        }
        let start = first { $0 >= visible.minX }
        return start..<max(start, first { $0 > visible.maxX })
    }

    /// O x (no conteúdo) do marcador `i` e a área de clique dele: até 12 pt de cada lado ou até o meio do caminho para o vizinho.
    nonisolated static func markerSlot(_ times: [Double], _ i: Int, pps: Double) -> (x: Double, hit: Range<Double>) {
        let t = times[i], x = t * pps
        let left = i > 0 ? (t - times[i - 1]) * pps / 2 : 12
        let right = i + 1 < times.count ? (times[i + 1] - t) * pps / 2 : 12
        return (x, (x - min(12, left))..<(x + min(12, right)))
    }

    /// Os marcadores à vista com x e área de clique relativos à vista.
    nonisolated static func markerTargets(_ times: [Double], pps: Double, visible: CGRect) -> [(time: Double, x: Double, hit: Range<Double>)] {
        markerRange(times, pps: pps, visible: visible).map { i in
            let s = markerSlot(times, i, pps: pps)
            return (times[i], s.x - visible.minX, (s.hit.lowerBound - visible.minX)..<(s.hit.upperBound - visible.minX))
        }
    }

    private static let steps = [0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 1800]
    static func minorStep(pps: Double) -> Double { (steps.first { $0 * pps >= 70 } ?? 3600) / 5 }

    var body: some View {
        // Só desenha o trecho visível: a linha do tempo inteira pode ter centenas de milhares de pontos.
        let visible = viewport.rect
        return Canvas { context, size in
            guard pps > 0 else { return }
            let minor = Self.minorStep(pps: pps)
            let last = Int((min(duration, visible.maxX / pps) / minor).rounded(.down))
            var k = Int((visible.minX / pps / minor).rounded(.down))
            while k <= last {
                let t = Double(k) * minor
                let x = t * pps - visible.minX
                let major = k % 5 == 0
                let height = major ? 7.0 : 3.5
                context.fill(Path(CGRect(x: x, y: size.height - height, width: 1, height: height)),
                             with: .color(.primary.opacity(major ? 0.24 : 0.1)))
                if major, k != hidden {
                    let label = context.resolve(Text(Self.format(t))
                        .font(.system(size: 10, weight: .regular).monospacedDigit())
                        .foregroundStyle(.secondary))
                    if let lx = Self.labelX(tick: x, labelWidth: label.measure(in: size).width, viewWidth: size.width, head: nil) {
                        context.draw(label, at: CGPoint(x: lx, y: 1), anchor: .topLeading)
                    }
                }
                k += 1
            }
        }
        .frame(width: visible.width)
    }

    /// Onde fica o rótulo do traço em `tick` (x na vista): à direita dele; o que passaria da borda direita vai para a
    /// esquerda do traço, inteiro. Nil quando ele ficaria sob a cabeça da agulha (`head`, x na vista, 16 pt de largura).
    nonisolated static func labelX(tick: Double, labelWidth: Double, viewWidth: Double, head: Double?) -> Double? {
        var x = tick + 4
        if x + labelWidth > viewWidth { x = tick - 4 - labelWidth }
        if let head, x < head + 8, head - 8 < x + labelWidth { return nil }
        return x
    }

    /// O traço (em passos menores) cujo rótulo a cabeça da agulha cobre, olhando só os traços perto dela.
    static func labelUnderHead(head: Double, pps: Double, minX: Double, width: Double) -> Int? {
        guard pps > 0 else { return nil }
        let minor = minorStep(pps: pps), t = (head + minX) / pps
        var k = Int(((t - 70 / pps) / minor).rounded(.down) / 5) * 5
        while Double(k) * minor <= t + 70 / pps {
            let tick = Double(k) * minor * pps - minX
            if k >= 0, labelX(tick: tick, labelWidth: textWidth(format(Double(k) * minor), size: 10, weight: .regular),
                              viewWidth: width, head: head) == nil { return k }
            k += 5
        }
        return nil
    }

    static func format(_ t: Double) -> String {
        let t = (t * 10).rounded() / 10  // k · 0,2 dá 3,0000000000000004
        let minutes = Int(t) / 60
        let seconds = t - Double(minutes * 60)
        return seconds == seconds.rounded() ? String(format: "%d:%02d", minutes, Int(seconds))
                                            : String(format: "%d:%04.1f", minutes, seconds)
    }
}

/// Os rótulos da régua leem o relógio aqui, e não no Canvas: só o rótulo escondido sob a cabeça da agulha passa
/// adiante, e a régua se redesenha quando ele muda, não a cada quadro tocando.
private struct RulerWithHead: View {
    let clock: PlayheadClock
    let pps: Double
    let viewport: TimelineViewport
    let duration: Double

    var body: some View {
        let head = clock.time * pps - viewport.rect.minX
        Ruler(pps: pps, viewport: viewport, duration: duration,
              hidden: Ruler.labelUnderHead(head: head, pps: pps, minX: viewport.rect.minX, width: viewport.rect.width))
    }
}

/// Na régua, sobre cada item escolhido estreito demais para o contorno aparecer (a gravação longa ajustada à janela):
/// uma barra da cor de destaque, que se acha de relance.
private struct NarrowSelectionMarks: View {
    let model: EditorModel
    let pps: Double
    let viewport: TimelineViewport

    var body: some View {
        let spans = model.selected.flatMap { model.edits.editedSpans(of: $0) }
        ZStack(alignment: .leading) {
            Color.clear
            ForEach(Array(EditorTimeline.narrowMarks(spans, pps: pps).enumerated()), id: \.offset) { _, mark in
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: mark.upperBound - mark.lowerBound, height: 5)
                    .offset(x: mark.lowerBound - viewport.rect.minX)
            }
        }
        .frame(height: 5)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension EditorTimeline {
    /// Onde marcar na régua (x no conteúdo) os pedaços escolhidos com menos de 8 pt: centrada neles, com 12 pt.
    nonisolated static func narrowMarks(_ spans: [TimeRange], pps: Double) -> [ClosedRange<Double>] {
        spans.filter { $0.duration * pps < 8 }.map { span in
            let mid = (span.start + span.end) / 2 * pps
            return (mid - 6)...(mid + 6)
        }
    }
}

/// Alça de arrasto na borda de um trecho ou zoom. Devolve o deslocamento desde o início do gesto.
struct EdgeHandle: View {
    var showsGrip = true
    let blockWidth: Double  // a alça é no máximo um terço do bloco: o meio sempre move
    var limit = false  // a borda chegou à ponta do que foi gravado: vermelha, da altura toda
    let changed: (Double) -> Void
    let endGesture: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.timelineEdgeDrag) private var edgeDrag
    @State private var hovering = false
    @State private var dragging = false

    var body: some View {
        Rectangle()
            .fill(.white.opacity(0.001))
            .frame(width: min(8, blockWidth / 3))
            .overlay {
                if limit {
                    Capsule().fill(.red).frame(width: 3)
                } else if showsGrip || hovering {
                    Capsule()
                        .fill(.white.opacity(hovering ? 1 : 0.85))
                        .frame(width: 2.5, height: 12)
                        .shadow(color: .black.opacity(0.35), radius: 1, y: 0)
                }
            }
            .contentShape(Rectangle())
            .onHover { inside in
                withAnimation(Design.snappy(reduceMotion)) { hovering = inside }
            }
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named(timelineSpace))
                .onChanged { dragging = true; changed($0.translation.width); edgeDrag($0.location.x) }
                .onEnded { _ in dragging = false; endGesture(); edgeDrag(nil) })
            // Vista removida no meio do arrasto: o SwiftUI cancela o gesto sem onEnded.
            .onDisappear { if dragging { dragging = false; endGesture(); edgeDrag(nil) } }
            .cursor(.resizeLeftRight)
    }
}

/// O pedaço à vista de um bloco que começa em `x` com largura `width`, em coordenadas do bloco. Uma gravação longa com a
/// linha do tempo ampliada dá blocos de centenas de milhares de pontos: desenhar só isso mantém o Canvas pequeno.
/// O que está à vista na linha do tempo, num objeto à parte: só quem lê `rect` redesenha a cada passo da rolagem.
@MainActor @Observable
final class TimelineViewport {
    var rect = CGRect.zero
    var window = CGRect.zero  // o que as faixas desenham (`EditorTimeline.window`)
    var near = CGRect.zero  // o que a faixa de trechos monta (`EditorTimeline.nearWindow`)
    var marker: Double?  // o marcador da régua sob o mouse: só ele tem botão (`RulerMarkers`)
    /// Ponteiro (x na área visível) de um arrasto que está a menos de 100 pt de uma borda; nil fora dessas faixas.
    var edgePointer: Double?
    /// O tempo sob o mouse na régua ou nas faixas, para o botão direito no intervalo. Ninguém desenha a partir dele.
    @ObservationIgnored var pointerTime: Double?
    /// Última rolagem ou zoom feito pela pessoa: tocando, a vista não volta ao cursor logo depois. Fora da observação:
    /// muda a cada passo da rolagem e ninguém redesenha por ela.
    @ObservationIgnored var lastUserScroll = Date.distantPast
    /// Um arrasto avisa onde está o ponteiro (x no conteúdo); só guarda quando ele pede rolagem. Criada uma vez: vai no
    /// ambiente de todas as faixas, e uma função nova a cada redesenho as refazia inteiras.
    @ObservationIgnored lazy var edgeDrag: @MainActor (Double?) -> Void = { [unowned self] x in
        let s = x.map { $0 - self.rect.minX }
        let new = s.flatMap { EditorTimeline.edgeScrollStep(pointer: $0, width: self.rect.width) != 0 ? $0 : nil }
        if self.edgePointer != new { self.edgePointer = new }
    }
}

extension View {
    /// Rótulo de um bloco que começa em `x` (no conteúdo) e tem `width`: fica na parte dele à vista, acompanhando a
    /// rolagem sem redesenhar o bloco. `base`: o recuo de sempre; `minimum`: menos que isso nunca.
    func stickyLeading(x: Double, width: Double, base: Double = 0, minimum: Double = 0) -> some View {
        modifier(StickyLeading(x: x, width: width, base: base, minimum: minimum))
    }
}

private struct StickyLeading: ViewModifier {
    let x: Double, width: Double, base: Double, minimum: Double
    @Environment(TimelineViewport.self) private var viewport: TimelineViewport?

    func body(content: Content) -> some View {
        // Só o bloco que a borda esquerda da vista pode cortar (ela anda pelas duas primeiras larguras da janela) lê a
        // rolagem; os outros leem só a janela, que muda uma vez por tela rolada. Ler a rolagem em todos refazia
        // centenas de rótulos a cada passo do trackpad.
        let window = viewport?.window ?? .null
        let cut = !window.isNull && x < window.maxX - window.width / 3 && x + width > window.minX
        let shift = cut ? viewport.map { visibleSpan(x: x, width: width, visible: $0.rect).lowerBound } ?? 0 : 0
        content.padding(.leading, max(base + shift, minimum))
    }
}

/// O item de `range` (tempo editado) toca a janela `visible` das faixas. Só esses viram vista: numa gravação longa, montar
/// todos pesava cada quadro tocando, cada seleção e cada zoom.
func onScreen(_ range: TimeRange, pps: Double, visible: CGRect) -> Bool {
    range.end * pps >= visible.minX && range.start * pps <= visible.maxX
}

/// Abaixo desta largura um bloco da linha do tempo não tem ponteiro nem alças próprios: estreito demais para pegar.
let detailWidth = 16.0

func visibleSpan(x: Double, width: Double, visible: CGRect) -> ClosedRange<Double> {
    let lo = min(max(0, visible.minX - x), width)
    return lo...max(lo, min(width, visible.maxX - x))
}

extension View {
    /// Põe o Canvas só sobre `span`, dentro do bloco.
    func drawn(in span: ClosedRange<Double>) -> some View {
        frame(width: span.upperBound - span.lowerBound)
            .offset(x: span.lowerBound)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

extension Design {
    /// Cores dessaturadas das faixas da linha do tempo, legíveis no claro e no escuro.
    enum TrackColor {
        static var camera: Color { adaptive((0.35, 0.43, 0.74, 1), (0.42, 0.50, 0.82, 1)) }
        // Os blocos são opacos e escuros o bastante para o texto branco passar de 5:1 nos dois temas (princípio 13).
        static var zoom: Color { adaptive((0.42, 0.36, 0.78, 1), (0.40, 0.34, 0.74, 1)) }
        static var caption: Color { adaptive((0.17, 0.43, 0.62, 1), (0.18, 0.44, 0.64, 1)) }
        static var audio: Color { adaptive((0.14, 0.46, 0.33, 1), (0.15, 0.47, 0.34, 1)) }
        /// O som da tela na metade de baixo da onda, sob a voz: verde claro, sobre o véu escuro da banda.
        static let screenWave = Color(red: 0.62, green: 0.9, blue: 0.75)
        /// A frase com a legenda escondida no vídeo: cinza, sem apagar o texto.
        static var hidden: Color { adaptive((0.42, 0.43, 0.46, 1), (0.40, 0.41, 0.44, 1)) }
        static var playhead: Color { adaptive((0.90, 0.23, 0.23, 1), (1.0, 0.32, 0.31, 1)) }
        /// O silêncio que o corte vai tirar: um vermelho que não se confunde com o da agulha, mais rosado.
        static var silence: Color { adaptive((0.88, 0.20, 0.36, 1), (1.0, 0.36, 0.48, 1)) }
        static var snapGuide: Color { adaptive((0.84, 0.60, 0.10, 1), (0.96, 0.76, 0.26, 1)) }
        /// O contorno do item escolhido: escuro no claro e branco no escuro, com um fio do tom oposto por dentro.
        static var ring: Color { adaptive((0.08, 0.08, 0.10, 1), (1, 1, 1, 1)) }
        static var ringInner: Color { adaptive((1, 1, 1, 1), (0.08, 0.08, 0.10, 1)) }
    }
}

extension View {
    /// O contorno do item escolhido, em dois tons: um deles passa de 3:1 contra qualquer fundo, até sobre as miniaturas.
    func selectionRing(_ selected: Bool, in shape: RoundedRectangle) -> some View {
        overlay {
            if selected {
                // Fino (o dono achou 2,5 pt grosso demais): o contraste vem da cor e do fio por dentro, não da largura.
                shape.strokeBorder(Design.TrackColor.ring, lineWidth: 1.5)
                    .overlay(shape.inset(by: 1.5).strokeBorder(Design.TrackColor.ringInner, lineWidth: 0.75))
                    .allowsHitTesting(false)
            }
        }
    }
}

/// Largura de `text` na fonte do sistema com algarismos de largura fixa: o rótulo que não cabe some, em vez de virar "…".
@MainActor func textWidth(_ text: String, size: CGFloat, weight: NSFont.Weight = .medium) -> Double {
    let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
    return (text as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
}

extension EditorModel {
    /// O que "Ampliar até a seleção" mostra (tempo editado): o intervalo ou, sem ele, do começo ao fim dos itens escolhidos.
    var focusSpan: TimeRange? {
        if let first = ranges.first, let last = ranges.last { return TimeRange(start: first.start, end: last.end) }
        let spans = selected.flatMap { edits.editedSpans(of: $0) }
        guard let lo = spans.map(\.start).min(), let hi = spans.map(\.end).max() else { return nil }
        return TimeRange(start: lo, end: hi)
    }
}
