import AppKit
import SwiftUI

// Liquid Glass no macOS 26+, com o equivalente do macOS 15 como alternativa, e os tokens visuais
// compartilhados pelas janelas (raios contínuos, espaçamentos, superfícies).
// Vidro só em controles flutuantes e navegação, nunca no conteúdo, e nunca vidro sobre vidro.

enum Design {
    enum Radius {
        static let panel: CGFloat = 16
        static let card: CGFloat = 12
        static let tile: CGFloat = 10
        static let track: CGFloat = 8
        static let clip: CGFloat = 7
        static let small: CGFloat = 6
    }

    enum Space {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 6
        static let md: CGFloat = 10
        static let lg: CGFloat = 14
        static let xl: CGFloat = 20
    }

    /// Destaque desenhado sem texto por cima: preenchimento, contorno de seleção, alças.
    static var accent: AnyShapeStyle { AnyShapeStyle(Color.accentColor) }
    /// Superfície com texto ou ícone branco por cima: botão principal, etiqueta selecionada.
    static var accentFill: AnyShapeStyle { AnyShapeStyle(Color.accentColor) }

    static func shape(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }

    enum Surface {
        /// Fundo translúcido da janela, atrás dos painéis e cartões.
        static var backdrop: Color { adaptive((0.935, 0.942, 0.958, 0.78), (0.062, 0.068, 0.082, 0.82)) }
        /// Superfície elevada de painel sobre o fundo da janela.
        static var panel: Color { adaptive((1.0, 1.0, 1.0, 0.88), (0.132, 0.140, 0.162, 0.86)) }
        /// Palco neutro atrás do vídeo na prévia.
        static var stage: Color { adaptive((0.912, 0.922, 0.942, 0.65), (0.082, 0.088, 0.105, 0.78)) }
        /// Cartão ou grupo interno dentro de um painel.
        static var card: Color { adaptive((0.04, 0.06, 0.12, 0.038), (1.0, 1.0, 1.0, 0.048)) }
        /// Realce de hover em botões, cartões e linhas.
        static var cardHover: Color { adaptive((0.04, 0.06, 0.12, 0.072), (1.0, 1.0, 1.0, 0.088)) }
        /// Berço rebaixado para faixas vazias da linha do tempo.
        static var well: Color { adaptive((0.04, 0.06, 0.12, 0.045), (1.0, 1.0, 1.0, 0.038)) }
        /// Contorno fino que separa painéis e cartões sem precisar de sombra pesada.
        static var rim: Color { adaptive((0.0, 0.02, 0.06, 0.075), (1.0, 1.0, 1.0, 0.095)) }
        /// Linha divisória discreta entre áreas do mesmo painel.
        static var divider: Color { adaptive((0.0, 0.02, 0.06, 0.065), (1.0, 1.0, 1.0, 0.075)) }
    }

    static func snappy(_ reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .snappy(duration: 0.18, extraBounce: 0)
    }

    static func smooth(_ reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .smooth(duration: 0.24, extraBounce: 0)
    }

    static func adaptive(_ light: (CGFloat, CGFloat, CGFloat, CGFloat),
                         _ dark: (CGFloat, CGFloat, CGFloat, CGFloat)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let c = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: c.3)
        })
    }
}

extension View {
    /// Fundo de vidro na forma dada; no macOS 15, material translúcido.
    @ViewBuilder
    func glassBackground(in shape: some Shape, interactive: Bool = false) -> some View {
        if #available(macOS 26, *) {
            glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
        }
    }

    /// Agrupa elementos de vidro vizinhos para fundirem iluminação e transições no macOS 26+.
    @ViewBuilder
    func glassGroup(spacing: CGFloat = Design.Space.md) -> some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { self }
        } else {
            self
        }
    }

    /// Estilo da ação primária da tela (uma só por tela): `.glassProminent` no 26+, `.borderedProminent` no 15 (e com
    /// `glass: false`, onde o vidro já está em outro botão da tela).
    @ViewBuilder
    func prominentButtonStyle(glass: Bool = true) -> some View {
        if #available(macOS 26, *), glass {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }

    /// Fundo translúcido da janela sobre o papel de parede, com base adaptativa quando não há transparência.
    func windowCanvas() -> some View {
        background(Design.Surface.backdrop)
            .containerBackground(.ultraThinMaterial, for: .window)
    }

    /// Em vez de uma linha entre o cabeçalho e o que rola, o conteúdo some (fica transparente) ao chegar na borda, e só
    /// onde ainda há mais para rolar; use `.horizontal` em rolagem para o lado. Uma direção por vez.
    /// Controle que não vale agora some, em vez de ficar apagado: a tela fica mais limpa (pedido do dono, 26/11/2026).
    @ViewBuilder func unavailable(_ off: Bool) -> some View { if !off { self } }

    /// Sem barra de rolagem (nem com "Mostrar barras: sempre" do sistema): ela ocupa espaço e pisca ao rolar; a borda que
    /// some já diz que há mais. Vale também para o que rola dentro (a timeline na horizontal).
    func softScrollEdge(for edges: Edge.Set = .vertical) -> some View {
        modifier(ScrollEdgeFade(axis: edges.contains(.horizontal) ? .horizontal : .vertical))
            .scrollIndicators(.never)
    }

    /// Bloco selecionável (modo de captura, modelo, estilo de cursor) com cantos contínuos e realce de hover.
    func selectableTile(selected: Bool, hovering: Bool, radius: CGFloat = Design.Radius.tile) -> some View {
        let shape = Design.shape(radius)
        return background(selected ? AnyShapeStyle(.tint.opacity(0.15))
                          : hovering ? AnyShapeStyle(Design.Surface.cardHover)
                          : AnyShapeStyle(Design.Surface.card), in: shape)
            .overlay {
                shape.strokeBorder(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(Design.Surface.rim),
                                   lineWidth: selected ? 1.5 : 0.5)
            }
            .contentShape(shape)
    }

    /// Botão compacto de barra ou cabeçalho de faixa: alvo mínimo de 28 pt, pílula sutil no hover e destaque quando ativo.
    func chromeButton(active: Bool = false) -> some View {
        modifier(ChromeButtonModifier(active: active))
    }
}

