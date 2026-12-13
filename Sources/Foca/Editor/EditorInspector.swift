import AppKit
import CoreImage
import SwiftUI
import UniformTypeIdentifiers

/// Inspetor com o que vale para o vídeo inteiro (a cena, o zoom, o cursor, o apresentador, a legenda, o som e os
/// silêncios): à esquerda, uma coluna de ícones com uma aba por ícone; ao lado, o conteúdo da aba escolhida. Com um item
/// da linha do tempo à mostra (`EditorModel.inspectorItem`), as opções dele tomam o lugar da aba. Recolhido, fica só a coluna.
struct EditorInspector: View {
    static let shownKey = "editor.showInspector"
    let model: EditorModel
    let info: RecordingInfo
    @State private var hideSample: Task<Void, Never>?
    @AppStorage(Self.shownKey) private var showInspector = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(EditorSilences.minimumKey) private var silenceMinimum = EditorSilences.minimumDefault

    private var tabs: [InspectorGroup] {
        let sound = model.availableSources.contains(.system) || model.availableSources.contains(.microphone)
        return InspectorGroup.tabs(kind: info.kind, presence: info.hasCamera || info.hasMicrophone,
                                   captions: model.edits.captions != nil || info.hasMicrophone || info.hasSystemAudio, sound: sound)
    }

    /// A aba que vale: a escolhida, ou a primeira quando ela deixou de existir (a legenda apagada).
    private var current: InspectorGroup { tabs.contains(model.inspectorTab) ? model.inspectorTab : tabs[0] }

    var body: some View {
        let item = model.inspectorItem
        HStack(spacing: 0) {
            iconColumn(item: item)
            if showInspector {
                Rectangle().fill(Design.Surface.divider).frame(width: 1)
                VStack(spacing: 0) {
                    if let item {
                        ItemHeader(model: model, item: item, back: InspectorGroup.home(of: item, current: current, tabs: tabs)).frame(height: 32)
                    } else {
                        PanelName(current.title).frame(maxWidth: .infinity).frame(height: 32)
                        if !model.selectedClips.isEmpty {
                            ClipStrip(model: model).padding(.horizontal, Design.Space.md).padding(.top, Design.Space.xs)
                        }
                    }
                    ScrollView {
                        Group {
                            if let item { EditorItemOptions(model: model, item: item) } else { content }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Design.Space.md)
                        .padding(.vertical, Design.Space.lg)
                    }
                    .softScrollEdge()
                    // Cada aba e cada item abrem no topo, com o próprio estado (o foco no texto da frase).
                    .id(item.map(AnyHashable.init) ?? AnyHashable(current))
                }
            }
        }
        // Mudar uma opção das teclas com o vídeo parado mostra uma amostra delas onde a gravação não tem nenhuma, por 5 s.
        .onChange(of: model.edits.keystrokes) {
            guard keystrokesShown, !model.clock.isPlaying else { return }  // tocando, valem as teclas da gravação
            hideSample?.cancel()
            model.sampleKeys = true
            hideSample = Task {
                try? await Task.sleep(for: .seconds(5))
                if !Task.isCancelled { model.sampleKeys = false }
            }
        }
        .onChange(of: keystrokesShown) { if !$1 { hideSample?.cancel(); model.sampleKeys = false } }
        .onDisappear {
            hideSample?.cancel()
            model.sampleKeys = false
        }
    }

    private var keystrokesShown: Bool { showInspector && model.inspectorItem == nil && current == .keystrokes }

    // MARK: Coluna de ícones

