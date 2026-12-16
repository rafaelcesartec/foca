import SwiftUI

/// O que os comandos do menu Arquivo fazem na biblioteca em foco.
struct LibraryActions: Equatable {
    let hasSelection: Bool
    let open: () -> Void
    let duplicate: () -> Void
    let reveal: () -> Void
    let trash: () -> Void
    let search: () -> Void

    // As closures leem o estado da página na hora do clique, então só o que o menu mostra conta como mudança. Com
    // closures novas a cada corpo, o valor em foco mudava sempre, o menu e a janela se refaziam e a página travava.
    static func == (a: Self, b: Self) -> Bool { a.hasSelection == b.hasSelection }
}

extension FocusedValues {
    @Entry var library: LibraryActions?
}

/// Menu Arquivo: nova gravação e as ações do cartão selecionado, com os atalhos de sempre do Mac.
struct LibraryCommands: Commands {
    let model: AppModel
    @FocusedValue(\.library) private var library

    var body: some Commands {
        // Os Ajustes abrem no Início, na janela do Foca, e não numa janela à parte.
        CommandGroup(replacing: .appSettings) {
            Button("Ajustes…") { model.show(.settings) }
                .keyboardShortcut(",")
        }
        CommandGroup(after: .appInfo) {
            Button("Procurar atualizações…") { Task { await model.updater.check(manual: true) } }
        }
        CommandGroup(replacing: .newItem) {
            Button(model.session.state == .idle ? "Nova gravação" : "Parar gravação") { model.toggle() }
                .keyboardShortcut("n")
                .disabled(model.session.state == .finishing)
            Button("Início") { model.show(.home) }
                .keyboardShortcut("l", modifiers: [.command, .shift])
        }
        CommandGroup(after: .newItem) {
            Divider()
            Button("Buscar projetos") { library?.search() }
                .keyboardShortcut("f")
                .disabled(library == nil)
            Group {
                Button("Abrir") { library?.open() }
                    .keyboardShortcut("o")
                Button("Duplicar") { library?.duplicate() }  // sem ⌘D: no editor ele duplica o trecho
                Button("Mostrar no Finder") { library?.reveal() }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                Divider()
                Button("Mover para o Lixo") { library?.trash() }
                    .keyboardShortcut(.delete)
            }
            .disabled(library?.hasSelection != true)
        }
    }
}

/// Para onde as setas levam a seleção numa grade de `columns` colunas com `count` itens.
enum GridNavigation {
    static func move(from index: Int?, _ key: KeyEquivalent, columns: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        guard let index else { return 0 }  // sem seleção, qualquer seta escolhe o primeiro
        let columns = max(columns, 1)
        let target = switch key {
        case .leftArrow: index - 1
        case .rightArrow: index + 1
        case .upArrow: index - columns
        case .downArrow: index + columns
        case .home: 0
        case .end: count - 1
        default: index
        }
        return min(max(target, 0), count - 1)
    }
}

struct LibraryView: View {
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive
    @State private var items: [LibraryItem] = []
    @State private var query = ""
    @State private var renaming: URL?
    @State private var draft = ""
    @State private var loaded = false
    @State private var selection: URL?
    /// Modo "Selecionar": os cartões marcados para mover juntos para o Lixo; `anchor` é de onde o ⇧-clique estende.
    @State private var picking = false
    @State private var marked: Set<URL> = []
    @State private var anchor: URL?
    @State private var columns = 1
    @State private var compact = false
    @FocusState private var focused: Bool
    @FocusState private var searching: Bool
    @AppStorage(SettingsKey.agentSetupComplete) private var agentSetupComplete = false
    @AppStorage("home.period") private var period = LibraryPeriod.all
    @AppStorage("home.sort") private var sort = LibrarySort.edited
    @AppStorage("home.reversed") private var reversed = false

    private nonisolated static let cardWidth: CGFloat = 280, spacing: CGFloat = Design.Space.lg, padding: CGFloat = Design.Space.xl
    private static let gap = Design.Space.md / 2  // o mesmo vão fino do editor entre o painel e a borda da janela
    /// Abaixo disto a barra lateral fica só com ícones: com 640 pt (o mínimo do editor) sobra largura para os filtros.
    private nonisolated static let compactBelow: CGFloat = 820

