import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// A fileira do Estilo do cursor: o "+" que traz um pacote de cursor (uma pasta, ou imagens PNG ou SVG soltas), os três
/// desenhados pelo Foca e os pacotes da biblioteca, cada um com a imagem `default` e, ao passar o mouse, o "×" que o tira da
/// biblioteca. Quebra em linhas quando não cabe.
struct CursorStyleOptions: View {
    let model: EditorModel
    @State private var previews: [CursorStyle.Shape: CGImage] = [:]
    @State private var packs: [Pack] = []

    private struct Pack: Identifiable {
        let folder: URL
        let name: String
        let image: CGImage?
        var id: URL { folder }
    }

    private var cursor: CursorStyle { model.edits.cursor }

    var body: some View {
        ChoiceGrid {
            AddTile(title: "Adicionar cursor", action: add)
            ForEach(CursorStyle.Shape.allCases, id: \.self) { shape in
                ChoiceTile(title: shape.title, selected: cursor.pack == nil && cursor.shape == shape) {
                    model.change { $0.cursor.shape = shape; $0.cursor.pack = nil }
                } face: {
                    if let image = previews[shape] { picture(image) }
                }
            }
            ForEach(packs) { pack in
                // O nome vem do pacote.
                ChoiceTile(title: "\(pack.name)", selected: cursor.pack == pack.folder.lastPathComponent) { choose(pack.folder) } face: {
                    if let image = pack.image { picture(image) }
                }
                .removable("Remover \(pack.name) da biblioteca") { remove(pack.folder) }
            }
        }
        .packDrop(install)
        .task {
            previews = Dictionary(uniqueKeysWithValues: CursorStyle.Shape.allCases.compactMap { shape in
                CursorSprite.preview(shape).map { (shape, $0) }
            })
            reload()
        }
    }

    private func picture(_ image: CGImage) -> some View {
        Image(decorative: image, scale: 4).resizable().scaledToFit().padding(10)
    }

    private func reload() {
        packs = CursorPack.installed().compactMap { folder in
            (try? CursorPack.load(from: folder)).map { Pack(folder: folder, name: $0.name, image: CursorSprite.preview(pack: $0, in: folder)) }
        }
    }

    /// Copia o pacote para o projeto e o escolhe: a gravação continua igual se ele sair da biblioteca.
    private func choose(_ folder: URL) {
        do {
            let name = try model.project.adoptCursorPack(folder)
            model.change { $0.cursor.pack = name }
        } catch {
            model.report(String(localized: "Não foi possível usar este cursor: \(error.localizedDescription)"))
        }
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [.png, .svg]
        panel.allowsMultipleSelection = true
        panel.message = String(localized: "Escolha a pasta de um pacote de cursor ou as imagens (PNG ou SVG)")
        guard Usage.modal(panel.runModal) == .OK else { return }
        install(panel.urls)
    }

    /// O "+" e o arrastar caem aqui: guarda na biblioteca e já escolhe.
    private func install(_ urls: [URL]) {
        do {
            let folder = try CursorPack.install(urls)
            reload()
            choose(folder)
        } catch {
            model.report(error.localizedDescription)
        }
    }

    /// Tira da biblioteca; as gravações que o usam guardam a própria cópia, e a que o tinha escolhido volta ao desenhado.
    private func remove(_ folder: URL) {
        do { try CursorPack.remove(folder) } catch {
            model.report(String(localized: "Não foi possível tirar o cursor da biblioteca: \(error.localizedDescription)"))
        }
        reload()
        if cursor.pack == folder.lastPathComponent { model.change { $0.cursor.pack = nil } }
    }
}

extension View {
    /// Soltar arquivos ou pastas aqui faz o mesmo que o "+" (no Estilo, no efeito de clique e na galeria da Cena): a área
    /// ganha um contorno enquanto eles passam por cima. Travada, não aceita.
    func packDrop(_ perform: @escaping ([URL]) -> Void) -> some View { modifier(PackDrop(perform: perform)) }
}

private struct PackDrop: ViewModifier {
    let perform: ([URL]) -> Void
    @Environment(\.isEnabled) private var isEnabled
    @State private var targeted = false

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())  // o vão entre os cartões também aceita
            .overlay {
                Design.shape(Design.Radius.card)
                    .strokeBorder(Color.accentColor.opacity(targeted ? 0.6 : 0), lineWidth: 2)
                    .padding(-6)
                    .allowsHitTesting(false)
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard isEnabled, !urls.isEmpty else { return false }
                perform(urls)
                return true
            } isTargeted: { targeted = $0 && isEnabled }
    }
}
