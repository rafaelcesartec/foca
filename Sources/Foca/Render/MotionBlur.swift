import CoreImage

/// O desfoque de movimento do zoom e do cursor: o rastro do que andou durante o obturador, em volta do instante do
/// quadro. Sutil e sem controle; o que está parado (ou quase) não desfoca, e o quadro sai igual ao de antes.
enum MotionBlur {
    /// Segundos de obturador, os mesmos em qualquer fps (o de 180° a 60 fps): o preview e o vídeo exportado ficam iguais.
    // shortcut: o obturador conta no tempo da gravação, então um trecho acelerado borra menos do que anda na tela; somar a velocidade do trecho se incomodar.
    static let shutter = 1.0 / 120
    /// Rastro em pixels de saída (a cada 1080 do lado menor) até onde nada desfoca: o texto que mal anda continua nítido.
    static let threshold = 1.5
    /// O rastro mais longo, para um movimento muito rápido não virar borrão.
    static let cap = 24.0

    /// O rastro desenhado para quem andou `moved` pixels de saída no obturador: nada até o limiar e, dali, cresce sem
    /// salto até o teto.
    static func length(_ moved: Double, unit: Double) -> Double {
        min(max(moved - threshold * unit, 0), cap * unit)
    }

    // De 1× a 1,25× entra aos poucos e, quando começa o rastro, já saiu por completo.
    static func lanczosWeight(scale: Double, moved: Double, unit: Double) -> Double {
        let enlargement = min(1, max(0, (scale - 1) / (ZoomTuning.scales.lowerBound - 1)))
        return enlargement * max(0, 1 - moved / (threshold * unit))
    }

    /// A tela gravada (`screen`, já com a borda estendida) posta por `fit` e ampliada por `view`, borrada pelo caminho da
    /// câmera: `from` e `to` são a cena no começo e no fim do obturador. É a média de cópias em posições da câmera entre
    /// os dois: exata no zoom e no deslize juntos, e mais leve que o `CIZoomBlur` (em 4K, até ~3 ms contra ~13 ms por quadro).
    static func camera(_ screen: CIImage, fit: CGAffineTransform, view: CGAffineTransform, from: CGAffineTransform,
                       to: CGAffineTransform, size: CGSize, unit: Double, maximumQuality: Bool = false) -> CIImage {
        // Com escala e deslize, o ponto que mais anda é um canto do quadro.
        let move = from.inverted().concatenating(to)
        let corners = [CGPoint.zero, CGPoint(x: size.width, y: 0), CGPoint(x: 0, y: size.height), CGPoint(x: size.width, y: size.height)]
        let moved = corners.map { hypot($0.applying(move).x - $0.x, $0.applying(move).y - $0.y) }.max() ?? 0
        let drawn = length(moved, unit: unit)
        guard drawn > 0 else {
            let transform = fit.concatenating(view)
            let scale = min(transform.a, transform.d)
            let weight = maximumQuality ? lanczosWeight(scale: scale, moved: moved, unit: unit) : 0
            guard weight > 0 else { return screen.transformed(by: transform) }
            // Em luz linear, o Lanczos deixa um contorno escuro nas letras claras.
            let enlarged = screen.applyingFilter("CILinearToSRGBToneCurve")
                .applyingFilter("CILanczosScaleTransform", parameters: [
                    kCIInputScaleKey: transform.d, kCIInputAspectRatioKey: transform.a / transform.d,
                ])
                .transformed(by: CGAffineTransform(translationX: transform.tx, y: transform.ty))
                .applyingFilter("CIColorClamp")
                .applyingFilter("CISRGBToneCurveToLinear")
            if weight >= 1 { return enlarged }
            return screen.transformed(by: transform).applyingFilter("CIDissolveTransition", parameters: [
                kCIInputTargetImageKey: enlarged, kCIInputTimeKey: weight,
            ])
        }
        // Uma cópia a cada 2 pixels (a cada 1080) do rastro: com o peso em triângulo, mais juntas não muda o que se vê.
        let count = Int((drawn / (2 * unit)).rounded(.up)) + 1
        let spread = drawn / moved  // o pedaço do obturador que o rastro cobre, em volta do instante do quadro
        // Peso em triângulo, mais forte no instante do quadro: com pesos iguais, o contorno das letras marca as pontas do rastro.
        let places = (0..<count).map { (Double($0) + 0.5) / Double(count) }
        let weights = places.map { 1 - abs(2 * $0 - 1) }, total = weights.reduce(0, +)
        // O quadro do vídeo numa textura só: lido direto, cada cópia levaria as texturas dele, e o kernel passaria do limite.
        let frozen = screen.insertingIntermediate(cache: false)
        var sum = CIImage.empty()
        for (i, place) in places.enumerated() {
            let t = 0.5 + spread * (place - 0.5)
            func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
            let at = CGAffineTransform(a: mix(from.a, to.a), b: mix(from.b, to.b), c: mix(from.c, to.c), d: mix(from.d, to.d),
                                       tx: mix(from.tx, to.tx), ty: mix(from.ty, to.ty))
            // O `CIColorMatrix` trabalha sem o alfa multiplicado: pesar só o alfa já pesa a cor.
            let copy = frozen.transformed(by: fit.concatenating(at))
                .applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: weights[i] / total)])
            sum = i == 0 ? copy : copy.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: sum])
        }
        return sum
    }

    /// `image` borrada numa reta pelo quanto andou no obturador (pixels de saída): o cursor.
    static func streak(_ image: CIImage, by moved: CGVector, unit: Double) -> CIImage {
        let drawn = length(hypot(moved.dx, moved.dy), unit: unit)
        guard drawn > 0 else { return image }
        // O `CIMotionBlur` é um borrão de sigma igual ao raio: o mesmo espalhamento do triângulo de `camera`, √24 raios.
        return image.applyingFilter("CIMotionBlur", parameters: [
            kCIInputRadiusKey: drawn / 24.0.squareRoot(), kCIInputAngleKey: atan2(moved.dy, moved.dx),
        ])
    }
}
