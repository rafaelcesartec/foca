import SwiftUI

/// As cores prontas do orbe: pares de degradê no espírito dos orbes do ElevenLabs.
private let auraPalettes: [(name: LocalizedStringResource, colors: [String])] = [
    ("Laranja", ["#FFC48A", "#E2562B"]), ("Lilás", ["#F0B8FF", "#8C8CFF"]), ("Oceano", ["#7DE2FC", "#2563EB"]),
    ("Menta", ["#A7F3D0", "#0D9488"]), ("Rosa", ["#FFB3C7", "#E11D74"]), ("Ouro", ["#FDE68A", "#D97706"]),
    ("Violeta", ["#C4B5FD", "#4C1D95"]), ("Prata", ["#F5F5F7", "#8E8E93"]),
]

/// As cores do orbe em peças quadradas, como toda cor: o "+" abre a cor livre e, depois dele, os pares prontos. Cores fora
/// da lista (a livre, ou postas pelo comando `foca`) entram logo depois do "+", escolhidas.
struct AuraPicker: View {
    let model: EditorModel
    let current: [String]
    @State private var custom = false

    var body: some View {
        let known = auraPalettes.contains { same($0.colors, current) }
        ChoiceGrid {
            AddTile(title: "Outra cor") { custom = true }
                .popover(isPresented: $custom, arrowEdge: .bottom) {
                    // `coalescing`: digitar no campo não avisa quando termina.
                    CustomColorPicker(hex: Binding(get: { current.last ?? "#FFFFFF" }, set: { hex in
                        model.change(coalescing: \Edits.camera.auraColors) { $0.camera.auraColors = Self.colors(from: hex) }
                    })) { editing in
                        editing ? model.beginGesture() : model.endGesture()
                    }
                }
            ForEach(known ? auraPalettes : [("Atual", current)] + auraPalettes, id: \.colors) { item in
                ChoiceTile(title: item.name, selected: same(item.colors, current)) {
                    model.change { $0.camera.auraColors = item.colors }
                } face: {
                    LinearGradient(colors: item.colors.compactMap { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
        }
    }

    private func same(_ a: [String], _ b: [String]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { $0.caseInsensitiveCompare($1) == .orderedSame }
    }

    /// O par do orbe a partir de uma cor só: a mesma mais clara e depois ela, como nos pares prontos.
    static func colors(from hex: String) -> [String] {
        guard let color = HSB(hex: hex) else { return CameraStyle().auraColors }
        return [HSB(hue: color.hue, saturation: color.saturation / 2, brightness: color.brightness + (1 - color.brightness) * 0.8).hex, color.hex]
    }
}
