import AVFoundation
import AppKit
import CoreImage
import SwiftUI

/// As abas do fundo no painel Cena.
enum SceneTab: CaseIterable {
    case images, videos, colors  // as cores e os degradês dividem uma grade só

    init(_ background: Background) {
        switch background {
        case .gradient, .custom, .wallpaper, .color: self = .colors
        case .image: self = .images
        case .video: self = .videos
        }
    }

    /// Cores e degradês são quadrados; imagens e vídeos, retangulares.
    var shape: ChoiceShape { self == .colors ? .square : .wide }

    var title: LocalizedStringResource {
        switch self {
        case .images: "Imagens"
        case .videos: "Vídeos"
        case .colors: "Cores"
        }
    }
}

/// O que a pessoa guardou (cores, degradês, imagens e vídeos) e o que o Mac traz (papéis de parede e animados), lido uma vez por vez que a galeria muda.
struct SceneContents: Equatable {
    var colors: [String] = []
    var gradients: [BackgroundGallery.Gradient] = []
    var images: [URL] = []
    var videos: [URL] = []
    var macWallpapers: [URL] = []
    var macAerials: [MacAerials.Video] = []

    @MainActor
    static func load() -> SceneContents {
        SceneContents(colors: BackgroundGallery.colors(), gradients: BackgroundGallery.gradients(),
                      images: BackgroundGallery.images(), videos: BackgroundGallery.videos(),
                      macWallpapers: timedFirst(MacWallpapers.all()) { DayTime.frames(of: $0).count > 1 },
                      macAerials: MacAerials.installed())
    }

    /// Os papéis de parede com versões do dia primeiro (pedido do dono, 1/12/2026), cada grupo na ordem em que veio.
    static func timedFirst(_ wallpapers: [URL], isTimed: (URL) -> Bool) -> [URL] {
        let timed = Set(wallpapers.filter(isTimed))
        return wallpapers.filter(timed.contains) + wallpapers.filter { !timed.contains($0) }
    }

    /// Quantas peças a aba mostra (o [+] e o Papel de parede atual entram), para a galeria ter a altura da maior aba.
    func count(_ tab: SceneTab, desktopShown: Bool) -> Int {
        switch tab {
        case .colors: 1 + colors.count + gradients.count + BackgroundPresets.all.count
        case .images: 1 + (desktopShown ? 1 : 0) + images.count + macWallpapers.count
        case .videos: 1 + videos.count + MacAerials.scenes(macAerials).count
        }
    }
}

/// Uma peça da galeria.
private struct Piece: Identifiable {
    var background: Background
    var name: LocalizedStringResource
    var mine = false     // da pessoa: tem o "×"
    var desktop = false  // o Papel de parede atual
    var variants: [MacAerials.Video] = []  // um animado do Mac com versões do dia: os vídeos dele, na ordem do dia
    var id: String { (desktop ? "mesa " : "") + "\(background)" }
}

/// A grade da aba escolhida: o [+], as peças da pessoa e as do Foca e do Mac.
struct SceneGallery: View {
    let tab: SceneTab
    let contents: SceneContents
    let selected: Background
    /// A mesa de agora (o fundo das gravações novas), se o Mac já baixou a imagem inteira.
    let desktop: URL?
    /// O papel de parede do Mac que a foto da mesa mostra: nil antes de comparar, `.some(nil)` sem nenhum.
    let desktopWallpaper: WallpaperMatch.Found??
    let height: CGFloat
    let swatches: [Background: CGImage]
    let choose: (Background, _ copy: Bool) -> Void
    let remove: (Background) -> Void
    let add: () -> Void
    /// A mesma peça que o fundo escolhido? Imagens e vídeos são cópias no projeto: valem pelo nome e pelo tamanho.
    let isSelected: (Background) -> Bool
    let found: (WallpaperMatch.Found?) -> Void
    @State private var thumbnails: [URL: CGImage] = [:]
    @State private var dynamic: Set<URL> = []  // com versões do dia: a miniatura em faixas e o selo
    @State private var compared: Set<URL> = []  // papéis de parede do Mac já comparados com a foto da mesa

