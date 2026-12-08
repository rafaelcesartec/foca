import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Os efeitos de clique da aba Cursor, no jeito da Cena: a chave, o desenho do efeito e a cor numa grade como a de Cores
/// (o "+" abre a cor livre). Desligado, tudo fica à mostra e travado. Com o mouse em cima, o cartão toca o efeito.
/// A fileira do desenho começa no "+" que traz um pacote de efeito (uma animação JXL, WebP ou PNG, ou uma pasta), segue com
/// os três desenhados pelo Foca e os pacotes da biblioteca; com um pacote escolhido, a cor não se aplica.
struct ClickEffectOptions: View {
    let model: EditorModel
    @State private var custom = false
    @State private var hovered: CursorStyle.ClickStyle?
    @State private var hoveredPack: URL?
    @State private var packs: [Pack] = []
    /// O efeito escolhido é desenhado em branco e segue a cor do painel (`ClickPack.tint`): a grade de cores fica livre.
    @State private var packTinted = false

    private struct Pack: Identifiable {
        let folder: URL
        let name: String
        let animation: ClickAnimation?  // quadros pequenos: só para o cartão
        var id: URL { folder }
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var cursor: CursorStyle { model.edits.cursor }

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Space.xl) {
            // O efeito aparece mesmo com o cursor escondido: não depende de "Mostrar cursor".
            InspectorSwitch(title: "Efeito de clique", isOn: model.binding(\.cursor.clickEffect))
            VStack(alignment: .leading, spacing: Design.Space.xl) {
                ChoiceGrid {
                    AddTile(title: "Adicionar efeito de clique", action: add)
                    ForEach(CursorStyle.ClickStyle.allCases, id: \.self) { style in
                        ChoiceTile(title: style.title, selected: cursor.clickPack == nil && cursor.clickStyle == style) {
                            model.change { $0.cursor.clickStyle = style; $0.cursor.clickPack = nil }
                        } face: {
                            ClickEffectIcon(style: style, playing: hovered == style && cursor.clickEffect && !reduceMotion)
                        }
                        .onHover { inside in
                            if inside { hovered = style } else if hovered == style { hovered = nil }
                        }
                    }
                    ForEach(packs) { pack in
                        // O nome vem do pacote.
                        ChoiceTile(title: "\(pack.name)", selected: cursor.clickPack == pack.folder.lastPathComponent) {
                            choose(pack.folder)
                        } face: {
                            ClickPackIcon(animation: pack.animation, playing: hoveredPack == pack.id && cursor.clickEffect && !reduceMotion)
                        }
                        .removable("Remover \(pack.name) da biblioteca") { remove(pack.folder) }
                        .onHover { inside in
                            if inside { hoveredPack = pack.id } else if hoveredPack == pack.id { hoveredPack = nil }
                        }
                    }
                }
                .packDrop(install)
                ValueSlider(title: "Tamanho do efeito", value: model.binding(\.cursor.clickSize), range: CursorStyle.clickSizes,
                            format: .times, editing: { $0 ? model.beginGesture() : model.endGesture() }, standard: CursorStyle().clickSize)
                colors.disabled(cursor.clickPack != nil && !packTinted)
            }
            .disabled(!cursor.clickEffect)
        }
        .task { reload() }
        .task(id: cursor.clickPack) {
            // A cópia da gravação primeiro (é a que o vídeo usa), depois a da biblioteca.
            packTinted = cursor.clickPack.flatMap { name in
                [model.project.clickPacksFolder, ClickPack.folder()].lazy
                    .compactMap { try? ClickPack.load(from: $0.appending(component: name, directoryHint: .isDirectory)) }.first
            }?.tinted ?? false
        }
    }

    private func reload() {
        packs = ClickPack.installed().compactMap { folder in
            (try? ClickPack.load(from: folder)).map { Pack(folder: folder, name: $0.name, animation: try? ClickAnimation.load($0, in: folder, pixels: 128)) }
        }
    }

    /// Copia o pacote para o projeto e o escolhe: a gravação continua igual se ele sair da biblioteca.
    private func choose(_ folder: URL) {
        do {
            let name = try model.project.adoptClickPack(folder)
            model.change { $0.cursor.clickPack = name }
        } catch {
            model.report(String(localized: "Não foi possível usar este efeito: \(error.localizedDescription)"))
        }
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.allowedContentTypes = ClickPack.extensions.compactMap { UTType(filenameExtension: $0) }
        panel.message = String(localized: "Escolha a animação (JXL, WebP ou PNG animado, com transparência) ou a pasta de um pacote de efeito, ou uma pasta de quadros PNG")
        guard Usage.modal(panel.runModal) == .OK, let url = panel.url else { return }
        install([url])
    }

    /// O "+" e o arrastar caem aqui: um efeito por vez (a animação ou a pasta dela); guarda na biblioteca e já escolhe.
    private func install(_ urls: [URL]) {
        guard let url = urls.first else { return }
        do {
            let folder = try ClickPack.install(url, check: ClickAnimation.validate)
            reload()
            choose(folder)
        } catch {
            model.report(error.localizedDescription)
        }
    }

    /// Tira da biblioteca; as gravações que o usam guardam a própria cópia, e a que o tinha escolhido volta ao desenhado.
    private func remove(_ folder: URL) {
        do { try ClickPack.remove(folder) } catch {
            model.report(String(localized: "Não foi possível tirar o efeito da biblioteca: \(error.localizedDescription)"))
        }
        reload()
        if cursor.clickPack == folder.lastPathComponent { model.change { $0.cursor.clickPack = nil } }
    }

    private var colors: some View {
        // `coalescing`: digitar no campo não avisa quando termina.
        ColorTiles(options: Self.colors, current: current, custom: model.binding(\.cursor.clickColor, coalescing: true),
                   editing: { $0 ? model.beginGesture() : model.endGesture() }) { item in
            model.change { $0.cursor.clickColor = item.fill }
        }
    }

    private var current: ColorDot { ColorDot(id: cursor.clickColor, name: "\(cursor.clickColor)", fill: cursor.clickColor) }

    /// Os dez do Screen Studio; o cinza e o amarelo são os do disco e do anel de antes (`CursorStyle.gray`, `.yellow`).
    private static let colors: [ColorDot] = [
        ColorDot(id: CursorStyle.gray, name: "Cinza", fill: CursorStyle.gray), ColorDot(id: "#FFFFFF", name: "Branco", fill: "#FFFFFF"),
        ColorDot(id: "#0A84FF", name: "Azul", fill: "#0A84FF"), ColorDot(id: "#FF453A", name: "Vermelho", fill: "#FF453A"),
        ColorDot(id: CursorStyle.yellow, name: "Amarelo", fill: CursorStyle.yellow), ColorDot(id: "#30D158", name: "Verde", fill: "#30D158"),
        ColorDot(id: "#BF5AF2", name: "Roxo", fill: "#BF5AF2"), ColorDot(id: "#FF6482", name: "Rosa", fill: "#FF6482"),
        ColorDot(id: "#40D6C0", name: "Verde-água", fill: "#40D6C0"), ColorDot(id: "#FF9F0A", name: "Laranja", fill: "#FF9F0A"),
    ]
}

