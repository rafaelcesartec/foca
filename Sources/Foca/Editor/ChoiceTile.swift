import SwiftUI

/// Os dois formatos das peças de escolha do inspetor, iguais em todo painel. Quadrada é o padrão (cursor, efeito de clique,
/// aparência, toda cor); retangular só onde a peça mostra uma imagem, um vídeo ou uma frase (fundos da Cena, estilos da legenda).
enum ChoiceShape {
    case square, wide

    static let spacing: CGFloat = 4
    /// O lado da quadrada por fora (com a folga e o anel).
    static let side: CGFloat = 56
    /// A largura da retangular por fora: no inspetor padrão (283 pt de conteúdo) cabem 4 por linha; num painel largo ela
    /// não passa do máximo.
    static let wideWidth: ClosedRange<CGFloat> = 64...80
    /// A folga entre a imagem e o anel de escolhida.
    static let inset: CGFloat = 2.5

    /// A coluna da grade: quebra em linhas e põe quantas couberem.
    var column: GridItem {
        switch self {
        case .square: GridItem(.adaptive(minimum: Self.side, maximum: Self.side), spacing: Self.spacing, alignment: .top)
        case .wide: GridItem(.adaptive(minimum: Self.wideWidth.lowerBound, maximum: Self.wideWidth.upperBound),
                             spacing: Self.spacing, alignment: .top)
        }
    }

    /// A altura de uma grade com `count` peças em `width`, na conta do `.adaptive` do SwiftUI: tantas colunas da largura
    /// mínima quantas couberem, esticadas até a máxima.
    func gridHeight(_ count: Int, width: CGFloat) -> CGFloat {
        let (low, high) = self == .square ? (Self.side, Self.side) : (Self.wideWidth.lowerBound, Self.wideWidth.upperBound)
        let columns = max(1, Int((width + Self.spacing) / (low + Self.spacing)))
        let cell = min(high, max(low, (width - CGFloat(columns - 1) * Self.spacing) / CGFloat(columns)))
        let row = self == .square ? cell : (cell - 2 * Self.inset) * 3 / 4 + 2 * Self.inset
        let rows = CGFloat(max(1, (count + columns - 1) / columns))
        return rows * row + (rows - 1) * Self.spacing
    }
}

/// A grade de uma fileira de peças, alinhada à esquerda.
struct ChoiceGrid<Content: View>: View {
    var shape: ChoiceShape = .square
    @ViewBuilder let content: Content

    var body: some View {
        LazyVGrid(columns: [shape.column], alignment: .leading, spacing: ChoiceShape.spacing) { content }
    }
}

/// Uma peça de escolha: a imagem (`face`, que enche o quadro) com o acabamento da casa, o nome no aviso e no VoiceOver.
struct ChoiceTile<Face: View>: View {
    let title: LocalizedStringResource
    let selected: Bool
    var shape: ChoiceShape = .square
    let action: () -> Void
    @ViewBuilder let face: Face
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            face.choiceFace(selected: selected, shape: shape, hovering: hovering)
        }
        .buttonStyle(PressScale())
        .clickable()
        .onHover { hovering = $0 }
        .tooltip(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// O [+] no começo de uma fileira: traz uma peça nova.
struct AddTile: View {
    let title: LocalizedStringResource
    var shape: ChoiceShape = .square
    let action: () -> Void

    var body: some View {
        ChoiceTile(title: title, selected: false, shape: shape, action: action) {
            Image(systemName: "plus").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
        }
    }
}

extension View {
    /// O acabamento de uma peça: o quadro do formato com fundo de cartão (aparece onde a imagem é transparente, como num
    /// desenho), cantos de 6 pt, fio, a folga, o anel de destaque quando escolhida e, travada, apagada.
    func choiceFace(selected: Bool, shape: ChoiceShape, hovering: Bool = false) -> some View {
        modifier(ChoiceFace(selected: selected, shape: shape, hovering: hovering))
    }

    /// O "×" que tira a peça, no canto de cima ao passar o mouse; sem `remove`, nada.
    func removable(_ label: LocalizedStringResource, remove: (() -> Void)?) -> some View {
        modifier(Removable(label: label, remove: remove))
    }
}

private struct ChoiceFace: ViewModifier {
    let selected: Bool
    let shape: ChoiceShape
    let hovering: Bool
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        let inner = Design.shape(6), outer = Design.shape(6 + ChoiceShape.inset)
        frame
            .background(hovering && isEnabled ? Design.Surface.cardHover : Design.Surface.card)
            .overlay { content }
            .clipShape(inner)
            // O fio claro some no cartão do tema claro: lá o contorno é o do cartão.
            .overlay(inner.strokeBorder(Color.white.opacity(0.26), lineWidth: 1))
            .overlay(inner.strokeBorder(Design.Surface.rim, lineWidth: 0.5))
            .padding(ChoiceShape.inset)
            .overlay(outer.strokeBorder(selected ? Design.accent : AnyShapeStyle(.clear), lineWidth: 2))
            .contentShape(outer)
            .opacity(isEnabled ? 1 : 0.4)
    }

    @ViewBuilder private var frame: some View {
        switch shape {
        case .square:
            let side = ChoiceShape.side - 2 * ChoiceShape.inset
            Color.clear.frame(width: side, height: side)
        case .wide:
            Color.clear.aspectRatio(4 / 3, contentMode: .fit)
        }
    }
}

private struct Removable: ViewModifier {
    let label: LocalizedStringResource
    let remove: (() -> Void)?
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topTrailing) {
                if hovering, let remove {
                    Button(action: remove) {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 16, height: 16)
                            .background(Color.black.opacity(0.6), in: Circle())
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .clickable()
                    .padding(5)
                    .accessibilityLabel(label)
                }
            }
            .onHover { hovering = $0 }
    }
}