    var body: some View {
        ScrollView {
            ChoiceGrid(shape: tab.shape) {
                AddTile(title: addName, shape: tab.shape, action: add)
                ForEach(pieces) { piece in tile(piece) }
            }
            .padding(.vertical, 1)
        }
        .scrollBounceBehavior(.basedOnSize)
        .softScrollEdge()
        .frame(height: height)
        .task(id: urls) {
            // A foto da mesa se compara com cada papel de parede do Mac assim que as miniaturas dele carregam: o de agora é o
            // primeiro da lista, e a peça dele já aparece escolhida. Até decidir, a peça da foto fica de fora (`showsPhoto`).
            // shortcut: sem nenhum igual, a foto só entra no fim da passada e empurra a grade (Big Sur #2 e #7, que o DayTime não
            // lista, e papel de parede que saiu da lista); comparar antes de abrir a galeria se incomodar.
            var photo: CGImage?
            if tab == .images, let desktop, WallpaperMatch.isPending(desktopWallpaper, desktop: desktop, wallpapers: contents.macWallpapers) {
                photo = await MacWallpapers.thumbnail(desktop)
                thumbnails[desktop] = photo  // sem nenhum igual, a peça da foto entra já com a imagem
                if photo == nil { found(nil) }  // foto ilegível: nada a comparar, e a peça não pode ficar escondida
            }
            for piece in pieces {
                switch piece.background {
                case .image(let url) where thumbnails[url] == nil:
                    // Um papel de parede do Mac com versões mostra todas, em faixas, como nos Ajustes do Sistema.
                    let frames = piece.mine ? [] : await DayTime.loadFrames(of: url)
                    var versions: [(WallpaperMatch.Found, CGImage)] = []
                    var thumbnail: CGImage?
                    if frames.count > 1 {
                        for frame in frames {
                            guard let image = await MacWallpapers.thumbnail(url, index: frame.index) else { continue }
                            versions.append((.init(url: url, time: frame.time), image))
                        }
                        thumbnail = await DayTime.thumbnail(versions.map(\.1))
                    } else {
                        thumbnail = await MacWallpapers.thumbnail(url)
                        if let thumbnail { versions = [(.init(url: url), thumbnail)] }
                    }
                    var match: WallpaperMatch.Found?
                    let isCandidate = photo != nil && !piece.mine && !piece.desktop
                    if let photo, isCandidate { match = await WallpaperMatch.find(photo, among: versions) }
                    // A miniatura e o resultado no mesmo passo: a peça que bateu já aparece escolhida.
                    thumbnails[url] = thumbnail
                    if frames.count > 1 { dynamic.insert(url) }
                    if isCandidate { compared.insert(url) }
                    if let match { photo = nil; found(match) }
                case .video(let url) where thumbnails[url] == nil && piece.variants.count > 1:
                    var images: [CGImage] = []
                    for video in piece.variants { if let image = await MacAerials.thumbnail(video.url) { images.append(image) } }
                    thumbnails[url] = await DayTime.thumbnail(images)
                    dynamic.insert(url)
                case .video(let url) where thumbnails[url] == nil:
                    thumbnails[url] = await MacAerials.isAerial(url) ? MacAerials.thumbnail(url) : videoThumbnail(url)
                default: break
                }
            }
            // Nenhum bateu: só vale com todos comparados (uma passada reiniciada pula os que a anterior já carregou).
            if photo != nil, compared.isSuperset(of: contents.macWallpapers) { found(nil) }
        }
    }

    private var addName: LocalizedStringResource {
        switch tab {
        case .colors: "Nova cor ou degradê"
        case .images: "Adicionar imagem"
        case .videos: "Adicionar vídeo"
        }
    }

