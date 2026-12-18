import SwiftUI

/// A faixa desenha os blocos juntos e só monta os controles no item sob o mouse, escolhido ou arrastado.
struct ThinItem: Identifiable {
    let id: Int
    let x: Double  // no conteúdo da linha do tempo
    let width: Double
    var top = 0.0  // na faixa, de cima: a legenda sobreposta a outra fonte ocupa só meia altura
    var height = Double.infinity

    /// O item sob `x` e `y` (na faixa, de cima). Uma passada: são algumas centenas, e nem toda faixa os tem em ordem.
    static func at(_ x: Double, y: Double = 0, in items: [ThinItem]) -> Int? {
        items.first { $0.x <= x && x < $0.x + $0.width && $0.top <= y && y < $0.top + $0.height }?.id
    }
}

extension View {
    /// Qual item estreito está sob o ponteiro, para a faixa montar a vista dele. Na faixa inteira (o pai dos itens), e
    /// não numa vista ao lado: assim o ponteiro sobre a vista recém-montada continua contando e ela não some.
    func thinItemHover(_ items: [ThinItem], _ action: @escaping (Int?) -> Void) -> some View {
        // A faixa inteira começa no x zero do conteúdo. O y local já desconta as faixas acima.
        onContinuousHover(coordinateSpace: .local) { phase in
            // Botão apertado é um arrasto em andamento: o item dele não pode perder a vista no meio.
            guard NSEvent.pressedMouseButtons == 0 else { return }
            if case .active(let point) = phase { action(ThinItem.at(point.x, y: point.y, in: items)) } else { action(nil) }
        }
    }
}

/// O clique e o arrasto nos itens que ainda não têm vista (a rolagem trouxe um para baixo do mouse parado, ou o mouse
/// chegou depressa e parou antes de a vista dele montar) e o que o VoiceOver lê deles. Só pega dentro dos itens: no vazio
/// da faixa o clique segue para quem está embaixo.
struct ThinItemTouch: View {
    let items: [ThinItem]
    let label: (Int) -> String?  // nil: o item já tem a vista dele, que fala por ele
    let click: (Int, Double) -> Void  // o item e o x do clique, no conteúdo
    let options: (Int) -> Void
    let drag: (Int, DragGesture.Value) -> Void  // o corpo do item arrastado, como no bloco dele
    let drop: (Int, DragGesture.Value?) -> Void  // soltou; nil: o gesto foi cancelado
    @State private var dragged: Int?

    var body: some View {
        Color.clear
            .contentShape(Blocks(items: items))
            .onTapGesture(coordinateSpace: .local) { point in
                if let id = ThinItem.at(point.x, y: point.y, in: items) { click(id, point.x) }
            }
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .local)
                .onChanged { value in
                    // O item de onde o arrasto partiu: depois ele anda, e outro pode passar sob o mouse.
                    guard let id = dragged ?? ThinItem.at(value.startLocation.x, y: value.startLocation.y, in: items) else { return }
                    dragged = id
                    drag(id, value)
                }
                .onEnded { value in
                    if let id = dragged { dragged = nil; drop(id, value) }
                })
            .onDisappear { if let id = dragged { dragged = nil; drop(id, nil) } }  // gesto cancelado sem onEnded
            .accessibilityChildren {
                // Cada botão no lugar e com a largura do item dele, na ordem do tempo: é onde o VoiceOver põe o cursor e
                // o que o sistema responde sob um ponto.
                ZStack(alignment: .topLeading) {
                    ForEach(items.sorted { $0.x < $1.x }) { item in
                        if let text = label(item.id) {
                            Rectangle()
                                .accessibilityLabel(text)
                                .accessibilityAddTraits(.isButton)
                                .accessibilityAction { click(item.id, item.x) }
                                .accessibilityAction(named: "Opções") { options(item.id) }
                                .frame(width: item.width, height: item.height.isFinite ? item.height : nil)
                                .offset(x: item.x, y: item.top)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
    }

    private struct Blocks: Shape {
        let items: [ThinItem]

        func path(in rect: CGRect) -> Path {
            var path = Path()
            for item in items {
                path.addRect(CGRect(x: item.x, y: rect.minY + item.top, width: item.width, height: min(item.height, rect.height - item.top)))
            }
            return path
        }
    }
}

/// Um desenho só, do tamanho da janela das faixas (`visible`), para os itens de uma faixa que não têm vista. `draw`
/// recebe `place`: leva o x (no conteúdo) e a largura de um bloco ao lugar dele no desenho, nos pixels da tela, como o
/// SwiftUI põe as vistas (num ponto quebrado a borda sairia borrada e desalinhada da vista do mesmo item). `symbols`
/// são as vistas que o desenho carimba (`resolveSymbol`): o selo do bloco sai igual ao da vista, sem uma vista por bloco.
struct WindowCanvas<Symbols: View>: View {
    let visible: CGRect
    let draw: (inout GraphicsContext, CGSize, (Double, Double) -> (x: Double, width: Double)) -> Void
    @ViewBuilder var symbols: Symbols
    @Environment(\.displayScale) private var scale

    var body: some View {
        let scale = scale, minX = visible.minX
        Canvas { context, size in
            func snapped(_ x: Double) -> Double { (x * scale).rounded() / scale }
            let origin = snapped(minX)
            draw(&context, size) { x, width in (snapped(x) - origin, snapped(x + width) - snapped(x)) }
        } symbols: {
            symbols
        }
        .frame(width: visible.width)
        .offset(x: visible.minX)
        .frame(maxWidth: .infinity, alignment: .leading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension WindowCanvas where Symbols == EmptyView {
    init(visible: CGRect, draw: @escaping (inout GraphicsContext, CGSize, (Double, Double) -> (x: Double, width: Double)) -> Void) {
        self.init(visible: visible, draw: draw) { EmptyView() }
    }
}
