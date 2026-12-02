import SwiftUI

/// Os painéis do editor como cartões suaves sobre o fundo translúcido da janela, com vão entre eles.
struct EditorPanel<Content: View>: View {
    @ViewBuilder let content: Content

    static var backdrop: Color { Design.Surface.backdrop }
    static var surface: Color { Design.Surface.panel }

    var body: some View {
        let shape = Design.shape(Design.Radius.panel / 2)  // com o vão fino entre os painéis, canto grande sobrava
        // O painel fica no espaço que recebeu: conteúdo mais largo é cortado, em vez de crescer por cima do vizinho.
        content
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .background {
                shape.fill(.ultraThinMaterial)
                    .overlay(shape.fill(Self.surface))
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Design.Surface.rim, lineWidth: 0.75))
            // A sombra vem de uma forma parada atrás do painel (não do conteúdo, que muda) e só fora dele, para não escurecer a translucidez.
            .background {
                shape.fill(Color.black).shadow(color: .black.opacity(0.05), radius: 8, y: 2)
                    .mask { ZStack { Rectangle().padding(-24); shape.blendMode(.destinationOut) }.compositingGroup() }
            }
    }
}

/// O nome do painel, discreto: a pessoa sabe de que parte do editor está falando.
struct PanelName: View {
    let text: LocalizedStringResource
    init(_ text: LocalizedStringResource) { self.text = text }

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
            .allowsHitTesting(false)
    }
}

/// Divisória entre dois painéis: arrastar muda o tamanho do painel que vem depois dela (a linha do tempo, abaixo)
/// ou antes, com `leading` (o inspetor, à esquerda), entre um mínimo e um máximo. Clique duplo
/// volta ao padrão.
struct PanelDivider: View {
    enum Axis { case row, column }  // row: entre painéis um em cima do outro; column: lado a lado

    let axis: Axis
    var leading = false  // o painel que muda de tamanho vem antes da divisória (o inspetor, à esquerda)
    @Binding var size: Double
    let range: ClosedRange<Double>
    let standard: Double
    var commit: () -> Void = {}  // ao soltar e no clique duplo: o tamanho final vai para os Ajustes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Double?
    @State private var hovering = false

    static let thickness = Double(Design.Space.md) / 2

    /// O tamanho depois de arrastar `drag` pontos (para baixo ou para a direita é positivo) desde `start`.
    nonisolated static func resized(from start: Double, drag: Double, range: ClosedRange<Double>) -> Double {
        min(max(start - drag, range.lowerBound), range.upperBound)
    }

    var body: some View {
        // O vão tem só `thickness`, mas a alça pega 4 pt de cada painel: fina demais, o mouse saía dela ao arrastar.
        Color.clear
            .frame(width: axis == .column ? Self.thickness : nil, height: axis == .row ? Self.thickness : nil)
            .overlay { handle.frame(width: axis == .column ? Self.thickness + 8 : nil, height: axis == .row ? Self.thickness + 8 : nil) }
            .zIndex(1)  // por cima do painel que vem depois, que senão cobriria a metade dele da alça
    }

    private var handle: some View {
        Rectangle()
            .fill(.clear)
            .overlay {
                // Três pontos na direção da divisória, como a alça do Finder e do Xcode.
                let dots = ForEach(0..<3, id: \.self) { _ in Circle().frame(width: 3, height: 3) }
                Group { if axis == .column { VStack(spacing: 4) { dots } } else { HStack(spacing: 4) { dots } } }
                    .foregroundStyle(.secondary.opacity(start != nil ? 0.9 : hovering ? 0.6 : 0))
            }
            .contentShape(Rectangle())
            .onHover { inside in
                withAnimation(Design.snappy(reduceMotion)) { hovering = inside }
            }
            .cursor(axis == .row ? .resizeUpDown : .resizeLeftRight)
            // Medido na janela: a própria divisória anda junto com o arrasto.
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    if start == nil { start = size }
                    let drag = axis == .row ? value.translation.height : value.translation.width
                    size = Self.resized(from: start ?? size, drag: leading ? -drag : drag, range: range)
                }
                .onEnded { _ in
                    start = nil
                    commit()
                })
            .onTapGesture(count: 2) {
                withAnimation(Design.smooth(reduceMotion)) {
                    size = min(max(standard, range.lowerBound), range.upperBound)
                    commit()
                }
            }
            .help("Arraste para mudar o tamanho; clique duplo volta ao padrão")
            .accessibilityHidden(true)
    }
}