    private var pieces: [Piece] {
        switch tab {
        case .colors:
            // As cores da pessoa, as lisas do Foca, os degradês da pessoa e os do Foca (com as artes geradas).
            func solid(_ piece: BackgroundPreset) -> Bool { if case .color = piece.background { true } else { false } }
            return contents.colors.map { Piece(background: .color($0), name: "\($0)", mine: true) }
                + BackgroundPresets.all.filter(solid).map { Piece(background: $0.background, name: $0.name) }
                + contents.gradients.map { Piece(background: $0.background, name: "Degradê", mine: true) }
                + BackgroundPresets.all.filter { !solid($0) }.map { Piece(background: $0.background, name: $0.name) }
        case .images:
            // O da gravação primeiro (do Mac ou uma imagem da pessoa, como estava na tela): é o fundo que liga com a chave.
            // Quando a foto é um dos papéis de parede do Mac da lista, quem a representa é a peça dele; antes de comparar ela
            // fica de fora, para não aparecer e sumir um segundo depois.
            let photo = desktop.map { [Piece(background: .image($0), name: "Papel de parede atual", desktop: true)] }
                ?? [Piece(background: .gradient("default"), name: "Papel de parede atual", desktop: true)]
            return (WallpaperMatch.showsPhoto(desktopWallpaper, desktop: desktop, wallpapers: contents.macWallpapers) ? photo : [])
                + contents.images.map { Piece(background: .image($0), name: "\($0.deletingPathExtension().lastPathComponent)", mine: true) }
                + contents.macWallpapers.filter { $0 != desktop }.map {
                    Piece(background: .image($0), name: "\($0.deletingPathExtension().lastPathComponent)")
                }
        case .videos:
            return contents.videos.map { Piece(background: .video($0), name: "\($0.deletingPathExtension().lastPathComponent)", mine: true) }
                // Uma cena com versões do dia vira um card só: o da versão escolhida, ou o da primeira.
                + MacAerials.scenes(contents.macAerials).map { scene in
                    let shown = scene.first { isSelected(.video($0.url)) } ?? scene[0]
                    return Piece(background: .video(shown.url), name: "\(scene.count > 1 ? shown.scene : shown.name)",
                                 variants: scene.count > 1 ? scene : [])
                }
        }
    }

    private var urls: [URL] {
        pieces.compactMap { piece in
            switch piece.background {
            case .image(let url), .video(let url): url
            default: nil
            }
        }
    }

    private func tile(_ piece: Piece) -> some View {
        // A peça do Mac que bateu com a foto da mesa aparece escolhida enquanto a foto é o fundo, e clicar nela (ou na versão do
        // dia marcada) não troca a foto pelo arquivo.
        let photo = isMatch(piece) && photoSelected
        return SceneTile(piece: piece, shape: tab.shape, selected: photo || isSelected(piece.background), swatch: swatches[piece.background],
                         thumbnail: piece.background.url.flatMap { thumbnails[$0] },
                         times: times(piece),
                         chooseTime: { background, copy in
                             if photo, case .image(let file) = background,
                                DayTime.split(variantName: file.deletingPathExtension().lastPathComponent)?.time == wallpaper?.time { return }
                             choose(background, copy)
                         },
                         choose: { if !photo { choose(piece.background, piece.mine || piece.desktop) } },
                         remove: { remove(piece.background) })
    }

    private var wallpaper: WallpaperMatch.Found? { desktopWallpaper ?? nil }

    private func isMatch(_ piece: Piece) -> Bool {
        guard let wallpaper, !piece.mine else { return false }
        return piece.background == .image(wallpaper.url)
    }

    private var photoSelected: Bool { desktop.map { isSelected(.image($0)) } ?? false }

    /// As versões do dia de um papel de parede do Mac, para o balão do card; nil sem versões.
    private func times(_ piece: Piece) -> DayTimePicker.Source? {
        guard let url = piece.background.url, dynamic.contains(url) else { return nil }
        if case .video = piece.background {
            return .videos(piece.variants, chosen: piece.variants.first { isSelected(.video($0.url)) }?.url)
        }
        // A versão em uso: a foto tirada dele ("Big Sur (Noite)"), a que bateu com a foto da mesa ou, com o arquivo inteiro
        // escolhido, a primeira foto.
        var chosen: DayTime?
        if case .image(let current) = selected,
           let variant = DayTime.split(variantName: current.deletingPathExtension().lastPathComponent),
           variant.base == url.deletingPathExtension().lastPathComponent { chosen = variant.time }
        if chosen == nil, isMatch(piece), photoSelected { chosen = wallpaper?.time }
        return .photos(url, chosen: chosen, wholeFile: chosen == nil && isSelected(piece.background))
    }
}

