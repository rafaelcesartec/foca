import SwiftUI

// CONTRATO usado pela casca do app: uma janela de editor por projeto, `EditorView(project:)`.

/// Guarda o modelo da aba, criado só quando pedido pela primeira vez.
@MainActor
private final class ModelBox {
    private var made: EditorModel?

    func model(_ project: Project) -> EditorModel {
        if let made { return made }
        let model = EditorModel(project: project)
        made = model
        return model
    }
}

struct EditorView: View {
    let project: Project
    /// O SwiftUI recria esta struct a cada vez que a aba se redesenha (um clique num bloco basta): `State(initialValue:)`
    /// montaria um `EditorModel`, com player e leitura do disco, para jogar fora. A caixa é barata e o modelo nasce uma vez.
    @State private var box = ModelBox()
    private var model: EditorModel { box.model(project) }
    @Environment(\.undoManager) private var undoManager
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ProgressView("Abrindo a gravação…")
            case .failed(let message):
                ContentUnavailableView("Não foi possível abrir a gravação", systemImage: "exclamationmark.triangle",
                                       description: Text(message))
            case .ready(let info):
                EditorContent(model: model, info: info)
            case .closed:
                Color.clear
            }
        }
        // Cabe em meia tela (janela encostada no canto): com um mínimo maior que o espaço do macOS, o layout
        // brigava com a janela sem parar e os menus dos seletores fechavam ao abrir.
        .frame(minWidth: 640, minHeight: 480)
        .navigationTitle(model.title)
        .task { await model.load() }
        .onAppear { model.undoManager = undoManager }
        .onChange(of: undoManager) { model.undoManager = $1 }
        .onChange(of: appearsActive, initial: true) { if $1 { model.focusedAt = .now } }
        .onDisappear { model.close() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            model.saveBeforeLeaving()
        }
    }
}

/// Atalho dos comandos de menu para o editor da janela em foco.
extension FocusedValues {
    @Entry var editor: EditorModel?
}

/// O editor com a gravação aberta, em três cartões: o inspetor e o vídeo lado a lado em cima, com a mesma altura,
/// e embaixo, de ponta a ponta, os controles de reprodução e a linha do tempo. As divisórias mudam os tamanhos,
/// com limites.
struct EditorContent: View {
    let model: EditorModel
    let info: RecordingInfo
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("editor.showInspector") private var showInspector = true
    @State private var showingStyles = false
    @AppStorage("editor.timelineHeight") private var savedTimeline = Self.standardTimeline
    @AppStorage("editor.inspectorWidth") private var savedInspector = Self.standardInspector
    /// O tamanho durante o arrasto de uma divisória: só ao soltar vai para os Ajustes. Gravar no UserDefaults a cada passo
    /// do mouse avisava toda a janela pelos Ajustes, além do layout que o arrasto já pede.
    @State private var live: [Panel: Double] = [:]
    private enum Panel { case timeline, inspector }
    private var timelineHeight: Double { live[.timeline] ?? savedTimeline }
    private var inspectorWidth: Double { live[.inspector] ?? savedInspector }

    private func resizing(_ panel: Panel, saved: Binding<Double>) -> Binding<Double> {
        Binding(get: { live[panel] ?? saved.wrappedValue }, set: { live[panel] = $0 })
    }

    private func commit(_ panel: Panel, saved: Binding<Double>) {
        if let size = live.removeValue(forKey: panel) { saved.wrappedValue = size }
    }