    private func iconColumn(item: InspectorItem?) -> some View {
        let toggleName: LocalizedStringResource = showInspector ? "Ocultar inspetor" : "Mostrar inspetor"
        return VStack(spacing: Design.Space.sm) {
            Button(toggleName, systemImage: "sidebar.left") {
                withAnimation(Design.smooth(reduceMotion)) { showInspector.toggle() }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .clickable()
            .tooltip(toggleName, shortcut: EditorShortcut.inspector.label)
            .frame(height: 32)
            Rectangle().fill(Design.Surface.divider).frame(width: 20, height: 1)
            // Numa janela baixa as abas rolam, em vez de as últimas sumirem.
            ScrollView(.vertical) {
                VStack(spacing: Design.Space.sm) {
                    ForEach(tabs.filter(\.isStyle), id: \.self) { tabButton($0, item: item) }
                    Rectangle().fill(Design.Surface.divider).frame(width: 20, height: 1)  // o que sai da gravação, revisado a cada vídeo
                    ForEach(tabs.filter { !$0.isStyle }, id: \.self) { tabButton($0, item: item) }
                }
            }
            .softScrollEdge()
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.bottom, Design.Space.md)
        .frame(width: EditorContent.strip)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Seções do inspetor")
    }

    /// Como a barra de atividades do Xcode: outra aba troca o conteúdo; a que já está aberta recolhe o inspetor; recolhido,
    /// um ícone abre o inspetor naquela aba. Com o painel de um item à mostra nenhuma aba está aberta: o ícone vai para a
    /// aba e o item continua escolhido.
    private func tabButton(_ group: InspectorGroup, item: InspectorItem?) -> some View {
        let selected = showInspector && item == nil && current == group
        let title = group.title
        return InspectorTab(symbol: group.symbol, title: title, summary: summary(group), selected: selected) {
            if selected {
                withAnimation(Design.smooth(reduceMotion)) { showInspector = false }
            } else {
                model.showTab(group)
                if !showInspector { withAnimation(Design.smooth(reduceMotion)) { showInspector = true } }
            }
        }
    }

    private func summary(_ group: InspectorGroup) -> String {
        switch group {
        case .silences: InspectorGroup.silenceSummary(minimum: silenceMinimum, running: model.cuttingSilences, last: model.lastSilenceCut)
        case .sound: InspectorGroup.soundSummary(model.edits.audio, microphone: model.availableSources.contains(.microphone),
                                                 system: info.hasSystemAudio)
        default: group.summary(model.edits, hasCamera: info.hasCamera, kind: info.kind)
        }
    }

    // MARK: Abas

    @ViewBuilder
    private var content: some View {
        switch current {
        case .scene: ScenePanel(model: model, info: info)
        case .zoom: ZoomPanel(model: model)
        case .cursor: cursorTab
        case .keystrokes: keystrokesTab
        case .camera: PresenterPanel(model: model, info: info)
        case .captions: CaptionPanel(model: model, info: info)
        case .sound: SoundPanel(model: model, info: info)
        case .silences: EditorSilences(model: model)
        }
    }

    private var cursorTab: some View {
        let on = model.edits.cursor.visible
        return VStack(alignment: .leading, spacing: Design.Space.xl) {
            InspectorSwitch(title: "Mostrar cursor", isOn: model.binding(\.cursor.visible))
            // Escondido, o cursor guarda o tamanho, o estilo e o resto: tudo fica à mostra, travado, e volta ao religar.
            VStack(alignment: .leading, spacing: Design.Space.xl) {
                slider("Tamanho", \.cursor.size, 1...3, .times)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Estilo")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(on ? .primary : .tertiary)
                    CursorStyleOptions(model: model)
                }
                slider("Suavidade", \.cursor.smoothing, 0...1, .percent)
                InspectorSwitch(title: "Esconder quando parado", isOn: model.binding(\.cursor.hideWhenIdle))
                InspectorSwitch(title: "Esconder enquanto digita", isOn: model.binding(\.cursor.hideWhileTyping))
                InspectorSwitch(title: "Inclinar ao mover", isOn: model.binding(\.cursor.tilts))
            }
            .disabled(!on)
            ClickEffectOptions(model: model)
        }
    }

