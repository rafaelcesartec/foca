import SwiftUI

/// O cartão de um projeto na página Início: miniatura, título (renomeável no lugar), data e o menu "…".
struct ProjectCard<Actions: View>: View {
    let item: LibraryItem
    let selected: Bool
    let editing: Bool
    /// No modo Selecionar: se este cartão está marcado. `nil` fora do modo.
    var marked: Bool? = nil
    @Binding var draft: String
    let onCommit: () -> Void
    let onCancel: () -> Void
    /// As ações do projeto: as mesmas do botão direito e do "…".
    @ViewBuilder let menu: Actions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var thumbnail: CGImage?
    @State private var hovering = false
    @FocusState private var fieldFocused: Bool

    // Cantos concêntricos: o raio do cartão é o da miniatura mais o espaço entre eles (10 + 6 = 16).
    private let inset: CGFloat = Design.Space.sm
    private let thumbRadius: CGFloat = Design.Radius.tile
    private var cardShape: RoundedRectangle { Design.shape(thumbRadius + inset) }

    var body: some View {
        let thumbShape = Design.shape(thumbRadius)
        VStack(alignment: .leading, spacing: 8) {
            Design.Surface.well
                .aspectRatio(16 / 10, contentMode: .fit)
                .overlay {
                    if let thumbnail { Image(decorative: thumbnail, scale: 1).resizable().scaledToFill() }
                }
                .overlay(alignment: .topTrailing) {
                    if let marked {
                        Image(systemName: marked ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(AnyShapeStyle(.white), Design.accentFill)  // o círculo vazio só usa o branco
                            .shadow(color: .black.opacity(0.35), radius: 2)
                            .padding(6)
                            .accessibilityHidden(true)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if let duration = item.info?.duration {
                        Text(Format.elapsed(duration))
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.65), in: Capsule())
                            .padding(6)
                            .accessibilityHidden(true)
                    }
                }
                .clipShape(thumbShape)
                .overlay(thumbShape.strokeBorder(Design.Surface.rim, lineWidth: 0.5))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    titleView
                    if !editing && marked == nil {
                        // Sem esconder no hover: o "…" é como o mouse sem botão direito chega ao menu.
                        SwiftUI.Menu { menu } label: { Image(systemName: "ellipsis").frame(width: 22, height: 18) }
                            .menuStyle(.button)
                            .buttonStyle(.plain)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .foregroundStyle(.secondary)
                            .clickable()
                            .tooltip("Mais")
                            .accessibilityLabel("Mais")
                    }
                }
                HStack(spacing: 6) {
                    Text(details).monospacedDigit()
                    Spacer(minLength: 0)
                    // O que foi gravado, na ordem do que se vê para o que se ouve. Gravação só da câmera não tem a tela.
                    if let info = item.info, info.kind != .camera {
                        Image(systemName: "display").accessibilityLabel("Com tela").help("Com tela")
                    }
                    if item.info?.hasCamera == true {
                        Image(systemName: "video.fill").accessibilityLabel("Com câmera").help("Com câmera")
                    }
                    if item.info?.hasMicrophone == true {
                        Image(systemName: "mic.fill").accessibilityLabel("Com microfone").help("Com microfone")
                    }
                    if let exported = item.entry.exportedAt {
                        HStack(spacing: 3) {
                            Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).accessibilityHidden(true)
                            Text("Exportado")
                        }
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(.green.opacity(0.14), in: Capsule())
                        .help("Exportado em \(exported.formatted(date: .abbreviated, time: .shortened))")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 2)
        }
        .padding(inset)
        .background(selected ? AnyShapeStyle(.tint.opacity(0.14)) : AnyShapeStyle(Design.Surface.card), in: cardShape)
        .overlay {
            if hovering && !selected { cardShape.fill(Design.Surface.cardHover).allowsHitTesting(false) }
        }
        .overlay {
            cardShape.strokeBorder(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(Design.Surface.rim),
                                   lineWidth: selected ? 2 : 0.75)
        }
        .contentShape(cardShape)
        .onHover { inside in
            withAnimation(Design.snappy(reduceMotion)) { hovering = inside }
        }
        .accessibilityElement(children: editing ? .contain : .combine)
        .accessibilityAddTraits(editing ? [] : selected ? [.isButton, .isSelected] : .isButton)
        // Combinado, o "…" some para o VoiceOver: as mesmas ações entram como ações do cartão.
        .accessibilityActions { if !editing && marked == nil { menu } }
        .task { thumbnail = await Thumbnails.shared.image(for: item) }
        // O SwiftUI segura o cartão um tempo depois de a janela fechar: sem isto, a imagem (cerca de 1 MB) ficava junto.
        .onDisappear { thumbnail = nil }
    }

    @ViewBuilder
    private var titleView: some View {
        if editing {
            TextField("Título da gravação", text: $draft, prompt: Text(item.dateText))
                .textFieldStyle(.plain)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(.background, in: RoundedRectangle(cornerRadius: 4))
                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(.tint, lineWidth: 1.5) }
                .padding(.horizontal, -4)
                .padding(.vertical, -1)
                .focused($fieldFocused)
                .focusedValue(\.typing, true)
                .accessibilityLabel("Título da gravação")
                .onAppear { fieldFocused = true }
                .onChange(of: fieldFocused) { if !$1, editing { onCommit() } }
                .onKeyPress(.escape) {
                    onCancel()
                    return .handled
                }
                .onSubmit(onCommit)
        } else {
            Text(item.entry.title ?? item.dateText).font(.subheadline.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 0)
        }
    }

    /// Com título, a data da gravação; sem, o tamanho do vídeo (o título já é a data).
    private var details: String {
        guard let info = item.info else { return String(localized: "Sem informações") }
        if item.entry.title != nil { return info.createdAt.formatted(date: .numeric, time: .shortened) }
        return "\(info.pixelWidth)×\(info.pixelHeight)"
    }
}
