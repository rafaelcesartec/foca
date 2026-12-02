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
    @State private var thumbnails: [CaptureTarget: CGImage] = [:]

    private struct Item: Identifiable {
        let target: CaptureTarget
        let title: String
        let subtitle: String
        let aspect: Double
        var id: CaptureTarget { target }
    }

    private var items: [Item] {
        switch kind {
        case .displays:
            sources.displays.map {
                Item(target: .display($0.id), title: $0.name, subtitle: "\($0.width)×\($0.height)",
                     aspect: Double($0.width) / Double(max($0.height, 1)))
            }
        case .windows:
            sources.windows.map { Item(target: .window($0.id), title: $0.app, subtitle: $0.title, aspect: 16 / 10) }
        }
    }

    var body: some View {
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
            if items.isEmpty {
                Text(kind == .displays ? "Nenhuma tela encontrada." : "Nenhuma janela aberta para gravar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 88)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: Design.Space.sm),
                                        GridItem(.flexible(), spacing: Design.Space.sm)],
                              spacing: Design.Space.sm) {
                        ForEach(items) { item in
                            SourceTile(title: item.title, subtitle: item.subtitle, image: thumbnails[item.target],
                                       selected: item.target == selected) { choose(item.target) }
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
        .task(id: kind) {
            thumbnails = [:]
            await CaptureSources.thumbnails(width: 400) { target, image in thumbnails[target] = image }
        }
    }
}

private struct SourceTile: View {
    let title: String
    let subtitle: String
    let image: CGImage?
    let selected: Bool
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
                        } else {
                            ProgressView().controlSize(.small)
                        }
                    }
                    .clipShape(Design.shape(Design.Radius.small))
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
