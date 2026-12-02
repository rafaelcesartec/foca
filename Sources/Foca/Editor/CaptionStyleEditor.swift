import AppKit
import CoreImage
import SwiftUI

/// O editor de estilo de legenda da pessoa: a prévia ao vivo no topo e o visual inteiro (fonte, peso, maiúsculas, cor da
/// letra, borda ou caixa, o jeito do destaque). Começa do visual da legenda do vídeo; Adicionar devolve o estilo para guardar
/// na galeria e aplicar. A cor do destaque, o tamanho e o lugar não são estilo: ficam no painel.
struct CaptionStyleEditor: View {
    let captions: Captions  // o ponto de partida; a prévia usa a cor do destaque e o idioma dele
    let save: (Captions.Look) -> Void
    let cancel: () -> Void
    @State private var look: Captions.Look
    @State private var open: Swatch?  // a cor com o seletor aberto
    @State private var preview: CGImage?

    private enum Swatch { case text, stroke, box }

    init(captions: Captions, save: @escaping (Captions.Look) -> Void, cancel: @escaping () -> Void) {
        self.captions = captions
        self.save = save
        self.cancel = cancel
        _look = State(initialValue: captions.look)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Space.lg) {
            Text("Novo estilo de legenda").font(.headline)
            CaptionPanel.sampleBackdrop
                .overlay {
                    if let preview { Image(decorative: preview, scale: 2).resizable().scaledToFill() }
                }
                .frame(height: Self.previewSize.height / 2)
                .clipShape(Design.shape(Design.Radius.tile))
                .overlay(Design.shape(Design.Radius.tile).strokeBorder(Color.white.opacity(0.26), lineWidth: 1))
                .accessibilityLabel("Prévia do estilo")
            VStack(alignment: .leading, spacing: 12) {
                row("Fonte") {
                    Picker("Fonte", selection: $look.fontChoice) {
                        Text("Sistema").tag(".system")
                        Text("Sistema com serifa").tag(".serif")
                        Divider()
                        ForEach(families, id: \.self) { Text(verbatim: $0).tag($0) }
                    }
                    .labelsHidden()
                    .clickable()
                }
                row("Peso") {
                    segmented("Peso", $look.weight, Captions.Weight.allCases.map { ($0, $0.title) })
                }
                InspectorSwitch(title: "Maiúsculas", isOn: $look.uppercase)
                colorRow("Letra", .text, $look.textColor)
                row("Fundo da frase") {
                    segmented("Fundo da frase", $look.hasBox, [(false, "Borda"), (true, "Caixa")])
                }
                if look.hasBox {
                    colorRow("Cor da caixa", .box, $look.boxRGB)
                    ValueSlider(title: "Opacidade da caixa", value: $look.boxOpacity, range: 0...1, format: .percent, step: 0.01,
                                editing: { _ in })
                } else {
                    // Automática é a oposta à letra, a de sempre; desligar começa dessa mesma cor.
                    InspectorSwitch(title: "Borda automática", isOn: Binding(get: { look.strokeColor == nil },
                                                                            set: { look.strokeColor = $0 ? nil : autoEdge }))
                    if look.strokeColor != nil {
                        colorRow("Cor da borda", .stroke, Binding(get: { look.strokeColor ?? autoEdge }, set: { look.strokeColor = $0 }))
                    }
                }
                row("Destaque da palavra") {
                    segmented("Destaque da palavra falada", $look.highlightBox, [(false, "Cor"), (true, "Caixa")])
                }
            }
            HStack {
                Spacer()
                Button("Cancelar", action: cancel).keyboardShortcut(.cancelAction).clickable()
                Button("Adicionar") { save(captions.cleaned(look)) }
                    .keyboardShortcut(.defaultAction)
                    .prominentButtonStyle()
                    .clickable()
            }
        }
        .padding(Design.Space.xl)
        .frame(width: 320)
        .task(id: look) {
            let made = await Self.render(captions, look: look)
            if !Task.isCancelled { preview = made }  // o de uma cor que já passou não chega por último
        }
    }

    /// As famílias instaladas, e a do estilo quando falta no Mac (veio do comando `foca`): sem ela o seletor ficaria em branco.
    private var families: [String] {
        guard let font = look.font, !Self.installed.contains(font) else { return Self.installed }
        return [font] + Self.installed
    }

    // As que começam com "." são internas do sistema e não aparecem nos apps.
    @MainActor private static let installed = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }
        .sorted { $0.localizedStandardCompare($1) == .orderedAscending }

    /// A borda automática: a oposta à letra.
    private var autoEdge: String {
        var shown = captions
        shown.look = look
        return shown.inverted ? "#FFFFFF" : "#000000"
    }

    /// Rótulo e controle numa linha, com o rótulo das chaves e dos sliders da Cena: o editor fica num tipo de letra só.
    private func row(_ title: LocalizedStringResource, @ViewBuilder _ control: () -> some View) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 12, weight: .medium))
            Spacer(minLength: 8)
            control()
        }
    }

    private func segmented<Value: Hashable>(_ title: LocalizedStringResource, _ selection: Binding<Value>,
                                            _ options: [(Value, LocalizedStringResource)]) -> some View {
        Picker(title, selection: selection) {
            ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .clickable()
    }

    private func colorRow(_ title: LocalizedStringResource, _ swatch: Swatch, _ hex: Binding<String>) -> some View {
        row(title) {
            Button { open = swatch } label: {
                Circle()
                    .fill(Color(hex: hex.wrappedValue) ?? .gray)
                    .frame(width: 20, height: 20)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 1))  // a branca não some no tema claro
            }
            .buttonStyle(.plain)
            .clickable()
            .tooltip("Escolher a cor")
            .accessibilityLabel(title)
            .popover(isPresented: Binding(get: { open == swatch }, set: { if !$0 { open = nil } }), arrowEdge: .bottom) {
                CustomColorPicker(hex: hex, editing: { _ in })
            }
        }
    }

    // A largura da prévia (320 menos as margens) por 120 pt, no dobro (a imagem sai em escala 2).
    nonisolated private static let previewSize = CGSize(width: 560, height: 240)

    /// A frase de amostra no estilo, com a última palavra em destaque, desenhada como no vídeo.
    @concurrent
    private static func render(_ captions: Captions, look: Captions.Look) async -> CGImage? {
        var style = captions
        style.look = look
        style.karaoke = true  // o destaque aparece mesmo com ele desligado no vídeo: é parte do estilo
        let image = CaptionImages.sample(String(localized: "Legenda aqui"), style: style, size: previewSize)
        return RenderContext.shared.createCGImage(image, from: CGRect(origin: .zero, size: previewSize))
    }
}

