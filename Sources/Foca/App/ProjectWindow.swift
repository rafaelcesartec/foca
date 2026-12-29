import AppKit
import SwiftUI

/// A janela única do Foca: o projeto aberto (`model.openProject`) ou a página Início. No editor, a barra do topo mostra
/// "Início / nome do projeto": Início volta para a página, e o nome renomeia o projeto no lugar.
struct ProjectWindow: View {
    let model: AppModel
    @FocusedValue(\.editor) private var editor
    @State private var renamingTitle = false
    @State private var window: NSWindow?

    var body: some View {
        Group {
            if let folder = model.openProject {
                let project = Project(folder: folder)
                EditorView(project: project)
                    .id(folder)
                    .onDisappear { renamingTitle = false }
                    .toolbar(removing: .title)
                    .toolbar { editorToolbar(for: project) }
                    .focusedSceneValue(\.typing, renamingTitle ? true : nil)
            } else {
                // O mesmo "Início" da barra do editor, no mesmo lugar: trocar de página não mexe no topo.
                LibraryView(model: model)
                    .navigationTitle("Início")
                    .toolbar(removing: .title)
                    .toolbar { navigationItem(homeLabel) }
            }
        }
        // Uma gravação aberta, apagada ou renomeada no meio da mudança se perderia entre as duas pastas.
        .disabled(model.movingFolder)
        .overlay {
            if model.movingFolder {
                ProgressView("Movendo as gravações…")
                    .padding(Design.Space.lg)
                    .glassBackground(in: Design.shape(Design.Radius.panel))
            }
        }
        // Fechar a janela fecha o projeto (e o editor salva ao sair): não fica um editor vivo, com player, numa janela escondida.
        .background(MainWindow(found: { window = $0 }, closed: { model.openProject = nil }))
        .onChange(of: model.openProject) {
            if $1 == nil {
                RenderContext.releaseCaches()
                Waveforms.shared.clear()
            }
        }
        // Projeto movido para o Lixo (aqui, na página Início ou no Finder): a janela volta para o Início.
        .onChange(of: model.libraryRevision) {
            if let folder = model.openProject, !FileManager.default.fileExists(atPath: folder.path) { model.openProject = nil }
        }
        // O `openWindow` do modelo vem do ícone da barra (`OpenWindowSource`): guardar o desta janela a prenderia
        // na memória depois de fechada.
        .task { model.launchCheck() }
    }

    private var homeLabel: some View {
        Label("Início", systemImage: "house").labelStyle(.titleAndIcon).font(.headline)
    }

    @ToolbarContentBuilder
    private func navigationItem(_ content: some View) -> some ToolbarContent {
        if #available(macOS 26, *) {
            ToolbarItem(placement: .navigation) { content }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .navigation) { content }
        }
    }

    @ToolbarContentBuilder
    private func editorToolbar(for project: Project) -> some ToolbarContent {
        // "Início /" e o nome em itens separados, cada um no tamanho ideal (`fixedSize`): num item só, o macOS guardava a
        // largura de quando a barra abriu, e renomear apertava tudo (o "Início" virava "I…") ou deixava sobra.
        navigationItem(HStack(spacing: 6) {
            Button { model.show(.home) } label: { homeLabel }
                .buttonStyle(.plain)
                .clickable()
                .tooltip("Início", shortcut: EditorShortcut.label(KeyboardShortcut("l", modifiers: [.command, .shift])))
            Text("/").font(.headline).foregroundStyle(.tertiary).accessibilityHidden(true)
        }
        // O item do nome vem encostado no deste: o mesmo espaço do outro lado deixa a barra no meio.
        .padding(.trailing, 6)
        .fixedSize())
        navigationItem(ProjectTitle(model: model, project: project, externalTitle: editor?.title, window: window,
                                    editing: $renamingTitle).fixedSize())
        // O espaço flexível empurra Estilos e Exportar para a direita; sem ele ficam colados no título.
        if #available(macOS 26, *) {
            ToolbarSpacer(.flexible)
        }
    }
}

/// Nome do projeto na barra: um clique edita no lugar; vazio volta à data da gravação.
private struct ProjectTitle: View {
    let model: AppModel
    let project: Project
    let externalTitle: String?
    let window: NSWindow?
    @Binding var editing: Bool
    @Environment(\.appearsActive) private var appearsActive
    @State private var entry = LibraryEntry()
    @State private var dateText = ""
    @State private var draft = ""
    @State private var endObserver: NSObjectProtocol?

    private var displayTitle: String { entry.title ?? (dateText.isEmpty ? project.dateText() : dateText) }