extension Background {
    /// O arquivo da imagem ou do vídeo.
    fileprivate var url: URL? {
        switch self {
        case .image(let url), .video(let url): url
        default: nil
        }
    }
}

/// Apertar a peça a encolhe a 97%.
struct PressScale: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Design.snappy(reduceMotion), value: configuration.isPressed)
    }
}

/// Uma peça: a miniatura com o acabamento da casa (`choiceFace`) e, nas da pessoa, o "×" que aparece ao passar o mouse.
/// A de vídeo toca muda ao passar o mouse e volta ao começo ao sair.
private struct SceneTile: View {
    let piece: Piece
    let shape: ChoiceShape
    let selected: Bool
    let swatch: CGImage?
    let thumbnail: CGImage?
    /// Com versões do dia: o selo no canto, e clicar abre o balão com elas em vez de escolher.
    let times: DayTimePicker.Source?
    let chooseTime: (Background, _ copy: Bool) -> Void
    let choose: () -> Void
    let remove: () -> Void
    @State private var hovering = false
    @State private var showsTimes = false

    var body: some View {
        Button { if times == nil { choose() } else { showsTimes = true } } label: {
            ZStack {
                face
                if hovering, case .video(let url) = piece.background { VideoPreview(url: url) }
            }
            .overlay(alignment: .bottomLeading) {
                if times != nil { CornerBadge(symbol: "circle.lefthalf.filled") }
            }
            .choiceFace(selected: selected, shape: shape)
        }
        .popover(isPresented: $showsTimes, arrowEdge: .bottom) {
            if let times { DayTimePicker(source: times, choose: { chooseTime($0, $1); showsTimes = false }) }
        }
        .buttonStyle(PressScale())
        .clickable()
        .removable("Remover \(String(localized: piece.name)) da galeria", remove: piece.mine ? remove : nil)
        .onHover { hovering = $0 }
        .tooltip(piece.name)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(piece.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction(named: "Escolher", choose)
    }

    @ViewBuilder private var face: some View {
        switch piece.background {
        case .color(let hex):
            (Color(hex: hex) ?? .gray)
        default:
            Design.Surface.well.overlay {
                if let image = swatch ?? thumbnail {
                    Image(decorative: image, scale: 2).resizable().scaledToFill()
                } else if piece.desktop {
                    Image(systemName: "menubar.dock.rectangle").foregroundStyle(.secondary)  // só enquanto a imagem não carrega
                }
            }
        }
    }
}

/// O vídeo de uma peça tocando, mudo e em loop, por cima da miniatura enquanto o mouse está nela.
private struct VideoPreview: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> PreviewView { PreviewView(url: url) }
    func updateNSView(_ view: PreviewView, context: Context) {}

    final class PreviewView: NSView {
        private let player = AVQueuePlayer()
        private var looper: AVPlayerLooper?

        init(url: URL) {
            super.init(frame: .zero)
            wantsLayer = true
            let layer = AVPlayerLayer(player: player)
            layer.videoGravity = .resizeAspectFill
            self.layer = layer
            player.isMuted = true
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
            player.play()
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func removeFromSuperview() {
            player.pause()
            super.removeFromSuperview()
        }
    }
}

/// O primeiro quadro de um vídeo, pequeno.
@concurrent
func videoThumbnail(_ url: URL) async -> CGImage? {
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: 240, height: 240)
    return try? await generator.image(at: .zero).image
}

/// Amostras dos fundos desenhados (degradês, artes e os degradês da pessoa), fora da thread principal.
@concurrent
func renderSwatches(_ backgrounds: [Background]) async -> [Background: CGImage] {
    let context = CIContext()
    var result: [Background: CGImage] = [:]
    for background in backgrounds {
        let image = BackgroundPresets.image(background, size: CGSize(width: 92, height: 69))
        result[background] = context.createCGImage(image, from: image.extent)
    }
    return result
}
