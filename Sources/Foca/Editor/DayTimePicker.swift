import SwiftUI

/// O balão que abre ao clicar num papel de parede do Mac com versões do dia: uma foto por versão (Amanhecer, Manhã, Dia,
/// Tarde, Pôr do sol, Noite), com o nome no aviso. Escolher uma usa ela no fundo.
struct DayTimePicker: View {
    /// De onde vêm as versões: as fotos de um HEIC ou os animados de uma mesma cena.
    enum Source: Equatable {
        /// `chosen`: o momento em uso; nil com o arquivo inteiro (`wholeFile`, vale a primeira foto) ou com outro fundo.
        case photos(URL, chosen: DayTime?, wholeFile: Bool)
        /// `chosen`: o animado em uso, se é desta cena.
        case videos([MacAerials.Video], chosen: URL?)
    }

    let source: Source
    let choose: (Background, _ copy: Bool) -> Void
    @State private var frames: [DayTime.Frame] = []
    @State private var thumbnails: [DayTime: CGImage] = [:]

    private struct Option: Identifiable {
        var time: DayTime
        var selected: Bool
        var id: DayTime { time }
    }

    var body: some View {
        // No balão a largura não vem de fora: colunas fixas, na largura máxima da peça retangular.
        let columns = Array(repeating: GridItem(.fixed(ChoiceShape.wideWidth.upperBound), spacing: ChoiceShape.spacing),
                            count: min(max(options.count, 1), 3))
        LazyVGrid(columns: columns, spacing: ChoiceShape.spacing) {
            ForEach(options) { tile($0) }
        }
        .padding(10)
        .task { await load() }
    }

    private var options: [Option] {
        switch source {
        case .photos(_, let chosen, let wholeFile):
            frames.map { Option(time: $0.time, selected: $0.time == chosen || chosen == nil && wholeFile && $0.index == 0) }
        case .videos(let videos, let chosen):
            videos.compactMap { video in video.time.map { Option(time: $0, selected: video.url == chosen) } }
        }
    }

    private func tile(_ option: Option) -> some View {
        ChoiceTile(title: option.time.title, selected: option.selected, shape: .wide) { pick(option.time) } face: {
            Design.Surface.well.overlay {
                if let image = thumbnails[option.time] { Image(decorative: image, scale: 2).resizable().scaledToFill() }
            }
            // O ícone do horário no canto, como o selo de versões no card da galeria.
            .overlay(alignment: .bottomLeading) { CornerBadge(symbol: option.time.symbol) }
        }
    }

    private func pick(_ time: DayTime) {
        switch source {
        case .photos(let url, _, _):
            guard let frame = frames.first(where: { $0.time == time }) else { return }
            Task { if let file = await DayTime.extract(frame, from: url) { choose(.image(file), true) } }
        case .videos(let videos, _):
            if let video = videos.first(where: { $0.time == time }) { choose(.video(video.url), false) }  // o animado fica no macOS
        }
    }

    private func load() async {
        switch source {
        case .photos(let url, _, _):
            let found = await DayTime.loadFrames(of: url)
            frames = found
            for frame in found { thumbnails[frame.time] = await MacWallpapers.thumbnail(url, index: frame.index) }
        case .videos(let videos, _):
            for video in videos { if let time = video.time { thumbnails[time] = await MacAerials.thumbnail(video.url) } }
        }
    }
}

/// O ícone branco no canto de baixo de uma miniatura: o selo de versões do dia no card e o horário no balão.
struct CornerBadge: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.5), radius: 2)
            .padding(6)
            .accessibilityHidden(true)
    }
}
