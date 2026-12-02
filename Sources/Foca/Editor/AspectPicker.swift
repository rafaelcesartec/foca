import SwiftUI

/// A proporção do vídeo, no topo do preview: um botão com a escolha de agora que abre os formatos desenhados, com o
/// tamanho de saída em pixels e as plataformas de cada um. Escolher fecha na hora e vale como um desfazer. No 9:16, ao
/// lado, o botão do layout (Flutuante ou Dividido, com ou sem Preencher).
struct AspectPicker: View {
    let model: EditorModel
    let info: RecordingInfo
    @State private var open = false
    @State private var layoutOpen = false

    var body: some View {
        HStack(spacing: Design.Space.xs) {
            aspectButton
            if model.edits.frame.aspect == .vertical { layoutButton }
        }
    }

    private var layoutButton: some View {
        let frame = model.edits.frame, current = frame.verticalLayout
        return Button { layoutOpen.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: current.symbol(fills: frame.fillsScreen))
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, Design.Space.sm)
        }
        .chromeButton(active: layoutOpen)
        .clickable()
        .tooltip("Layout")
        .accessibilityLabel(frame.fillsScreen ? Text("Layout, \(String(localized: current.title)), preenchendo") : Text("Layout, \(String(localized: current.title))"))
        .popover(isPresented: $layoutOpen, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: Design.Space.xs) {
                ForEach(FrameStyle.VerticalLayout.allCases, id: \.self) { layout in
                    Button {
                        model.change(named: "Layout") { $0.frame.verticalLayout = layout }
                        layoutOpen = false
                    } label: {
                        Label(layout.title, systemImage: layout.symbol(fills: frame.fillsScreen))
                            .font(.callout.weight(.medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Design.Space.sm)
                    }
                    .chromeButton(active: layout == current)
                    .clickable()
                    .accessibilityAddTraits(layout == current ? .isSelected : [])
                }
                HStack {
                    Text("Preencher").font(.callout.weight(.medium))
                    Spacer(minLength: Design.Space.md)
                    Toggle("Preencher", isOn: Binding(get: { frame.fillsScreen },
                                                      set: { on in model.change(named: "Preencher") { $0.frame.fillsScreen = on } }))
                        .toggleStyle(.switch).controlSize(.small).clickable()
                        .labelsHidden()
                }
                .padding(.horizontal, Design.Space.sm)
                .padding(.top, Design.Space.xs)
            }
            .padding(Design.Space.md)
        }
    }

    private var aspectButton: some View {
        let aspect = model.edits.frame.aspect
        return Button { open.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: "rectangle")
                Text(aspect.title)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, Design.Space.sm)
        }
        .chromeButton(active: open)
        .clickable()
        .tooltip("Proporção do vídeo")
        .accessibilityLabel("Proporção do vídeo, \(String(localized: aspect.title))")
        .popover(isPresented: $open, arrowEdge: .bottom) { panel }
    }

    private var panel: some View {
        let output = RenderLayout.outputSize(model.edits.export,
                                             aspect: model.edits.frame.aspect, original: info.originalSize)
        return VStack(spacing: Design.Space.md) {
            Text(verbatim: "\(Int(output.width)) × \(Int(output.height))")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Tamanho do vídeo: \(Int(output.width)) por \(Int(output.height)) pixels")
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(AspectTile.width), spacing: Design.Space.sm), count: 3),
                      spacing: Design.Space.sm) {
                ForEach(FrameStyle.Aspect.allCases, id: \.self) { aspect in
                    AspectTile(aspect: aspect, info: info, selected: model.edits.frame.aspect == aspect) {
                        model.change(named: "Proporção") { $0.setAspect(aspect) }
                        open = false
                    }
                }
            }
        }
        .padding(Design.Space.lg)
    }
}

/// Um formato no popover: o retângulo na proporção, o nome embaixo e, menor, as plataformas.
private struct AspectTile: View {
    static let width: CGFloat = 108
    let aspect: FrameStyle.Aspect
    let info: RecordingInfo
    let selected: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        let ratio = aspect.ratio(original: info.originalSize)
        let box: CGFloat = 44
        let drawn = ratio >= 1 ? CGSize(width: box, height: box / ratio) : CGSize(width: box * ratio, height: box)
        Button(action: action) {
            VStack(spacing: Design.Space.xs) {
                Design.shape(Design.Radius.small / 2)
                    .strokeBorder(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary), lineWidth: 1.5)
                    .frame(width: drawn.width, height: drawn.height)
                    .frame(width: box, height: box)
                Text(aspect.title).font(.callout.weight(.medium))
                Text(aspect.platforms(kind: info.kind))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, Design.Space.md)
            .padding(.horizontal, Design.Space.sm)
            .frame(width: Self.width, height: 124)
            .selectableTile(selected: selected, hovering: hovering)
        }
        .buttonStyle(.plain)
        .clickable()
        .onHover { inside in
            withAnimation(Design.snappy(reduceMotion)) { hovering = inside }
        }
        .accessibilityLabel("\(String(localized: aspect.title)), \(String(localized: aspect.platforms(kind: info.kind)))")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension FrameStyle.VerticalLayout {
    var title: LocalizedStringResource {
        switch self {
        case .bubble: "Flutuante"
        case .split: "Dividido"
        }
    }

    /// O desenho muda com o Preencher: cheio com ele, só o contorno sem ele.
    func symbol(fills: Bool) -> String {
        switch self {
        case .bubble: fills ? "rectangle.inset.bottomright.filled" : "pip"
        case .split: fills ? "rectangle.split.1x2.fill" : "rectangle.split.1x2"
        }
    }
}

extension FrameStyle.Aspect {
    var title: LocalizedStringResource {
        switch self {
        case .auto: "Automático"
        case .wide: "16:9"
        case .square: "1:1"
        case .portrait: "4:5"
        case .vertical: "9:16"
        }
    }

    /// Para onde o formato serve; no Automático, o tamanho depende do que foi gravado.
    func platforms(kind: RecordingInfo.Kind?) -> LocalizedStringResource {
        switch self {
        case .auto: kind == .window ? "O tamanho do monitor" : "O tamanho da tela gravada"
        case .wide: "YouTube e X"
        case .square: "Post do Instagram"
        case .portrait: "Retrato do Instagram"
        case .vertical: "Reels, TikTok, Shorts e Stories"
        }
    }
}