private struct ChromeButtonModifier: ViewModifier {
    let active: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    func body(content: Content) -> some View {
        let shape = Design.shape(Design.Radius.clip)
        content
            .buttonStyle(ChromeHitArea())
            .foregroundStyle(active && isEnabled ? AnyShapeStyle(.tint)
                             : hovering && isEnabled ? AnyShapeStyle(.primary)
                             : AnyShapeStyle(.secondary))
            // Desativado bem apagado: o cinza mais claro (`.tertiary`) quase não se distinguia do normal no tema escuro.
            .opacity(isEnabled ? 1 : 0.3)
            .frame(minWidth: 28, minHeight: 28)
            .background {
                if active {
                    shape.fill(.tint.opacity(hovering ? 0.2 : 0.13))
                } else if hovering && isEnabled {
                    shape.fill(Design.Surface.cardHover)
                }
            }
            .contentShape(shape)
            .onHover { inside in
                withAnimation(Design.snappy(reduceMotion)) { hovering = inside }
            }
    }
}

/// O clique vale na pílula inteira, onde a mão aparece: um `contentShape` por fora do botão não chega ao gesto dele, e o
/// clique só pegava em cima do ícone ou do texto.
private struct ChromeHitArea: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: 28, minHeight: 28)
            .contentShape(Design.shape(Design.Radius.clip))
            .opacity(configuration.isPressed ? 0.6 : 1)  // o apertar do estilo simples, que este substitui
    }
}

/// Máscara de transparência de 28 pt em cada ponta do rolável, com força proporcional ao quanto já saiu dela:
/// parado no começo ou sem o que rolar, não há efeito; igual no macOS 15 e no 26, e funciona em qualquer fundo.
struct ScrollEdgeFade: ViewModifier {
    static let length: CGFloat = 28
    let axis: Axis
    @State private var scrolled = Scrolled(start: 0, end: 0)

    /// Quanto do conteúdo já passou de cada ponta, de 0 a `length`: só muda durante os primeiros 28 pt de rolagem.
    struct Scrolled: Equatable {
        var start: CGFloat
        var end: CGFloat
    }

    /// `visible` está nas coordenadas do conteúdo, que vai de 0 a `content`: o que sobra antes e depois dele é o que
    /// rolou para fora. (O `bounds` da geometria é a própria área visível: comparar com ele dava sempre 0.)
    static func scrolled(visible: CGRect, content: CGSize, axis: Axis) -> Scrolled {
        let (before, after) = axis == .vertical
            ? (visible.minY, content.height - visible.maxY)
            : (visible.minX, content.width - visible.maxX)
        return Scrolled(start: min(max(before, 0), length), end: min(max(after, 0), length))
    }

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Scrolled.self) { geometry in
                Self.scrolled(visible: geometry.visibleRect, content: geometry.contentSize, axis: axis)
            } action: { _, now in scrolled = now }
            .mask { mask }
    }

    @ViewBuilder private var mask: some View {
        let (first, last) = axis == .vertical ? (UnitPoint.top, UnitPoint.bottom) : (.leading, .trailing)
        let stack = axis == .vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        stack {
            fade(from: first, to: last, strength: scrolled.start / Self.length)
            Rectangle()
            fade(from: last, to: first, strength: scrolled.end / Self.length)
        }
    }

    /// Da borda (transparente na força cheia) para dentro (opaco).
    private func fade(from edge: UnitPoint, to inside: UnitPoint, strength: CGFloat) -> some View {
        LinearGradient(colors: [.black.opacity(1 - strength), .black], startPoint: edge, endPoint: inside)
            .frame(width: axis == .horizontal ? Self.length : nil, height: axis == .vertical ? Self.length : nil)
    }
}