    /// Volta o inspetor e os tamanhos dos painéis ao padrão, em todas as janelas de editor.
    static func restoreLayout() {
        for key in ["editor.showInspector", "editor.timelineHeight", "editor.inspectorWidth"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    static let standardTimeline = 285.0  // com a barra de controles e as faixas mais altas
    private static let minimumTimeline = 160.0
    static let standardInspector = 348.0  // a coluna de ícones mais o conteúdo
    private static let gap = Double(Design.Space.md) / 2  // o mesmo vão fino entre os painéis e na borda da janela
    private static let minPreview = (width: 360.0, height: 200.0)  // o vídeo nunca some espremido

    var body: some View {
        Group {
            if model.videoOnly {
                // Só acontece já num espaço de tela cheia (ver `toggleVideoOnly`), onde a barra da janela aparece ao
                // levar o mouse ao topo: o vídeo pode ocupar também a faixa dela.
                PreviewArea(model: model, info: info).ignoresSafeArea()
            } else {
                panels
            }
        }
        .windowCanvas()
        .overlay(alignment: .topTrailing) { ExportCard(model: model) }
        // O ⌘A é o Selecionar Tudo do menu Editar: no campo de texto ele responde antes e seleciona o texto.
        .onCommand(#selector(NSResponder.selectAll(_:))) { model.selectAll() }
        // Copiar, Recortar e Colar do menu Editar, do mesmo jeito: no campo de texto eles são do texto. Sem ação, o item fica indisponível.
        .onCommand(#selector(NSText.copy(_:)), perform: model.pasteboardCommand(.copy))
        .onCommand(#selector(NSText.cut(_:)), perform: model.pasteboardCommand(.cut))
        .onCommand(#selector(NSText.paste(_:)), perform: model.pasteboardCommand(.paste))
        .toolbar(model.videoOnly ? .hidden : .automatic, for: .windowToolbar)
        .toolbar { toolbar }
        .background(WindowReader { model.window = $0 })
        // O vídeo só toma a janela quando ela já entrou no espaço de tela cheia: se a tela cheia não acontecer, o
        // editor fica como está, com a barra da janela (fechar, arrastar) à mão.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { note in
            if note.object as? NSWindow === model.window, model.ownsFullScreen { model.videoOnly = true }
        }
        // Saindo da tela cheia pelo botão verde ou por ⌃⌘F, o editor volta inteiro.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willExitFullScreenNotification)) { note in
            guard note.object as? NSWindow === model.window else { return }
            model.videoOnly = false
            model.ownsFullScreen = false
        }
        .fileImporter(isPresented: Binding(get: { model.importingPresenter }, set: { model.importingPresenter = $0 }),
                      allowedContentTypes: [.movie]) { result in
            if case .success(let url) = result { model.importPresenter(url) }
        }
        .fileImporter(isPresented: Binding(get: { model.importing != nil }, set: { if !$0 { model.importing = nil } }),
                      allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result { model.importMedia(url) }
        }
        .sheet(isPresented: Binding(get: { model.showingShortcuts }, set: { model.showingShortcuts = $0 })) {
            EditorShortcutsSheet()
        }
        .sheet(isPresented: Binding(get: { model.editingCaptions }, set: { model.editingCaptions = $0 })) { CaptionEditor(model: model) }
        .sheet(isPresented: Binding(get: { model.previewingCut }, set: { model.previewingCut = $0 })) {
            CutPreview(model: model)
        }
        .focusedSceneValue(\.editor, model)
        .background { ExtraKeys(model: model) }
        // Esc fecha primeiro a mira, que pode estar sobre a tela cheia ou o GIF.
        .onExitCommand {
            if model.pickingBlur { model.pickingBlur = false }
            else if model.pickingFocus { model.pickingFocus = false }
            else if model.videoOnly { toggleVideoOnly(model) }
            else if model.gifWindow != nil { model.gifWindow = nil }
            else { model.chooseTool(range: false) }
        }
    }

    static let strip = 44.0  // a coluna de ícones do inspetor
    private static let minPanel = 260.0

    /// Os limites de largura do inspetor em `inner` pontos, com a coluna de ícones (`strip`): o vídeo nunca fica abaixo
    /// do mínimo.
    static func inspectorRange(inner: Double) -> ClosedRange<Double> {
        let minInspector = minPanel + strip
        return minInspector...max(minInspector, min(560 + strip, inner - minPreview.width - PanelDivider.thickness))
    }

    /// Os limites de altura da linha do tempo em `inner` pontos: o vídeo nunca fica abaixo do mínimo, e ela não passa do
    /// que a barra de controles (38 + 1 do divisor) e as faixas ocupam, que seria só vazio.
    static func timelineRange(inner: Double, lanes: Int) -> ClosedRange<Double> {
        minimumTimeline...max(minimumTimeline, min(inner - minPreview.height - PanelDivider.thickness, 39 + EditorTimeline.contentHeight(lanes: lanes)))
    }

    /// A altura do painel quando as faixas passam de `old` a `new`: a faixa que entra ou sai leva a altura dela junto,
    /// e o que estava à vista continua à vista. Parte do que as faixas ocupavam, nunca de um vazio salvo acima disso.
    static func timelineHeight(_ height: Double, lanes old: Int, to new: Int) -> Double {
        let previous = EditorTimeline.contentHeight(lanes: old)
        let visible = min(max(height, minimumTimeline), 39 + previous)
        return max(minimumTimeline, visible + EditorTimeline.contentHeight(lanes: new) - previous)
    }

    private var panels: some View {
        GeometryReader { geometry in
            let inner = CGSize(width: geometry.size.width - 2 * Self.gap, height: geometry.size.height - 2 * Self.gap)
            // O máximo de cada painel é o que sobra deixando o vídeo no tamanho mínimo; numa janela pequena, o mínimo vale.
            let timelineRange = Self.timelineRange(inner: inner.height, lanes: model.timelineLanes)
            let inspectorRange = Self.inspectorRange(inner: inner.width)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    // Recolhido, o inspetor fica só com a coluna de ícones.
                    EditorPanel { EditorInspector(model: model, info: info) }
                        .frame(width: showInspector ? min(max(inspectorWidth, inspectorRange.lowerBound), inspectorRange.upperBound)
                                                    : Self.strip)
                    if showInspector {
                        PanelDivider(axis: .column, leading: true, size: resizing(.inspector, saved: $savedInspector),
                                     range: inspectorRange, standard: Self.standardInspector) { commit(.inspector, saved: $savedInspector) }
                    } else {
                        Color.clear.frame(width: PanelDivider.thickness)
                    }
                    EditorPanel { PreviewArea(model: model, info: info) }
                }
                PanelDivider(axis: .row, size: resizing(.timeline, saved: $savedTimeline), range: timelineRange,
                             standard: Self.standardTimeline) { commit(.timeline, saved: $savedTimeline) }
                EditorPanel {
                    VStack(spacing: 0) {
                        if model.gifWindow != nil { gifBar }
                        else if model.hasRange { RangeBar(model: model) }
                        else { TransportBar(model: model) }
                        Rectangle()
                            .fill(Design.Surface.divider)
                            .frame(height: 1)
                        EditorTimeline(model: model, info: info)
                    }
                }
                .frame(height: min(max(timelineHeight, timelineRange.lowerBound), timelineRange.upperBound))
            }
            .padding(Self.gap)
        }
    }

    /// O peso estimado e o limite de 10 MB são exclusivos do GIF.
    @ViewBuilder
    private var gifBar: some View {
        if let window = model.gifWindow {
            let length = window.upperBound - window.lowerBound
            let jxl = model.edits.export.format == .jxl
            let option = model.animationOption
            let ready = model.video != nil && !model.isRebuilding && model.rebuildError == nil && option != nil && !model.exportJob.isRunning
            HStack(spacing: Design.Space.md) {
                PlayButton(model: model).labelStyle(.iconOnly).buttonStyle(.plain)
                Text(TimeRange.durationLabel(length)).fontWeight(.semibold)
                let times = "\(formatTime(window.lowerBound)) – \(formatTime(window.upperBound))"
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: times)
                    if let option {
                        Text(verbatim: "\(option.shortSide)p · \(option.fps) fps")
                    } else {
                        Text("Calculando…")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if !jxl, let choice = model.gifChoice {
                    let weight = String(localized: "cerca de \(Int64(choice.bytes).formatted(.byteCount(style: .file)))")
                    if choice.fits {
                        Text(weight).foregroundStyle(.secondary)
                    } else {
                        Label(weight, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .tooltip("Não cabe em 10 MB, o limite do GitHub. Encurte o trecho.")
                    }
                }
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Self.pill("Ajustes", "slider.horizontal.3", filled: false) { model.exporting = true }
                        Self.pill("Cancelar", "xmark", filled: false) { model.gifWindow = nil }
                    }
                    HStack {
                        Button("Ajustes", systemImage: "slider.horizontal.3") { model.exporting = true }
                            .chromeButton().clickable().tooltip("Ajustes")
                        Button("Cancelar", systemImage: "xmark") { model.gifWindow = nil }
                            .chromeButton().clickable().tooltip("Cancelar", shortcut: "esc")
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                }
                Self.pill(jxl ? "Exportar JXL" : "Exportar GIF", "square.and.arrow.up", filled: true) { model.exportAnimationWindow() }
                    .disabled(!ready)
                    .opacity(ready ? 1 : 0.4)
            }
            .monospacedDigit()
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: 38)
        }
    }

    // Estilos em destaque secundário e Exportar, a ação principal, à direita da barra. O botão do inspetor fica no
    // próprio painel; desfazer, dividir e o resto, na barra de reprodução.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if #available(macOS 26, *) {
            // Sem o vidro da barra atrás: as pílulas já têm o fundo delas.
            ToolbarItem { stylesButton }
                .sharedBackgroundVisibility(.hidden)
            ToolbarSpacer(.fixed)
            ToolbarItem { exportButton }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem { stylesButton }
            ToolbarItem { exportButton }
        }
    }

    private var stylesButton: some View {
        Self.pill("Estilos", "paintpalette", filled: false) { showingStyles.toggle() }
            .popover(isPresented: $showingStyles, arrowEdge: .bottom) { EditorStyles(model: model, info: info) }
    }

    private var exportButton: some View {
        Self.pill("Exportar", "square.and.arrow.up", filled: true) { model.exporting.toggle() }
            .tooltip("Exportar", shortcut: EditorShortcut.export.label)
            .popover(isPresented: Binding(get: { model.exporting }, set: { model.exporting = $0 }), arrowEdge: .bottom) {
                ExportPanel(model: model)
            }
            // O último da barra: a mesma folga da borda que os botões de fechar têm do outro lado (~20 pt no total).
            // Depois do balão, para a seta dele apontar o meio da pílula.
            .padding(.trailing, 12)
    }

    /// Pílula da barra desenhada aqui: na barra do macOS 26 o `.glassProminent` sai cinza, como um botão comum.
    /// Cheia (azul, texto branco) para a ação principal; clara (azul a 15%, texto azul) para a secundária.
    private static func pill(_ title: LocalizedStringKey, _ icon: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .labelStyle(.titleAndIcon)
                .foregroundStyle(filled ? AnyShapeStyle(Color.white) : AnyShapeStyle(.tint))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(filled ? Design.accentFill : AnyShapeStyle(Color.accentColor.opacity(0.15)), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .clickable()
    }
}

