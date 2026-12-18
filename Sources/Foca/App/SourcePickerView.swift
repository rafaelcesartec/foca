import SwiftUI

/// Grade de prévias para escolher a tela ou a janela a gravar, dentro do painel da barra de menus:
/// a imagem atual de cada uma, para a pessoa não depender do nome.
struct SourcePickerView: View {
    enum Kind { case displays, windows }

    let kind: Kind
    let sources: CaptureSources
    let selected: CaptureTarget
    let choose: (CaptureTarget) -> Void
    let back: () -> Void
    let hover: (CaptureTarget?) -> Void  // acende a borda de luz na tela ou janela de verdade
    @FocusState private var searching: Bool
    @State private var query = ""
    @State private var loaded = false
    @State private var thumbnails: [CaptureTarget: CGImage] = [:]

    private struct Item: Identifiable {
        let target: CaptureTarget
        let title: String
        let subtitle: String
        var id: CaptureTarget { target }
    }

    private var items: [Item] {
        switch kind {
        case .displays:
            sources.displays.map {
                Item(target: .display($0.id), title: $0.name, subtitle: "\($0.width)×\($0.height)")
            }
        case .windows:
            sources.windows.map { Item(target: .window($0.id), title: $0.app, subtitle: $0.title) }
        }
    }

    var body: some View {
        let visible = items.filter { Self.matches(query, app: $0.title, title: $0.subtitle) }
        VStack(alignment: .leading, spacing: Design.Space.md) {
            HStack(spacing: Design.Space.md) {
                // Ícone e nome num botão fácil de acertar: só a seta era pequena demais.
                Button(action: back) {
                    Label("Voltar", systemImage: "chevron.left")
                }
                .clickable()
                .keyboardShortcut(.cancelAction)
                Text(kind == .displays ? "Escolha a tela" : "Escolha a janela").font(.headline)
                Spacer(minLength: 0)
            }
            if kind == .windows && !items.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Buscar janelas", text: $query)
                        .textFieldStyle(.plain).cursor(.iBeam)
                        .focused($searching)
                        .onAppear { searching = true }
                        .onSubmit { if visible.count == 1 { choose(visible[0].target) } }
                    if !query.isEmpty {
                        Button("Limpar busca", systemImage: "xmark.circle.fill") { query = "" }
                            .labelStyle(.iconOnly).chromeButton().clickable()
                    }
                }
                .padding(.horizontal, 10).frame(height: 32)
                .background(Design.Surface.well, in: Design.shape(Design.Radius.track))
            }
            if visible.isEmpty && !query.isEmpty {
                Text("Nenhuma janela encontrada.").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 88)
            } else if items.isEmpty {
                Text(kind == .displays ? "Nenhuma tela encontrada." : "Nenhuma janela aberta para gravar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 88)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: Design.Space.sm),
                                        GridItem(.flexible(), spacing: Design.Space.sm)],
                              spacing: Design.Space.sm) {
                        ForEach(visible) { item in
                            SourceTile(title: item.title, subtitle: item.subtitle, image: thumbnails[item.target],
                                       selected: item.target == selected, loaded: loaded) { choose(item.target) }
                                .onHover { hover($0 ? item.target : nil) }
                        }
                    }
                }
                .softScrollEdge()
                // Até umas três linhas à vista; com mais janelas, rola.
                .frame(maxHeight: 360)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: items.map(\.id)) {
            loaded = false
            await CaptureSources.thumbnails(for: Set(items.map(\.id)), width: 400) { target, image in
                thumbnails[target] = image
            }
            if !Task.isCancelled { loaded = true }
        }
    }

    nonisolated static func matches(_ query: String, app: String, title: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty || app.localizedStandardContains(term) || title.localizedStandardContains(term)
    }
}

private struct SourceTile: View {
    let title: String
    let subtitle: String
    let image: CGImage?
    let selected: Bool
    let loaded: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                Design.Surface.well
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .overlay {
                        if let image {
                            // Janela inteira à vista, sem cortar: a proporção dela varia.
                            Image(decorative: image, scale: 2).resizable().scaledToFit().padding(4)
                        } else if loaded {
                            Image(systemName: "macwindow").foregroundStyle(.secondary)
                        } else {
                            ProgressView().controlSize(.small)
                        }
                    }
                    .clipShape(Design.shape(Design.Radius.small))
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.accentColor).font(.title3).padding(6)
                        }
                    }
                    .overlay(Design.shape(Design.Radius.small).strokeBorder(Design.Surface.rim, lineWidth: 0.5))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.callout.weight(.medium)).lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .padding(.horizontal, 2)
            }
            .padding(Design.Space.xs)
            .selectableTile(selected: selected, hovering: hovering)
        }
        .buttonStyle(.plain)
        .clickable()
        .onHover { inside in
            withAnimation(Design.snappy(reduceMotion)) { hovering = inside }
        }
        .help(subtitle.isEmpty ? title : "\(title) — \(subtitle)")
        .accessibilityLabel(subtitle.isEmpty ? title : "\(title), \(subtitle)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension CaptureSources {
    func details(for target: CaptureTarget) -> (name: String, subtitle: String) {
        switch target {
        case .window(let id):
            guard let window = windows.first(where: { $0.id == id }) else {
                return (String(localized: "Janela"), "")
            }
            return (window.app, window.title)
        case .display(let id):
            guard let screen = displays.first(where: { $0.id == id }) else {
                return (String(localized: "Tela principal"), "")
            }
            return (screen.name, "\(screen.width) × \(screen.height)")
        case .camera:
            return (String(localized: "Só a câmera"), "")
        }
    }
}

/// A prévia da escolha atual, sem fotografar as outras janelas ao abrir o painel.
struct CaptureSummary: View {
    let target: CaptureTarget
    let sources: CaptureSources
    let snapshot: CaptureSources.Snapshot?
    /// A lista do painel já carregou: antes disso a prévia espera, para não fazer uma consulta à parte.
    let ready: Bool
    @State private var image: CGImage?
    @State private var hovering = false

    var body: some View {
        let info = sources.details(for: target)
        let shape = Design.shape(Design.Radius.tile)
        HStack(spacing: 12) {
            Design.Surface.well.frame(width: 82, height: 52)
                .overlay {
                    if let image {
                        Image(decorative: image, scale: 2).resizable().scaledToFit()
                    } else {
                        Image(systemName: "display").foregroundStyle(.secondary)
                    }
                }
                .clipShape(Design.shape(Design.Radius.small))
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: info.name).font(.headline).lineLimit(1)
                if !info.subtitle.isEmpty {
                    Text(verbatim: info.subtitle).font(.callout).foregroundStyle(.secondary)
                        .lineLimit(2).truncationMode(.middle)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.callout.bold()).foregroundStyle(.secondary)
        }
        .padding(8).padding(.trailing, 4)
        .background(hovering ? Design.Surface.cardHover : Design.Surface.card, in: shape)
        .contentShape(shape)
        .onHover { hovering = $0 }
        .help(info.subtitle.isEmpty ? info.name : info.subtitle)
        .task(id: ready ? target : nil) {
            guard ready else { return }
            image = nil
            await CaptureSources.thumbnails(for: [target], width: 200, snapshot: snapshot) { _, shot in
                if !Task.isCancelled { image = shot }
            }
        }
    }
}