    /// As teclas apertadas numa pílula, como no Screen Studio: os atalhos e as teclas especiais que a gravação guardou, sem o texto.
    private var keystrokesTab: some View {
        VStack(alignment: .leading, spacing: Design.Space.xl) {
            VStack(alignment: .leading, spacing: Design.Space.sm) {
                InspectorSwitch(title: "Mostrar teclas", isOn: model.binding(\.keystrokes.visible))
                Text(model.events.contains(where: { $0.keyLabel != nil })
                     ? String(localized: "Ao mudar uma opção, o vídeo mostra uma amostra das teclas por alguns segundos.")
                     : String(localized: "Nenhuma tecla guardada nesta gravação: as gravações de antes deste recurso não guardavam qual tecla foi."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Escondidas, as teclas guardam o visual: tudo fica à mostra, travado, e volta ao religar (como o Cursor).
            // `coalescing`: o seletor de cor não avisa quando termina.
            KeystrokeOptions(style: model.binding(\.keystrokes, coalescing: true), editing: gesture)
                .disabled(!model.edits.keystrokes.visible)
        }
    }

    // MARK: Peças

    private func slider(_ title: LocalizedStringResource, _ path: WritableKeyPath<Edits, Double>, _ range: ClosedRange<Double>,
                        _ format: ValueSlider.Format) -> some View {
        ValueSlider(title: title, value: model.binding(path), range: range, format: format, editing: gesture,
                    standard: Edits(keep: [], zoom: [])[keyPath: path])
    }

    private func gesture(_ editing: Bool) {
        editing ? model.beginGesture() : model.endGesture()
    }
}

extension InspectorGroup {
    /// A aba para onde o voltar do painel leva: a do tipo do item (zoom, frase, áudio); o trecho e a emenda voltam à aba em
    /// que a pessoa estava. Sem aquela aba nesta gravação (áudio numa gravação sem som), também a de agora.
    static func home(of item: InspectorItem, current: InspectorGroup, tabs: [InspectorGroup]) -> InspectorGroup {
        let own: InspectorGroup? = switch item {
        case .item(.zoom): .zoom
        case .item(.caption): .captions
        case .item(.media): .sound
        default: nil
        }
        return own.flatMap { tabs.contains($0) ? $0 : nil } ?? current
    }
}

/// O cabeçalho do painel de um item: voltar à aba do tipo dele (o item continua escolhido) e, com um item só, o anterior
/// e o próximo do mesmo tipo, com a agulha junto. Setas para cima e para baixo, para não se confundirem com o voltar.
private struct ItemHeader: View {
    let model: EditorModel
    let item: InspectorItem
    let back: InspectorGroup

    var body: some View {
        HStack(spacing: 2) {
            Button { model.showTab(back) } label: {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.backward").font(.system(size: 11, weight: .semibold))
                    Text(back.title)
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 6)
                .frame(height: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .clickable()
            .accessibilityLabel(Text("Voltar para \(String(localized: back.title))"))
            Spacer(minLength: 4)
            if case .item(let chosen) = item, model.selected.count <= 1, let position = model.position(of: chosen) {
                neighbor("Anterior", "chevron.up", step: -1, shown: position.number > 1, chosen: chosen)
                neighbor("Próximo", "chevron.down", step: 1, shown: position.number < position.count, chosen: chosen)
            }
        }
        .padding(.horizontal, Design.Space.sm)
    }

    /// Na ponta da lista a seta some, sem empurrar a outra.
    private func neighbor(_ title: LocalizedStringResource, _ symbol: String, step: Int, shown: Bool, chosen: EditorSelection) -> some View {
        let isCaption = if case .caption = chosen { true } else { false }
        return Button(title, systemImage: symbol) { model.openNeighbor(of: chosen, by: step) }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .chromeButton()
            .clickable()
            .tooltip(title, shortcut: isCaption ? (step < 0 ? "⇧⇥" : "⇥") : nil)
            .opacity(shown ? 1 : 0)
            .disabled(!shown)
    }
}

/// Os trechos escolhidos, numa faixa fina sobre a aba: clicar num trecho leva a agulha e não troca a aba, e esta faixa
/// mostra que ele está escolhido e abre as opções dele.
private struct ClipStrip: View {
    let model: EditorModel

    var body: some View {
        // O SwiftUI pode redesenhar esta faixa antes de a de cima tirá-la (trecho apagado): sem trecho, nada.
        let clips = model.selectedClips
        if let first = clips.first { strip(clips, first) }
    }

    private func strip(_ clips: [Int], _ first: Int) -> some View {
        let text = clips.count == 1
            ? String(localized: "Trecho \(first + 1) · \(formatTime(model.edits.keep[first].editedDuration))")
            : EditorSelection.countTitle(.clip(first), clips.count)
        return Button { model.openOptions(.clip(first)) } label: {
            HStack(spacing: 4) {
                Text(verbatim: text).font(.caption.weight(.semibold).monospacedDigit()).lineLimit(1)
                Spacer(minLength: 4)
                Text("Opções").font(.caption)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, Design.Space.md)
            .frame(height: 26)
            .background(Design.Surface.well, in: Design.shape(Design.Radius.track))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .clickable()
        .tooltip(clips.count == 1 ? "Opções do trecho" : "Opções dos trechos", shortcut: EditorShortcut.itemOptions.label)
    }
}

/// O ícone de uma aba na coluna do inspetor: preenchido com a cor de destaque quando é a aba aberta.
private struct InspectorTab: View {
    let symbol: String
    let title: LocalizedStringResource
    let summary: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = Design.shape(Design.Radius.track)
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(selected ? Color.white : Color.secondary)
                .frame(width: 32, height: 32)
                .background(selected ? Design.accentFill : AnyShapeStyle(hovering ? Design.Surface.cardHover : .clear), in: shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .clickable()
        .onHover { hovering = $0 }
        .tooltip(title)
        .accessibilityLabel(title)
        .accessibilityValue(summary)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension CursorStyle.Shape {
    var title: LocalizedStringResource {
        switch self {
        case .system: "Do sistema"
        case .modern: "Seta moderna"
        case .dot: "Ponto"
        }
    }
}

/// Cor a partir do "#RRGGBB" (ou "#RRGGBBAA") guardado nas edições (fundo, destaque da legenda, teclas).
extension Color {
    init?(hex: String) {
        guard let c = CIColor(hex: hex) else { return nil }
        self.init(nsColor: NSColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: c.alpha))
    }

    /// "#RRGGBBAA", como as edições guardam as cores com transparência (as outras são "#RRGGBB" e também se leem).
    var hexString: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return String(format: "#%02X%02X%02X%02X", Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()),
                      Int((c.blueComponent * 255).rounded()), Int((c.alphaComponent * 255).rounded()))
    }
}