    var body: some View {
        HStack(spacing: 0) {
            LibrarySidebar(model: model, compact: compact)
            EditorPanel {
                if model.showsSettingsAtHome {
                    SettingsView(model: model).frame(maxWidth: 560).frame(maxWidth: .infinity)
                } else if !agentSetupComplete {
                    AgentWelcomeView().frame(maxWidth: 560).frame(maxWidth: .infinity)
                } else {
                    page
                }
            }
            .padding(Self.gap)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width < Self.compactBelow } action: { compact = $0 }
        // O ⌘A é o Selecionar Tudo do menu Editar: no campo de busca ele responde antes e seleciona o texto.
        .onCommand(#selector(NSResponder.selectAll(_:))) { if picking { marked.formUnion(visible.map(\.id)) } }
        .frame(minWidth: 640, minHeight: 360)
        .windowCanvas()
        .focusedSceneValue(\.library, LibraryActions(
            hasSelection: selectedItem != nil && renaming == nil && !searching && !picking,
            open: { open(selection) },
            duplicate: { if let item = selectedItem { duplicate(item) } },
            reveal: { if let item = selectedItem { NSWorkspace.shared.activateFileViewerSelecting([item.project.folder]) } },
            trash: { trashSelection() },
            search: { searching = true }))
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            content
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Design.Space.lg) {
            HStack(alignment: .firstTextBaseline, spacing: Design.Space.md) {
                Text("Seus projetos").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                if loaded {
                    Text(visible.count == 1 ? "1 projeto" : "\(visible.count) projetos").foregroundStyle(.secondary)
                }
            }
            if !items.isEmpty {
                searchField
                filters
                if picking { selectionBar }  // logo abaixo dos filtros, acima da grade, como no Recordly
            }
        }
        .padding([.horizontal, .top], Self.padding)
        .padding(.bottom, Design.Space.lg)
    }