extension CursorStyle.ClickStyle {
    var title: LocalizedStringResource {
        switch self {
        case .ripple: "Ondas"
        case .dot: "Ponto"
        case .burst: "Faíscas"
        }
    }
}

/// O quadro do meio da animação de um pacote num cartão; tocando, a animação inteira em laço, com a mesma pausa curta.
private struct ClickPackIcon: View {
    let animation: ClickAnimation?
    let playing: Bool
    @State private var start = Date.now

    var body: some View {
        Group {
            if let animation {
                if playing {
                    TimelineView(.animation) { context in
                        let t = context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: animation.duration + 0.35)
                        picture(animation.frame(at: t))
                    }
                    .onAppear { start = .now }
                } else {
                    picture(animation.frames[animation.frames.count / 2])
                }
            }
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func picture(_ frame: CGImage?) -> some View {
        if let frame { Image(decorative: frame, scale: 1).resizable().scaledToFit() }
    }
}

/// O desenho de cada efeito num cartão, na cor do texto. Tocando, é o próprio `ClickEffect` do vídeo, em escala, em
/// laço com uma pausa curta entre um clique e outro.
private struct ClickEffectIcon: View {
    let style: CursorStyle.ClickStyle
    let playing: Bool
    @State private var start = Date.now

    var body: some View {
        Group {
            if playing {
                TimelineView(.animation) { context in
                    let duration = ClickEffect.duration(style)
                    let t = context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: duration + 0.35)
                    Canvas { canvas, size in Self.draw(ClickEffect.marks(style, progress: t / duration), in: &canvas, size: size) }
                }
                .onAppear { start = .now }  // começa no instante em que o mouse entra
            } else {
                still
            }
        }
        .frame(width: 44, height: 44)
        .foregroundStyle(.primary)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var still: some View {
        switch style {
        case .ripple:
            Circle().strokeBorder(lineWidth: 2).frame(width: 26, height: 26)
        case .dot:
            Circle().frame(width: 18, height: 18)
        case .burst:
            ZStack {  // numa peça só: solto no `Group`, cada traço ganhava o próprio cartão
                ForEach(0..<8) { i in
                    Capsule().frame(width: 2.5, height: 7).offset(y: -15).rotationEffect(.degrees(Double(i) * 45))
                }
            }
        }
    }

    /// Medidas do vídeo (o maior efeito chega a ~58 de raio) num cartão de 44 pt.
    private static func draw(_ marks: [(mark: ClickEffect.Mark, alpha: Double)], in canvas: inout GraphicsContext, size: CGSize) {
        let scale = min(size.width, size.height) / 2 / 58
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        func circle(_ r: Double) -> Path {
            Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))
        }
        for (mark, alpha) in marks where alpha > 0.005 {
            canvas.opacity = alpha
            switch mark {
            case .ring(let radius, let width):
                let w = max(width * scale, 1.5)
                canvas.stroke(circle(radius * scale - w / 2), with: .foreground, lineWidth: w)
            case .disk(let radius):
                canvas.fill(circle(radius * scale), with: .foreground)
            case .spoke(let angle, let from, let to, let width):
                var line = Path()
                line.move(to: CGPoint(x: center.x + cos(angle) * from * scale, y: center.y + sin(angle) * from * scale))
                line.addLine(to: CGPoint(x: center.x + cos(angle) * to * scale, y: center.y + sin(angle) * to * scale))
                canvas.stroke(line, with: .foreground, style: StrokeStyle(lineWidth: max(width * scale, 1.5), lineCap: .round))
            }
        }
    }
}
