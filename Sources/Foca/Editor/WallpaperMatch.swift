import CoreGraphics
import Foundation

/// Qual papel de parede do Mac é a foto que a gravação tirou da mesa (`desktop.heic`), para a galeria da Cena não mostrar
/// o mesmo duas vezes. A gravação só guarda a foto, então a comparação é pela imagem.
enum WallpaperMatch {
    /// O papel de parede e, num dinâmico, a versão do dia que bateu.
    struct Found: Equatable, Sendable {
        var url: URL
        var time: DayTime?
    }

    /// A maior distância que ainda é o mesmo papel de parede. Nas gravações reais o certo fica a 0,013 e o segundo a 0,256;
    /// os dois quadros diferentes mais parecidos dos papéis de parede do Mac (iMac Rosa e Laranja) ficam a 0,115.
    static let limit = 0.05

    /// A imagem cortada no centro para a proporção da foto (a mesa amplia o papel de parede até preencher a tela), reduzida a
    /// 16×9 de cor média e dividida pelo brilho médio: a foto da tela pode sair mais escura que o arquivo (na real, metade).
    static func signature(_ image: CGImage, aspect: Double) -> [Double]? {
        let width = Double(image.width), height = Double(image.height), columns = 16, rows = 9
        let crop = width / height > aspect
            ? CGRect(x: (width - height * aspect) / 2, y: 0, width: height * aspect, height: height)
            : CGRect(x: 0, y: (height - width / aspect) / 2, width: width, height: width / aspect)
        guard let cropped = image.cropping(to: crop.integral),
              let context = CGContext(data: nil, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: columns * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: columns, height: rows))
        guard let data = context.data else { return nil }
        let bytes = data.bindMemory(to: UInt8.self, capacity: columns * rows * 4)
        let colors = (0..<columns * rows * 4).filter { $0 % 4 != 3 }.map { Double(bytes[$0]) / 255 }
        let mean = colors.reduce(0, +) / Double(colors.count)
        return colors.map { $0 / max(mean, 0.01) }
    }

    static func distance(_ a: [Double], _ b: [Double]) -> Double {
        zip(a, b).map { abs($0 - $1) }.reduce(0, +) / Double(max(a.count, 1))
    }

    /// O candidato mais parecido com a foto, se ficar abaixo do limite.
    static func closest<Key>(to photo: [Double], among candidates: [(Key, [Double])], limit: Double = limit) -> Key? {
        let best = candidates.map { ($0.0, distance(photo, $0.1)) }.min { $0.1 < $1.1 }
        return best.flatMap { $0.1 < limit ? $0.0 : nil }
    }

    /// A foto da mesa ainda vai ser comparada: nada decidido, e ela não é um arquivo da própria lista do Mac.
    static func isPending(_ match: Found??, desktop: URL?, wallpapers: [URL]) -> Bool {
        if case .none = match, let desktop { return !wallpapers.contains(desktop) }
        return false
    }

    /// A peça "Papel de parede atual" aparece na galeria? Decidido, só quando nenhum do Mac bateu. Antes de comparar a foto
    /// fica de fora (apareceria e sumiria um segundo depois), e sem foto ela espera a lista do Mac carregar.
    static func showsPhoto(_ match: Found??, desktop: URL?, wallpapers: [URL]) -> Bool {
        if let match { return match == nil }
        guard let desktop else { return !wallpapers.isEmpty }
        return wallpapers.contains(desktop)
    }

    /// A foto contra as miniaturas dos papéis de parede que a galeria já carregou, fora do ator principal.
    @concurrent
    static func find(_ photo: CGImage, among candidates: [(Found, CGImage)]) async -> Found? {
        let aspect = Double(photo.width) / Double(photo.height)
        guard let target = signature(photo, aspect: aspect) else { return nil }
        return closest(to: target, among: candidates.compactMap { found, image in signature(image, aspect: aspect).map { (found, $0) } })
    }
}
