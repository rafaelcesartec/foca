import SwiftUI

/// As 9 posições de uma peça sobre o vídeo (a pílula das teclas, a bolha da câmera), em grade 3×3: cada botão mostra onde
/// ela fica no quadro.
struct PositionGrid: View {
    @Binding var selection: GridPosition

    var body: some View {
        Grid(horizontalSpacing: Design.Space.md, verticalSpacing: Design.Space.md) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { column in
                        let position = GridPosition.allCases[row * 3 + column]
                        let selected = selection == position
                        Button { selection = position } label: {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(selected ? Color.white : Color.secondary.opacity(0.6))
                                .frame(width: 18, height: 9)
                                .frame(maxWidth: .infinity, maxHeight: .infinity,
                                       alignment: Alignment(horizontal: [.leading, .center, .trailing][column],
                                                            vertical: [.top, .center, .bottom][row]))
                                .padding(7)
                                .frame(height: 40)
                                .background(selected ? Design.accentFill : AnyShapeStyle(Design.Surface.well), in: Design.shape(Design.Radius.tile))
                                .contentShape(Design.shape(Design.Radius.tile))
                        }
                        .buttonStyle(.plain)
                        .clickable()
                        .tooltip(position.title)
                        .accessibilityLabel(position.title)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
    }
}

extension GridPosition {
    var title: LocalizedStringResource {
        switch self {
        case .topLeft: "Em cima, à esquerda"
        case .topCenter: "Em cima, no centro"
        case .topRight: "Em cima, à direita"
        case .middleLeft: "No meio, à esquerda"
        case .middleCenter: "No centro"
        case .middleRight: "No meio, à direita"
        case .bottomLeft: "Embaixo, à esquerda"
        case .bottomCenter: "Embaixo, no centro"
        case .bottomRight: "Embaixo, à direita"
        }
    }
}
