import CoreImage

/// O quadro de uma emenda com transição. `offset`: quanto falta para a emenda (negativo antes dela) e `half`: meia duração
/// da transição. `other`: o quadro do outro trecho; sem ele (os que não misturam, ou sem sobra na ponta da gravação), o
/// trecho que passa escurece até o preto (ou clareia até o branco) e volta.
enum SeamEffect {
    static func image(_ transition: TimeRange.Transition, current: CIImage, other: CIImage?, offset: Double, half: Double,
                      size: CGSize) -> CIImage {
        guard transition.blends, let other else {
            return fade(current, toward: abs(offset) / half, white: transition == .fadeWhite)
        }
        let (from, to) = offset < 0 ? (current, other) : (other, current)
        let p = progress(offset: offset, half: half), eased = p * p * (3 - 2 * p)
        let frame = CGRect(origin: .zero, size: size)
        switch transition {
        case .slide:
            return to.transformed(by: CGAffineTransform(translationX: (1 - eased) * size.width, y: 0))
                .composited(over: from.transformed(by: CGAffineTransform(translationX: -eased * size.width, y: 0)))
                .cropped(to: frame)
        case .wipe:
            return to.cropped(to: CGRect(x: 0, y: 0, width: eased * size.width, height: size.height)).composited(over: from)
        case .zoom:
            // O de antes aproxima; o de depois chega já aproximado e assenta: os dois sempre cobrem o quadro.
            return dissolve(scaled(from, by: 1 + 0.3 * eased, in: size), into: scaled(to, by: 1.15 - 0.15 * eased, in: size), at: p)
                .cropped(to: frame)
        case .blur:
            let radius = sin(.pi * p) * 0.03 * max(size.width, size.height)
            return dissolve(blurred(from, radius: radius, in: frame), into: blurred(to, radius: radius, in: frame), at: p)
        default:
            return dissolve(from, into: to, at: p)
        }
    }

    /// De 0 (meia transição antes da emenda) a 1 (meia depois).
    static func progress(offset: Double, half: Double) -> Double { min(max((offset + half) / (2 * half), 0), 1) }

    /// `toward`: 1 longe da emenda (o quadro como é), 0 nela (todo preto ou todo branco).
    private static func fade(_ image: CIImage, toward k: Double, white: Bool) -> CIImage {
        let lift = white ? 1 - k : 0
        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: k, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: k, w: 0), "inputBiasVector": CIVector(x: lift, y: lift, z: lift, w: 0),
        ])
    }

    private static func dissolve(_ from: CIImage, into to: CIImage, at p: Double) -> CIImage {
        from.applyingFilter("CIDissolveTransition", parameters: [kCIInputTargetImageKey: to, kCIInputTimeKey: p])
    }

    private static func scaled(_ image: CIImage, by scale: Double, in size: CGSize) -> CIImage {
        image.transformed(by: CGAffineTransform(translationX: -size.width / 2, y: -size.height / 2)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: size.width / 2, y: size.height / 2)))
    }

    private static func blurred(_ image: CIImage, radius: Double, in frame: CGRect) -> CIImage {
        guard radius > 0.5 else { return image }
        return image.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: frame)
    }
}