extension Captions.Weight {
    var title: LocalizedStringResource {
        switch self {
        case .regular: "Normal"
        case .semibold: "Negrito"
        case .heavy: "Pesado"
        }
    }
}

extension Captions {
    /// O visual como o editor de estilo o guarda: sem caixa, a cor da caixa volta à do fixo; com caixa, a borda volta à
    /// automática. O desenho não usa esses campos, e assim um visual igual a um fixo é o fixo, não um estilo a mais.
    func cleaned(_ look: Look) -> Look {
        var cleaned = look
        if look.hasBox {
            cleaned.strokeColor = nil
        } else {
            var shown = self
            shown.look = look
            cleaned.boxColor = Self.look(.classic, inverted: shown.inverted).boxColor
        }
        return cleaned
    }
}

extension Captions.Look {
    /// A fonte como o seletor a mostra: a família, ou ".system" e ".serif" para a do sistema (família de verdade que começa
    /// com "." fica escondida, então não colide). Escolher uma família apaga o `serif`, que só vale na do sistema.
    var fontChoice: String {
        get { font ?? (serif ? ".serif" : ".system") }
        set { (font, serif) = newValue.hasPrefix(".") ? (nil, newValue == ".serif") : (newValue, false) }
    }

    /// A cor da caixa sem a transparência, "#RRGGBB", para o seletor de cor (que não tem alfa).
    var boxRGB: String {
        get { "#" + boxColor.trimmingPrefix("#").prefix(6).uppercased() }
        set {
            let opacity = boxOpacity
            boxColor = newValue
            boxOpacity = opacity
        }
    }

    /// A opacidade da caixa, de 0 a 1. Opaca fica "#RRGGBB", como a dos fixos.
    var boxOpacity: Double {
        get { CIColor(hex: boxColor).map { Double($0.alpha) } ?? 1 }
        set {
            let alpha = Int((min(max(newValue, 0), 1) * 255).rounded())
            boxColor = boxRGB + (alpha == 255 ? "" : String(format: "%02X", alpha))
        }
    }
}