    var body: some View {
        Group {
            if editing {
                TextField("Título da gravação", text: $draft, prompt: Text(dateText))
                    .textFieldStyle(.roundedBorder)
                    .font(.headline)
                    .frame(width: 220)
                    .accessibilityLabel("Título da gravação")
                    .onAppear { focusField() }
                    .onDisappear { removeEndObserver() }
                    .onKeyPress(.escape) {
                        editing = false
                        return .handled
                    }
                    .onSubmit { commit() }
            } else {
                Button(action: begin) {
                    Text(displayTitle)
                        .font(.headline)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .clickable()
                .help("Clique para renomear")
                .accessibilityLabel(displayTitle)
                .accessibilityAction(named: "Renomear") { begin() }
            }
        }
        .onAppear { reload() }
        .onChange(of: project) {
            editing = false
            reload()
        }
        .onChange(of: model.libraryRevision) { reload() }
        .onChange(of: externalTitle) { reload() }
        .onChange(of: appearsActive) { if $1 { reload() } }
    }

    private func reload() {
        entry = project.loadEntry()
        dateText = project.dateText()
    }

    private func begin() {
        guard !editing else { return }
        reload()
        draft = entry.title ?? ""
        editing = true
    }

    private func commit() {
        guard editing else { return }
        editing = false
        model.rename(project, to: draft)
        reload()
    }

    private func focusField() {
        // A NSToolbar monta o item fora da árvore de foco da cena: seleciona o NSTextField assim que entra.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            guard editing, let items = (window ?? NSApp.keyWindow)?.toolbar?.items else { return }
            for item in items {
                if let view = item.view, let field = Self.editableTextField(in: view) {
                    field.selectText(nil)
                    removeEndObserver()
                    endObserver = NotificationCenter.default.addObserver(
                        forName: NSControl.textDidEndEditingNotification, object: field, queue: .main
                    ) { _ in
                        MainActor.assumeIsolated { commit() }
                    }
                    break
                }
            }
        }
    }

    private func removeEndObserver() {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
    }

    private static func editableTextField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        for subview in view.subviews {
            if let field = editableTextField(in: subview) { return field }
        }
        return nil
    }
}

/// Ajustes da janela do Foca e o aviso de que ela fechou.
private struct MainWindow: NSViewRepresentable {
    let found: (NSWindow) -> Void
    let closed: () -> Void

    func makeNSView(context: Context) -> WindowView {
        let view = WindowView()
        view.found = found  // antes de entrar na janela, que é quando ela é avisada
        view.closed = closed
        return view
    }
    func updateNSView(_ view: WindowView, context: Context) {
        view.found = found
        view.closed = closed
    }

    final class WindowView: NSView {
        var found: ((NSWindow) -> Void)?
        var closed: (() -> Void)?

        override func viewDidMoveToWindow() {
            guard let window else { return }
            // Com o Foca fora do Dock, a janela nasce com o app só na barra de menus e o macOS não a deixa ir para tela
            // cheia: o botão verde vira zoom e o botão de tela cheia do vídeo não faz nada.
            window.collectionBehavior.subtract([.fullScreenNone, .fullScreenAuxiliary])
            window.collectionBehavior.insert(.fullScreenPrimary)
            let found = found
            DispatchQueue.main.async {  // fora da atualização da tela em andamento
                found?(window)
                CloseGuard.main.watch(window)
            }
            NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification,
                                                   object: window)
        }

        @objc private func windowWillClose(_ note: Notification) { closed?() }
    }
}

/// Com uma exportação em curso, pergunta antes de fechar a janela pelo botão vermelho ou por ⌘W. O SwiftUI só avisa depois que ela fechou, e o delegado da
/// janela é dele: este entra na frente, responde só a esta pergunta e repassa todo o resto.
@MainActor final class CloseGuard: NSObject, NSWindowDelegate {
    static let main = CloseGuard()  // a janela guarda o delegado sem segurá-lo, e o conteúdo dela é desfeito ao fechar
    var mayClose: () -> Bool = { ExportJob.running == 0 || Dialogs.confirmInterruptExport() }
    // `nonisolated(unsafe)`: a janela só fala com o delegado na thread principal.
    nonisolated(unsafe) private weak var original: (any NSWindowDelegate)?

    func watch(_ window: NSWindow) {
        guard !(window.delegate is CloseGuard) else { return }
        original = window.delegate
        window.delegate = self
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        mayClose() && original?.windowShouldClose?(sender) ?? true
    }

    override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || original?.responds(to: selector) == true
    }

    override func forwardingTarget(for selector: Selector!) -> Any? { original }
}
