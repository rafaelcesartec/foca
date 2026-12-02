import AVFoundation

/// Miniaturas geradas fora da thread principal e guardadas na memória enquanto alguma janela está aberta.
// shortcut: o cache cresce sem limite com a janela aberta, quando a biblioteca passar de centenas de gravações.
actor Thumbnails {
    static let shared = Thumbnails()
    private var cache: [URL: CGImage] = [:]

    /// Sem janelas abertas, as miniaturas (cerca de 1 MB cada) não servem para nada: a biblioteca as refaz ao abrir.
    func clear() { cache.removeAll() }

    func image(for item: LibraryItem) async -> CGImage? {
        if let cached = cache[item.id] { return cached }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: item.project.screenURL))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 400)
        // Perto de 1 s, para pular o primeiro frame (muitas vezes preto); em vídeos curtos, o meio.
        let time = CMTime(seconds: min(1, (item.info?.duration ?? 0) / 2), preferredTimescale: 600)
        guard let result = try? await generator.image(at: time) else { return nil }
        cache[item.id] = result.image
        return result.image
    }
}