    private var searchField: some View {
        let shape = Design.shape(Design.Radius.tile)
        return HStack(spacing: Design.Space.md) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Buscar projetos…", text: $query)
                .textFieldStyle(.plain)
                .focused($searching)
                .focusedValue(\.typing, true)
                .onSubmit { focused = true }
                .onExitCommand {
                    query = ""
                    focused = true
                }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .clickable()
                    .tooltip("Limpar")
                    .accessibilityLabel("Limpar a busca")
            }
        }
        .padding(.horizontal, Design.Space.lg)
        .frame(height: 34)
        .background(Design.Surface.card, in: shape)
        .overlay(shape.strokeBorder(Design.Surface.rim, lineWidth: 0.5))
    }

    private var filters: some View {
        HStack(spacing: Design.Space.sm) {
            ForEach(LibraryPeriod.allCases) { option in
                chip(active: period == option) { period = option } label: { Text(option.title) }
            }
            chip(active: picking) { picking ? endPicking() : startPicking() } label: {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.square")
                    if !compact { Text("Selecionar") }  // sem largura para o texto, só o ícone
                }
            }
            .tooltip("Selecionar vários projetos")
            .accessibilityLabel("Selecionar")
            Spacer(minLength: Design.Space.md)
            Picker("Ordem", selection: $sort) {
                ForEach(LibrarySort.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            Button { reversed.toggle() } label: { Image(systemName: reversed ? "arrow.up" : "arrow.down") }
                .chromeButton()
                .clickable()
                .tooltip("Inverter a ordem")
                .accessibilityLabel("Inverter a ordem")
                .accessibilityValue(reversed ? "Invertida" : "Normal")
        }
    }

    /// Um botão em pílula da linha de filtros: o período e o "Selecionar".
    private func chip<Label: View>(active: Bool, action: @escaping () -> Void,
                                   @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) { label() }
            .buttonStyle(.plain)
            .font(.subheadline)
            .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .padding(.horizontal, Design.Space.md)
            .padding(.vertical, 4)
            .background(active ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(.clear), in: Capsule())
            .contentShape(Capsule())
            .clickable()
            .accessibilityAddTraits(active ? .isSelected : [])
    }

    /// A barra do modo Selecionar, embaixo da página como no Recordly: marcar ou desmarcar os visíveis, quantos estão
    /// marcados, mover para o Lixo e cancelar.
    private var selectionBar: some View {
        let shape = Design.shape(Design.Radius.tile)
        let count = markedVisible.count
        let all = LibrarySelection.allMarked(visible.map(\.id), marked: marked)
        return HStack(spacing: Design.Space.lg) {
            Button(all ? "Desmarcar tudo" : "Selecionar todos os visíveis") {
                if all { marked = [] } else { marked.formUnion(visible.map(\.id)) }
            }
            .buttonStyle(.plain)
            .clickable()
            .disabled(visible.isEmpty)
            Text(LibrarySelection.countText(count)).foregroundStyle(.secondary).monospacedDigit()
            Spacer(minLength: Design.Space.md)
            Button { trashMarked() } label: { Label("Mover para o Lixo…", systemImage: "trash") }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .clickable()
                .disabled(count == 0)
            Button("Cancelar") { endPicking() }
                .buttonStyle(.plain)
                .clickable()
        }
        .font(.subheadline)
        .padding(.horizontal, Design.Space.lg)
        .padding(.vertical, Design.Space.md)
        .background(Design.Surface.card, in: shape)
        .overlay(shape.strokeBorder(Design.Surface.rim, lineWidth: 0.5))
    }

    @ViewBuilder
    private var content: some View {
        Group {
            if !loaded {
                Color.clear  // antes de ler a pasta, nada: sem piscar "nenhum resultado"
            } else if items.isEmpty {
                ContentUnavailableView {
                    Label("Nenhuma gravação ainda", systemImage: "video")
                } description: {
                    Text("Grave a tela pelo botão Nova gravação, pelo ícone do Foca na barra de menus, com ⌘N ou com \(HotKey.record.label).")
                } actions: {
                    // Fora do estilo de vidro: o da barra lateral já é o de destaque da tela.
                    NewRecordingButton(model: model, prominent: false)
                }
            } else if visible.isEmpty {
                ContentUnavailableView {
                    Label("Nenhum resultado", systemImage: "magnifyingglass")
                } description: {
                    Text(noResultText)
                }
            } else {
                grid
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { focused = true }
        .task(id: model.libraryRevision) { await reload() }
        // De volta à janela: mostra o que o editor exportou ou o `foca` renomeou nesse meio-tempo.
        .onChange(of: appearsActive) { if $1 { Task { await reload() } } }
    }

    /// O que mudar na busca ou no filtro para aparecer algo.
    private var noResultText: LocalizedStringResource {
        let word = query.trimmingCharacters(in: .whitespaces)
        switch (word.isEmpty, period) {
        case (true, .all): return "Nenhum projeto."
        case (true, _): return "Nenhum projeto editado nos \(String(localized: period.title).lowercased()). Escolha Todos para ver os demais."
        case (false, .all): return "Nenhum projeto com “\(word)” no título ou na data. Tente outra busca."
        case (false, _): return "Nenhum projeto com “\(word)” nos \(String(localized: period.title).lowercased()). Tente outra busca ou escolha Todos."
        }
    }

    private var grid: some View {
        ScrollViewReader { scroller in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.cardWidth), spacing: Self.spacing)],
                          spacing: Self.spacing) {
                    ForEach(visible) { item in
                        card(item)
                            .id(item.id)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.94).combined(with: .opacity))
                    }
                }
                .padding([.horizontal, .bottom], Self.padding)
                .animation(Design.smooth(reduceMotion), value: visible.map(\.id))
                // Quantas colunas cabem, para ↑ e ↓ pularem uma linha inteira.
                .onGeometryChange(for: Int.self) { proxy in
                    Int((proxy.size.width - 2 * Self.padding + Self.spacing) / (Self.cardWidth + Self.spacing))
                } action: { columns = max($0, 1) }
            }
            .softScrollEdge()
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end]) { press in
                guard renaming == nil, !picking else { return .ignored }
                if press.key == .downArrow, press.modifiers.contains(.command) { return open(selection) }
                let index = visible.firstIndex { $0.id == selection }
                guard let next = GridNavigation.move(from: index, press.key, columns: columns, count: visible.count)
                else { return .ignored }
                selection = visible[next].id
                withAnimation(Design.snappy(reduceMotion)) { scroller.scrollTo(visible[next].id) }
                return .handled
            }
            // Como no Finder: Return renomeia no próprio cartão; abrir é o clique, ⌘↓ ou ⌘O.
            .onKeyPress(.return) {
                guard renaming == nil, !picking, let item = selectedItem else { return .ignored }
                startRename(item)
                return .handled
            }
            // A tecla Delete do Mac (⌫) e a Delete para a frente (⌦); ⌘⌫ vem pelo menu Arquivo.
            .onKeyPress(keys: [.delete, .deleteForward]) { _ in trashSelection() }
            .onDeleteCommand { trashSelection() }
            .onExitCommand {
                if renaming != nil { cancelRename() } else if picking { endPicking() } else { selection = nil }
            }
            .onTapGesture { if renaming != nil { commitRename() } else { selection = nil } }
        }
    }

    private func reload() async {
        items = await LibraryItem.loadAll()
        loaded = true
        if let selection, !items.contains(where: { $0.id == selection }) { self.selection = nil }
        if let renaming, !items.contains(where: { $0.id == renaming }) { self.renaming = nil }
    }

    private var visible: [LibraryItem] {
        LibraryItem.arrange(LibraryItem.filter(items, query: query), period: period, sort: sort, reversed: reversed)
    }
    private var selectedItem: LibraryItem? { visible.first { $0.id == selection } }
    /// Só os marcados que a busca e o período ainda mostram: o que some da tela nunca vai para o Lixo escondido.
    private var markedVisible: [LibraryItem] { visible.filter { marked.contains($0.id) } }

    private func startPicking() {
        picking = true
        selection = nil
        focused = true  // para o Esc e o ⌘A valerem de imediato
    }

    private func endPicking() {
        picking = false
        marked = []
        anchor = nil
        focused = true
    }

    /// Marca ou desmarca o cartão; com ⇧ marca tudo entre o último clicado e este.
    private func toggleMark(_ id: URL, extend: Bool) {
        if extend, let anchor {
            marked.formUnion(LibrarySelection.range(in: visible.map(\.id), from: anchor, to: id))
        } else {
            if !marked.insert(id).inserted { marked.remove(id) }
            anchor = id
        }
    }

    /// Uma confirmação só; se nenhum foi (cancelou ou todos falharam), o modo continua para tentar de novo.
    private func trashMarked() {
        if model.trash(markedVisible.map(\.project)) > 0 { endPicking() }
    }

    private func startRename(_ item: LibraryItem) {
        if renaming != nil, renaming != item.id { commitRename() }
        selection = item.id
        draft = item.entry.title ?? ""
        renaming = item.id
    }

    /// A cópia aparece ao lado da original já com o nome em edição, como o Duplicar do Finder.
    private func duplicate(_ item: LibraryItem) {
        Task {
            guard let copy = await model.duplicate(item.project) else { return }
            await reload()
            // Pelo nome da pasta: a URL que a biblioteca remonta pode não ser igual à da cópia, letra por letra.
            if let item = items.first(where: { $0.project.name == copy.name }) { startRename(item) }
        }
    }

    private func commitRename() {
        guard let id = renaming else { return }
        renaming = nil
        if let i = items.firstIndex(where: { $0.id == id }) {
            model.rename(items[i].project, to: draft)
            items[i].entry = items[i].project.loadEntry()
        }
        focused = true
    }

    private func cancelRename() {
        guard renaming != nil else { return }
        renaming = nil
        focused = true
    }

    private func card(_ item: LibraryItem) -> some View {
        ProjectCard(item: item, selected: picking ? marked.contains(item.id) : selection == item.id,
                    editing: renaming == item.id, marked: picking ? marked.contains(item.id) : nil, draft: $draft,
                    onCommit: commitRename, onCancel: cancelRename) { actions(item) }
            .clickable()
            .contentShape(.rect)  // o clique abre em qualquer ponto do cartão, também na miniatura
            .onTapGesture {
                if picking {
                    toggleMark(item.id, extend: NSEvent.modifierFlags.contains(.shift))  // ⌘-clique é o clique comum
                    return
                }
                guard renaming != item.id else { return }
                commitRename()
                open(item.id)
            }
            .contextMenu { if !picking { actions(item) } }
    }

    /// As ações de um projeto: o botão direito e o "…" do cartão mostram as mesmas.
    @ViewBuilder
    private func actions(_ item: LibraryItem) -> some View {
        Button("Abrir") { open(item.id) }
        Button("Renomear") { startRename(item) }
        Button("Duplicar") { duplicate(item) }
        Button("Mostrar no Finder") {
            NSWorkspace.shared.activateFileViewerSelecting([item.project.folder])
        }
        Divider()
        Button("Mover para o Lixo") { model.trash(item.project) }
    }

    /// Move a seleção para o Lixo e seleciona o vizinho, para dar para apagar vários seguidos com ⌫.
    @discardableResult
    private func trashSelection() -> KeyPress.Result {
        guard renaming == nil, !picking else { return .ignored }
        let items = visible
        guard let index = items.firstIndex(where: { $0.id == selection }) else { return .ignored }
        let neighbor = items.indices.contains(index + 1) ? items[index + 1].id : index > 0 ? items[index - 1].id : nil
        if model.trash(items[index].project) { selection = neighbor }
        return .handled
    }

    @discardableResult
    private func open(_ id: URL?) -> KeyPress.Result {
        guard let id else { return .ignored }
        model.show(.editor(id))
        return .handled
    }
}
