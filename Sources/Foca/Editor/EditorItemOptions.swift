import AppKit
import SwiftUI

/// As opções do que está escolhido na linha do tempo (trechos, zooms, frases, áudios importados) ou da transição de uma
/// emenda, no inspetor, no lugar da aba (`InspectorItem`). Com vários do mesmo tipo, cada controle muda todos e mostra "—"
/// onde eles diferem; com tipos misturados, só quantos são. Voltar, anterior e próximo ficam no `ItemHeader`.
struct EditorItemOptions: View {
    let model: EditorModel
    let item: InspectorItem
    @FocusState private var editingText: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Space.xl) {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        let edits = model.edits
        switch item {
        case .item(let chosen) where model.selected.count > 1 && !model.selected.allSatisfy(chosen.sameKind):
            mixed(model.selected.count)
        case .item(.clip(let i)) where edits.keep.indices.contains(i):
            clip(i, model.clipTargets(i))
        case .item(.zoom(let i)) where edits.zoom.indices.contains(i):
            zoom(i, model.targets(of: .zoom(i)).compactMap(\.index))
        case .item(.caption(let i)):
            if let lines = edits.captions.flatMap({ $0.tracks[$0.language] }), lines.indices.contains(i) {
                caption(i, lines[i], count: model.targets(of: .caption(i)).count)
            }
        case .item(.media(let kind, let i)) where edits[keyPath: kind.clips].indices.contains(i):
            media(kind, i, model.targets(of: .media(kind, i)).compactMap(\.index))
        case .seam(let clip):
            SeamTransitionOptions(model: model, clip: clip)
        default:
            Text("Este item não existe mais.").foregroundStyle(.secondary)
        }
    }

    /// "Zoom 3 de 48 · 0:24.1 a 0:27.0", ou "3 zooms" com vários.
    private func heading(_ item: EditorSelection, count: Int) -> some View {
        let text = count > 1 ? EditorSelection.countTitle(item, count) : model.position(of: item)?.title ?? ""
        return Text(verbatim: text)
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Vários tipos

    private func mixed(_ count: Int) -> some View {
        VStack(alignment: .leading, spacing: Design.Space.md) {
            Text(verbatim: String(localized: "\(count) itens escolhidos"))
                .font(.system(size: 13, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            note("Escolha itens de um tipo só para ver as opções deles.")
            Button(String(localized: "Apagar \(count) itens"), systemImage: "trash", role: .destructive) { model.deleteSelection() }
                .clickable()
        }
    }

    // MARK: Trecho

    @ViewBuilder
    private func clip(_ i: Int, _ targets: [Int]) -> some View {
        heading(.clip(i), count: targets.count)
        InspectorRow(title: "Velocidade do trecho") {
            speedPicker(Binding(get: { targets.compactMap { model.edits.keep[safe: $0]?.speed }.shared },
                                set: { if let speed = $0 { model.setSpeed(speed, clips: targets) } }))
        }
        .help("Acelera ou desacelera o trecho; o som mantém o tom")
        sources(targets)
        if targets.count == 1 { transitions(i) }
        if targets.contains(where: { model.edits.keep[safe: $0]?.hasOwnChoices == true }) {
            Button("Seguir o vídeo", systemImage: "arrow.uturn.backward") { model.followTrack(clips: targets) }
                .clickable()
                .help("Fontes, volume, câmera automática e velocidade voltam a ser os do vídeo todo")
        }
    }

    /// Com vários trechos de velocidades diferentes, o seletor mostra "—" até escolher uma.
    private func speedPicker(_ speed: Binding<Double?>) -> some View {
        Picker(selection: speed) {
            if speed.wrappedValue == nil { Text(verbatim: "—").tag(Double?.none) }
            ForEach(TimeRange.speeds, id: \.self) { Text(formatSpeed($0)).tag(Double?.some($0)) }
        } label: { Text("Velocidade") }
        .labelsHidden()
        .fixedSize()
        .clickable()
    }

    /// O que vale nos trechos para cada fonte (a escolha deles ou o vídeo todo) e o volume; "—" onde diferem. Mudar
    /// grava a escolha de cada trecho, que ganha do vídeo todo e da câmera automática.
    @ViewBuilder
    private func sources(_ targets: [Int]) -> some View {
        let hasCamera = model.info?.hasCamera == true
        if !model.availableSources.isEmpty {
            InspectorBlock(title: targets.count > 1 ? "Nestes trechos" : "Neste trecho") {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(model.availableSources, id: \.self) { source in
                        let on = targets.map { model.edits.sourceOn(source, clip: $0, hasCamera: hasCamera) }
                        InspectorSwitch(title: source.title, isOn: Binding(
                            get: { targets.allSatisfy { model.edits.sourceOn(source, clip: $0, hasCamera: hasCamera) } },
                            set: { model.setSource(source, clips: targets, on: $0) }), mixed: on.shared == nil)
                    }
                    ForEach([Edits.Source.system, .microphone].filter(model.availableSources.contains), id: \.self) { source in
                        ValueSlider(title: source == .system ? "Volume do som da tela" : "Volume da voz",
                                    value: Binding(get: { model.edits.volume(source, clip: targets.first ?? 0) },
                                                   set: { v in model.change(named: "Volume") { edits in for j in targets { edits.setVolume(source, v, clip: j) } } }),
                                    range: 0...1, format: .percent, editing: gesture,
                                    mixed: targets.map { model.edits.volume(source, clip: $0) }.shared == nil)
                    }
                }
            }
        }
    }

    /// As emendas do trecho: cada linha abre o painel da transição dela.
    @ViewBuilder
    private func transitions(_ i: Int) -> some View {
        let edits = model.edits
        let sides: [(title: LocalizedStringResource, clip: Int)] = [("Transição antes", i), ("Transição depois", i + 1)]
        let seams = sides.filter { edits.startsAtSeam($0.clip) }
        if !seams.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(seams, id: \.clip) { side in
                    InspectorRow(title: side.title) {
                        Button { model.openTransition(clip: side.clip) } label: {
                            HStack(spacing: 4) {
                                Text(edits.keep[side.clip].transition.title)
                                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                            }
                            .font(.system(size: 12))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .clickable()
                        .accessibilityLabel(side.title)
                        .accessibilityValue(Text(edits.keep[side.clip].transition.title))
                    }
                }
            }
        }
    }

    // MARK: Zoom

    @ViewBuilder
    private func zoom(_ i: Int, _ targets: [Int]) -> some View {
        let zooms = targets.compactMap { model.edits.zoom[safe: $0] }
        heading(.zoom(i), count: targets.count)
        VStack(alignment: .leading, spacing: 12) {
            ValueSlider(title: targets.count == 1 ? "Ampliação deste zoom" : "Ampliação dos zooms",
                        value: Binding(get: { model.edits.zoom[safe: i]?.scale ?? 1 },
                                       set: { v in model.change { edits in for j in targets { edits.setZoomScale(v, zoom: j) } } }),
                        range: Edits.zoomScales, format: .times, editing: gesture, mixed: zooms.map(\.scale).shared == nil)
            if zooms.contains(where: \.ownScale) {
                Button("Voltar ao automático", systemImage: "arrow.uturn.backward") {
                    model.change(named: "Ampliação do zoom") { edits in
                        for j in targets where edits.zoom[safe: j]?.ownScale == true { edits.followZoomScale(zoom: j) }
                    }
                }
                .clickable()
            }
        }
        InspectorBlock(title: "Foco") {
            VStack(alignment: .leading, spacing: Design.Space.sm) {
                Picker("Foco", selection: Binding<Bool?>(get: { model.pickingFocus ? true : targets.compactMap { model.edits.zoom[safe: $0]?.pinned }.shared },
                                                         set: { pinned in if let pinned { model.setPinned(pinned, targets) } })) {
                    Text("Segue o mouse").tag(Bool?.some(false))
                    Text("Ponto fixo").tag(Bool?.some(true))
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .clickable()
                if targets.count == 1, zooms.first?.pinned == true {
                    Button("Escolher ponto", systemImage: "scope") { model.pickingFocus = true }
                        .clickable()
                    note("Depois, clique no ponto do vídeo que o zoom deve mostrar.")
                }
            }
        }
    }

    // MARK: Frase da legenda

    @ViewBuilder
    private func caption(_ i: Int, _ line: Caption, count: Int) -> some View {
        heading(.caption(i), count: count)
        if count > 1 {
            note("Para mudar o texto, escolha uma frase só.")
        } else {
            VStack(alignment: .leading, spacing: Design.Space.sm) {
                TextField("Frase", text: Binding(get: { line.text }, set: { text in
                    model.change(coalescing: \Edits.captions) { $0.setCaptionText(i, text) }
                }), axis: .vertical)
                .textFieldStyle(.plain)
                .font(.body)
                .lineLimit(1...6)
                .padding(Design.Space.md)
                .background(Design.Surface.well, in: Design.shape(Design.Radius.track))
                .overlay(Design.shape(Design.Radius.track).strokeBorder(Design.Surface.rim, lineWidth: 0.5))
                .focused($editingText)
                .focusedValue(\.typing, true)
                .onSubmit { editingText = false }  // Return confirma e devolve as teclas soltas (espaço, J/K/L) ao vídeo
                // Tab e ⇧Tab passam à frase seguinte ou à anterior já com o cursor no texto: revisar vira uma passada só.
                .onKeyPress(keys: [.tab, KeyEquivalent("\u{19}")], phases: .down) { press in
                    let back = press.modifiers.contains(.shift) || press.key == KeyEquivalent("\u{19}")
                    model.openNeighbor(of: .caption(i), by: back ? -1 : 1, editing: true)
                    return .handled
                }
                // O duplo clique, Editar texto e a frase nova pedem o cursor no texto; o Return e Opções… abrem sem ele.
                .task(id: model.focusCaptionText) {
                    guard model.focusCaptionText else { return }
                    try? await Task.sleep(for: .milliseconds(50))  // o painel acabou de aparecer: o campo ainda não aceita o foco
                    editingText = true
                    model.focusCaptionText = false  // só depois: mudar o id antes cancelaria a espera
                }
                note("O tempo da frase se ajusta pelas bordas do bloco. Tab vai para a próxima frase.")
            }
            CaptionActions(model: model, index: i)
        }
    }

    // MARK: Áudio importado

    @ViewBuilder
    private func media(_ kind: MediaKind, _ i: Int, _ targets: [Int]) -> some View {
        let clips = targets.compactMap { model.edits[keyPath: kind.clips][safe: $0] }
        let fadeRange = 0...max(0.1, min(5, clips.map(\.length).min() ?? 5))
        if targets.count == 1, let clip = clips.first, clip.presenter != nil {
            Text("Apresentador").font(.headline).accessibilityAddTraits(.isHeader)
            Text(verbatim: "\(formatTime(clip.start)) – \(formatTime(clip.span.end))")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        } else {
            heading(.media(kind, i), count: targets.count)
        }
        if targets.count == 1, let clip = clips.first {
            if let presenter = clip.presenter {
                if presenter.hasAudio {
                    InspectorSwitch(title: "Usar a voz do apresentador", isOn: Binding(get: { presenter.usesAudio }, set: { on in
                        model.change { if $0.sounds.indices.contains(i) { $0.sounds[i].presenter?.usesAudio = on } }
                    }))
                }
                if model.edits.overlapsPresenter(clip.span, except: i) {
                    note("Já existe um apresentador neste intervalo.")
                } else if clip.span.end > model.duration + 0.001 {
                    note("O apresentador passa do fim do vídeo. Escolha um trecho mais curto ou mova a agulha para trás.")
                } else if model.edits.needsSync(i) {
                    note("Confira a sincronia do apresentador com a tela.")
                    Button("Confirmar sincronia") { model.change { $0.alignPresenter(i) } }.clickable()
                }
            }
            Text(verbatim: clip.file)  // o nome do arquivo não se traduz
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        }
        if clips.contains(where: { $0.presenter?.usesAudio != false }) {
            ValueSlider(title: "Volume", value: mediaValue(kind, i, \.volume, targets) { edits, j, v in
                            if edits[keyPath: kind.clips].indices.contains(j) { edits[keyPath: kind.clips][j].volume = min(max(v, 0), 1) }
                        },
                        range: 0...1, format: .percent, editing: gesture, mixed: clips.map(\.volume).shared == nil)
            ValueSlider(title: "Entrada suave", value: mediaValue(kind, i, \.fadeIn, targets) { $0.setFade(kind, $1, in: $2) },
                        range: fadeRange, format: .seconds, editing: gesture, mixed: clips.map(\.fadeIn).shared == nil)
            ValueSlider(title: "Saída suave", value: mediaValue(kind, i, \.fadeOut, targets) { $0.setFade(kind, $1, out: $2) },
                        range: fadeRange, format: .seconds, editing: gesture, mixed: clips.map(\.fadeOut).shared == nil)
        }
    }

    /// Um campo do clipe `i`, gravado em todos os `targets`; lê 0 se ele acabou de ser apagado com o painel ainda na tela.
    private func mediaValue(_ kind: MediaKind, _ i: Int, _ path: KeyPath<MediaClip, Double>, _ targets: [Int],
                            set: @escaping (inout Edits, Int, Double) -> Void) -> Binding<Double> {
        Binding(get: { model.edits[keyPath: kind.clips][safe: i]?[keyPath: path] ?? 0 },
                set: { value in model.change { edits in for j in targets { set(&edits, j, value) } } })
    }

    // MARK: Peças

    private func note(_ text: LocalizedStringResource) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func gesture(_ editing: Bool) {
        editing ? model.beginGesture() : model.endGesture()
    }
}

/// Dividir a frase na agulha e juntá-la com a próxima. À parte porque lê a agulha: só ela se refaz enquanto o vídeo toca.
private struct CaptionActions: View {
    let model: EditorModel
    let index: Int

    var body: some View {
        let t = Timeline(keep: model.edits.keep).sourceTime(Double(model.clock.tenths) / 10)
        let splits = model.edits.captionSplittable(index, at: t)
        let joins = model.edits.captionJoinTarget(index) != nil
        if splits || joins {
            VStack(alignment: .leading, spacing: Design.Space.sm) {
                if splits {
                    Button("Dividir frase", systemImage: "scissors") { model.splitCaption(index) }
                        .help("A frase vira duas no ponto da agulha")
                }
                if joins {
                    Button("Juntar com a próxima", systemImage: "arrow.right.and.line.vertical.and.arrow.left") { model.joinCaption(index) }
                        .help("Esta frase e a seguinte viram uma só")
                }
            }
            .controlSize(.small)
            .clickable()
        }
    }
}

extension Collection where Element: Equatable {
    /// O valor que todos têm; nil vazio ou quando divergem: o "—" do estado misto no painel de vários itens.
    var shared: Element? {
        guard let first, allSatisfy({ $0 == first }) else { return nil }
        return first
    }
}

extension View {
    /// Um item da linha do tempo: avisa que está sob o mouse (quem ouve o botão direito é o `RightClickCatcher` da linha
    /// do tempo) e dá ao leitor de tela a ação de mostrar as opções dele no inspetor.
    func itemOptions(_ item: EditorSelection, model: EditorModel) -> some View {
        // A cada movimento, e não só ao entrar: depois de um menu o "entrou" pode não vir de novo.
        onContinuousHover { phase in
            switch phase {
            case .active: model.hovered = item
            case .ended: if model.hovered == item { model.hovered = nil }
            }
        }
        .accessibilityAction(named: "Opções") { model.openOptions(item) }
    }
}

/// Ouve o botão direito (e o ⌃-clique) sobre a área da vista, sem pegar o clique: fica atrás e sem hitTest, e o
/// clique esquerdo e o arrasto seguem para o SwiftUI. Mesmo padrão do `ScrollWheelCatcher`. Fica na linha do tempo
/// inteira, e não em cada bloco: uma vista do AppKit não acompanha o `.offset` dos blocos. `action` devolve o menu
/// do que está sob o mouse, montado na hora (nil: o clique segue adiante).
struct RightClickCatcher: NSViewRepresentable {
    let action: () -> NSMenu?

    func makeNSView(context: Context) -> CatcherView { CatcherView() }
    func updateNSView(_ view: CatcherView, context: Context) { view.action = action }

    final class CatcherView: NSView {
        var action: (() -> NSMenu?)?
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
                let handled = MainActor.assumeIsolated { () -> Bool in
                    guard let self, event.window === self.window,
                          event.type == .rightMouseDown || event.modifierFlags.contains(.control),
                          self.visibleRect.contains(self.convert(event.locationInWindow, from: nil)),
                          let menu = self.action?() else { return false }
                    NSMenu.popUpContextMenu(menu, with: event, for: self)
                    return true
                }
                return handled ? nil : event
            }
        }
    }
}
