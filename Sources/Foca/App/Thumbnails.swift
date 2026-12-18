import AVFoundation

/// Miniaturas geradas fora da thread principal e guardadas na memória enquanto alguma janela está aberta.
actor Thumbnails {
    static let shared = Thumbnails()
    private var cache: [URL: CGImage] = [:]
    private var generation = 0
    // shortcut: esquece tudo ao passar do limite (cerca de 1 MB cada); um LRU se rolar uma biblioteca enorme ficar lento.
    static let limit = 96

    /// Sem janelas abertas, as miniaturas (cerca de 1 MB cada) não servem para nada: a biblioteca as refaz ao abrir.
    func clear() {
        cache.removeAll()
        generation += 1
    }

    func image(for item: LibraryItem) async -> CGImage? {
        if let cached = cache[item.id] { return cached }
        let started = generation
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: item.project.screenURL))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 400)
        // Perto de 1 s, para pular o primeiro frame (muitas vezes preto); em vídeos curtos, o meio.
        let time = CMTime(seconds: min(1, (item.info?.duration ?? 0) / 2), preferredTimescale: 600)
        guard let result = try? await generator.image(at: time) else { return nil }
        // Limpo enquanto gerava (a janela fechou): entrega, mas não guarda, senão o cache voltava a encher sozinho.
        guard started == generation else { return result.image }
        if cache.count >= Self.limit { cache.removeAll() }
        cache[item.id] = result.image
        return result.image
    }
}
