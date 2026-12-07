import SwiftUI

/// As opções das teclas na tela no inspetor do editor (o vídeo), no desenho da Cena e na ordem do Apresentador: como aparece
/// (cor), onde fica (posição, tamanho, distância) e quanto tempo. Quem a usa guarda o `KeystrokeStyle`.
/// O que aparece não é opção: atalhos e teclas especiais, nunca o texto (`KeyLabel.isShortcut`). O "Mostrar teclas" fica com quem a usa.
struct KeystrokeOptions: View {
    @Binding var style: KeystrokeStyle
    /// Avisa o começo e o fim de um arrasto de slider, para o editor juntá-lo num desfazer só.
    let editing: (Bool) -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Space.xl) {
            VStack(alignment: .leading, spacing: 6) {
                label("Cor")
                // Uma escolha troca fundo e texto juntos: uma atribuição só, um desfazer só.
                ColorTiles(options: Self.colors, current: Self.current(style.bezelColor, style.textColor),
                           custom: Binding(get: { String(style.bezelColor.prefix(7)) }, set: { hex in
                               var new = style
                               (new.bezelColor, new.textColor) = Self.custom(hex)
                               style = new
                           }), editing: editing) { color in
                    var new = style
                    (new.bezelColor, new.textColor) = (color.fill, color.letter ?? new.textColor)
                    style = new
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                label("Posição")
                PositionGrid(selection: $style.position)
            }
            slider("Tamanho", \.size, KeystrokeStyle.sizes, .times)
            slider("Distância da borda", \.edgeDistance, KeystrokeStyle.edgeDistances, .percent)
            VStack(alignment: .leading, spacing: Design.Space.sm) {
                slider("Juntar repetidas", \.lineBreakDelay, KeystrokeStyle.lineBreakDelays, .seconds)
                note("⌫ ⌫ ⌫ vira ⌫ ×3 quando vêm nesse intervalo.")
            }
            slider("Tempo na tela", \.linger, KeystrokeStyle.lingers, .seconds)
            slider("Tempo para sumir", \.fadeDuration, KeystrokeStyle.fades, .seconds)
            VStack(alignment: .leading, spacing: Design.Space.sm) {
                InspectorSwitch(title: "Mostrar cliques junto com as teclas", isOn: $style.showClicks)
                note("Os efeitos de clique ficam na aba Cursor.")
            }
        }
    }

    private func label(_ title: LocalizedStringResource) -> some View {
        // Travado (teclas escondidas), o título apaga junto com os controles, como no Cursor.
        Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(isEnabled ? .primary : .tertiary)
    }

    private func note(_ text: LocalizedStringResource) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func slider(_ title: LocalizedStringResource, _ path: WritableKeyPath<KeystrokeStyle, Double>, _ range: ClosedRange<Double>,
                        _ format: ValueSlider.Format) -> some View {
        ValueSlider(title: title, value: $style[dynamicMember: path], range: range, format: format, editing: editing,
                    standard: KeystrokeStyle()[keyPath: path])
    }

    /// Pares de fundo e texto. O cartão é o fundo, com um "A" na cor do texto, para Escuro e Grafite não se confundirem.
    static let colors = [
        color("Escuro", KeystrokeStyle.dark.bezel, KeystrokeStyle.dark.text), color("Claro", KeystrokeStyle.light.bezel, KeystrokeStyle.light.text),
        color("Grafite", "#3A3A3CE6"), color("Azul", "#0A66D8E6"), color("Verde", "#1F8A4CE6"), color("Roxo", "#7B3FD1E6"),
        color("Vermelho", "#D93030E6"), color("Laranja", "#E8760AE6"),
    ]

    private static func color(_ name: LocalizedStringResource, _ bezel: String, _ text: String = "#FFFFFFFF") -> ColorDot {
        ColorDot(id: bezel + text, name: name, fill: bezel, letter: text)
    }

    /// A combinação atual; fora da lista (do `foca` ou de um edits.json à mão), aparece como a mais.
    static func current(_ bezel: String, _ text: String) -> ColorDot {
        colors.first { $0.id.caseInsensitiveCompare(bezel + text) == .orderedSame } ?? color("Personalizada", bezel, text)
    }

    /// O fundo livre (`#RRGGBB`) com a transparência dos prontos e o texto que se lê nele: preto no fundo claro, branco no resto.
    static func custom(_ hex: String) -> (bezel: String, text: String) {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        let light = 0.299 * Double(value >> 16 & 0xFF) + 0.587 * Double(value >> 8 & 0xFF) + 0.114 * Double(value & 0xFF) > 160
        return (hex + "E6", light ? KeystrokeStyle.light.text : KeystrokeStyle.dark.text)
    }
}
