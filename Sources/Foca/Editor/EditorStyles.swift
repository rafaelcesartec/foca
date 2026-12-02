import SwiftUI

/// Painel do botão Estilos: o visual deste vídeo (fundo, moldura, cursor, câmera e exportação) salvo para usar em
/// outros, e qual deles as gravações novas usam.
struct EditorStyles: View {
    let model: EditorModel
    let info: RecordingInfo
    @State private var newName = ""
    @State private var deleting: Style?
    @State private var wallpaper: Background?  // lido uma vez: o body roda a cada tecla e a cada quadro de slider

    var body: some View {
        let foca = Style.foca(for: info, background: wallpaper)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Estilos").font(.headline)
                Text("O visual deste vídeo (fundo, moldura, cursor, câmera e exportação), salvo para usar em outros vídeos.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 4) {
                StyleRow(model: model, info: info, style: foca, builtIn: true, deleting: $deleting)
                ForEach(model.styleBook.styles) { style in
                    StyleRow(model: model, info: info, style: style, builtIn: false, deleting: $deleting)
                }
            }
            Rectangle()
                .fill(Design.Surface.divider)
                .frame(height: 1)
            HStack(spacing: 8) {
                TextField("Nome, como YouTube", text: $newName)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Design.Surface.well, in: Design.shape(Design.Radius.track))
                    .overlay(Design.shape(Design.Radius.track).strokeBorder(Design.Surface.rim, lineWidth: 0.5))
                    .focusedValue(\.typing, true)
                    .onSubmit(save)
                Button("Salvar o visual atual", systemImage: "plus", action: save)
                    .prominentButtonStyle(glass: false)
                    .disabled(name.isEmpty)
                    .clickable()
            }
        }
        .padding(16)
        .frame(width: 412)
        .onAppear { model.reloadStyles() }  // outra janela pode ter salvo um estilo
        .task { wallpaper = MacWallpapers.current(for: model.project).map(Background.image) }
        .confirmationDialog("Apagar o estilo \u{201C}\(deleting?.name ?? "")\u{201D}?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Apagar", role: .destructive) { deleting.map { model.deleteStyle($0.id) } }
        } message: {
            Text("Os vídeos que já usam esse visual não mudam.")
        }
    }

    private var name: String { newName.trimmingCharacters(in: .whitespaces) }

    private func save() {
        guard !name.isEmpty else { return }
        model.saveStyle(named: name)
        newName = ""
    }
}

private struct StyleRow: View {
    let model: EditorModel
    let info: RecordingInfo
    let style: Style
    let builtIn: Bool
    @Binding var deleting: Style?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        let forNew = builtIn ? model.styleBook.newVideoStyle == nil : model.styleBook.forNewVideos == style.id
        let applied = style.isApplied(to: model.edits, hasCamera: info.hasCamera)
        let shape = Design.shape(Design.Radius.track)
        HStack(spacing: 8) {
            Button(forNew ? LocalizedStringKey("Usado nos vídeos novos") : "Usar nos vídeos novos", systemImage: forNew ? "star.fill" : "star") {
                model.useForNewVideos(builtIn ? nil : style.id)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(forNew ? AnyShapeStyle(.yellow) : AnyShapeStyle(.secondary))
            .clickable()
            .tooltip(forNew ? "Usado nos vídeos novos" : "Usar nos vídeos novos")
            if builtIn {
                Text(style.name).fontWeight(applied ? .medium : .regular)
            } else {
                TextField("Nome", text: Binding(get: { style.name }, set: { model.renameStyle(style.id, to: $0) }))
                    .textFieldStyle(.plain)
                    .fontWeight(applied ? .medium : .regular)
                    .focusedValue(\.typing, true)
                    .help("Clique para mudar o nome")
            }
            Spacer(minLength: 4)
            if applied {
                Label("Em uso", systemImage: "checkmark")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.tint.opacity(0.14), in: Capsule())
            } else {
                Button("Aplicar") { model.applyStyle(style) }
                    .controlSize(.small)
                    .clickable()
                    .tooltip("Usar este visual neste vídeo (⌘Z desfaz)")
            }
            if !builtIn {
                Button("Apagar", systemImage: "trash") { deleting = style }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .clickable()
                    .tooltip("Apagar o estilo")
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 34)
        .background(applied ? AnyShapeStyle(Design.Surface.card)
                    : hovering ? AnyShapeStyle(Design.Surface.cardHover)
                    : AnyShapeStyle(.clear), in: shape)
        .overlay {
            if applied { shape.strokeBorder(Design.Surface.rim, lineWidth: 0.5) }
        }
        .contentShape(shape)
        .onHover { inside in
            withAnimation(Design.snappy(reduceMotion)) { hovering = inside }
        }
        .contextMenu {
            if !builtIn {
                Button("Atualizar com o visual atual") { model.replaceStyle(style.id) }
                Button("Apagar…", role: .destructive) { deleting = style }
            }
        }
    }
}

extension EditorModel {
    /// Aplica um estilo a este vídeo; o Desfazer volta.
    func applyStyle(_ style: Style) {
        guard let info else { return }
        change(named: "Estilo") { $0.apply(style, hasCamera: info.hasCamera) }
    }

    func saveStyle(named name: String) {
        let style = Style(name: name, from: edits)
        updateStyles { $0.styles.append(style) }
    }

    /// Troca o visual guardado num estilo pelo deste vídeo, mantendo o nome.
    func replaceStyle(_ id: UUID) {
        let current = edits
        updateStyles { book in
            guard let i = book.styles.firstIndex(where: { $0.id == id }) else { return }
            var style = Style(name: book.styles[i].name, from: current)
            style.id = id
            book.styles[i] = style
        }
    }

    func renameStyle(_ id: UUID, to name: String) {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }  // nome vazio some do `foca style`
        updateStyles { book in
            if let i = book.styles.firstIndex(where: { $0.id == id }) { book.styles[i].name = name }
        }
    }

    func deleteStyle(_ id: UUID) {
        updateStyles { book in
            book.styles.removeAll { $0.id == id }
            if book.forNewVideos == id { book.forNewVideos = nil }
        }
    }

    /// O estilo das gravações novas; nil = o padrão do Foca.
    func useForNewVideos(_ id: UUID?) {
        updateStyles { $0.forNewVideos = id }
    }
}
