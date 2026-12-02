import SwiftUI

/// Uma opção do `ColorTiles`: `id` identifica a escolha (sem diferenciar maiúsculas), `fill` é a cor do cartão e
/// `letter`, quando há, a cor de um "A" dentro dele (para opções que só diferem na cor do texto).
struct ColorDot: Identifiable {
    let id: String
    let name: LocalizedStringResource  // a cor fora da lista usa o próprio código: `"\(hex)"`
    let fill: String
    var letter: String? = nil

    func matches(_ other: ColorDot) -> Bool { id.caseInsensitiveCompare(other.id) == .orderedSame }
}

/// A escolha de cor do inspetor, igual em todo painel: peças quadradas, com o "+" na frente para a cor livre
/// (`custom`, "#RRGGBB"). Uma cor fora das prontas (a livre, ou do comando `foca`) entra logo depois do "+", escolhida.
/// `editing` avisa o começo e o fim de um arrasto no seletor, para quem usa juntá-lo num desfazer só.
struct ColorTiles: View {
    let options: [ColorDot]
    let current: ColorDot
    let custom: Binding<String>
    let editing: (Bool) -> Void
    let choose: (ColorDot) -> Void
    @State private var open = false

    var body: some View {
        let known = options.contains { $0.matches(current) }
        ChoiceGrid {
            AddTile(title: "Outra cor") { open = true }
                .popover(isPresented: $open, arrowEdge: .bottom) { CustomColorPicker(hex: custom, editing: editing) }
            ForEach(known ? options : [current] + options) { item in
                ChoiceTile(title: item.name, selected: item.matches(current)) { choose(item) } face: {
                    (Color(hex: item.fill) ?? .gray)
                        .overlay {
                            if let letter = item.letter {
                                // O cartão com letra é uma tecla: a borda a separa do painel quando o fundo é claro como ele.
                                Design.shape(6).strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                                Text(verbatim: "A").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(hex: letter) ?? .white)
                            }
                        }
                }
            }
        }
    }
}