/// Teclas extras para comandos do menu: ⌘⌫ e ⌦ apagam a seleção, Home e End vão ao começo e ao fim. Fica à parte
/// para só ela redesenhar quando um campo de texto ganha ou perde o foco.
private struct ExtraKeys: View {
    let model: EditorModel
    @FocusedValue(\.typing) private var typing
    @State private var escapeMonitor: Any?

    var body: some View {
        ZStack {
            Group {
                Button("Apagar seleção") { model.deleteSelection() }.shortcut(.deleteCommand, typing: typing)
                Button("Apagar seleção") { model.deleteSelection() }.shortcut(.deleteForward, typing: typing)
            }
            .disabled(model.selected.isEmpty && !model.hasRange)
            Button(EditorShortcut.homeKey.title) { model.seek(to: 0) }.shortcut(.homeKey, typing: typing)
            Button(EditorShortcut.endKey.title) { model.seek(to: model.duration) }.shortcut(.endKey, typing: typing)
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { [weak model] in
            // Sem controle em foco, a linha do tempo não recebe onExitCommand.
            escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak model] event in
                let handled = MainActor.assumeIsolated { () -> Bool in
                    guard event.keyCode == 53, event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
                          let model, model.canExitRange, let window = model.window, event.window === window,
                          window.isKeyWindow, window.attachedSheet == nil,
                          (window.firstResponder as? NSTextView)?.isEditable != true else { return false }
                    model.chooseTool(range: false)
                    return true
                }
                return handled ? nil : event
            }
        }
        .onDisappear {
            if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
            escapeMonitor = nil
        }
    }
}

/// "1:05.3"
func formatTime(_ t: Double) -> String {
    let t = (max(0, t) * 10).rounded() / 10
    let minutes = Int(t) / 60
    return String(format: "%d:%04.1f", minutes, t - Double(minutes * 60))
}

/// Avisa em qual janela o editor está: a tela cheia é pedida a ela, e não à que estiver na frente.
private struct WindowReader: NSViewRepresentable {
    let found: (NSWindow) -> Void

    func makeNSView(context: Context) -> Reader {
        let view = Reader()
        view.found = found
        return view
    }

    func updateNSView(_ view: Reader, context: Context) { view.found = found }

    final class Reader: NSView {
        var found: ((NSWindow) -> Void)?
        // Só a janela de verdade: uma vista trocada pelo SwiftUI avisa "sem janela" ao sair e apagaria a guardada.
        override func viewDidMoveToWindow() { if let window { found?(window) } }
    }
}
