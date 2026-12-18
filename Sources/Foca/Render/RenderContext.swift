import CoreImage
import CoreVideo
import Metal
import Synchronization

/// O contexto Core Image do app, na GPU. Um só, reaproveitado por preview, exportação e amostras.
enum RenderContext {
    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let made = Atomic(false)
    static let shared: CIContext = {
        made.store(true, ordering: .relaxed)
        var options: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!,
            .cacheIntermediates: false,
            .name: "Foca",
        ]
        options[.outputColorSpace] = colorSpace
        if let device = MTLCreateSystemDefaultDevice() { return CIContext(mtlDevice: device, options: options) }
        return CIContext(options: options)
    }()

    /// Solta o que a renderização guarda entre um editor e outro: fundos prontos, arquivos de vídeo abertos e os caches
    /// do Core Image. Para quando nenhuma janela está aberta e o Foca fica só na barra de menus; o próximo editor refaz.
    static func releaseCaches() {
        BackgroundPresets.dropCache()
        EditedVideo.dropOpenedFiles()
        // Só se já existe: fechar a biblioteca sem ter aberto um editor criava o contexto (e a GPU) só para esvaziá-lo.
        if made.load(ordering: .relaxed) { shared.clearCaches() }
    }

    /// Desenha `image` num buffer novo na GPU (IOSurface), para reaproveitar sem recalcular a cada frame.
    /// `dither`: só para imagens opacas (fundos).
    static func bake(_ image: CIImage, size: CGSize, dither: Bool = false) -> CIImage {
        let width = max(1, Int(size.width)), height = max(1, Int(size.height))
        var buffer: CVPixelBuffer?
        let attributes: [String: Any] = [kCVPixelBufferIOSurfacePropertiesKey as String: [:],
                                         kCVPixelBufferMetalCompatibilityKey as String: true]
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &buffer)
        guard let buffer else { return image }
        if dither {
            ditherInto(buffer, image)
        } else {
            shared.render(image, to: buffer, bounds: CGRect(x: 0, y: 0, width: width, height: height), colorSpace: colorSpace)
        }
        return CIImage(cvPixelBuffer: buffer, options: [.colorSpace: colorSpace])
    }

    /// Quantiza para 8 bits com dither ordenado (Bayer 8x8, ±0,5/255): gradientes suaves sem faixas.
    /// Na CPU, uma vez por fundo, em faixas de linhas para não alocar o quadro inteiro em float.
    private static func ditherInto(_ buffer: CVPixelBuffer, _ image: CIImage) {
        let bayer: [Float] = [0, 32, 8, 40, 2, 34, 10, 42, 48, 16, 56, 24, 50, 18, 58, 26,
                              12, 44, 4, 36, 14, 46, 6, 38, 60, 28, 52, 20, 62, 30, 54, 22,
                              3, 35, 11, 43, 1, 33, 9, 41, 51, 19, 59, 27, 49, 17, 57, 25,
                              15, 47, 7, 39, 13, 45, 5, 37, 63, 31, 55, 23, 61, 29, 53, 21].map { ($0 + 0.5) / 64 - 0.5 }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) else { return }
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let strip = 64
        var floats = [Float](repeating: 0, count: width * strip * 4)
        for top in stride(from: 0, to: height, by: strip) {
            let rows = min(strip, height - top)
            // A linha 0 do bitmap é o topo; no Core Image o topo da imagem é y = altura.
            floats.withUnsafeMutableBytes { bytes in
                shared.render(image, toBitmap: bytes.baseAddress!, rowBytes: width * 16,
                              bounds: CGRect(x: 0, y: height - top - rows, width: width, height: rows),
                              format: .RGBAf, colorSpace: colorSpace)
            }
            floats.withUnsafeBufferPointer { f in
                for r in 0..<rows {
                    let row = base + (top + r) * rowBytes
                    let y = (top + r) % 8 * 8
                    for x in 0..<width {
                        let threshold = bayer[y + x % 8]
                        let i = (r * width + x) * 4
                        func channel(_ v: Float) -> UInt8 { UInt8(min(max(v * 255 + threshold, 0), 255).rounded()) }
                        row[x * 4] = channel(f[i + 2])
                        row[x * 4 + 1] = channel(f[i + 1])
                        row[x * 4 + 2] = channel(f[i])
                        row[x * 4 + 3] = 255
                    }
                }
            }
        }
    }

    /// Desenha com Core Graphics numa imagem branca com alfa (máscaras e o cursor padrão).
    static func draw(size: CGSize, _ body: (CGContext) -> Void) -> CIImage {
        let width = max(1, Int(size.width.rounded(.up))), height = max(1, Int(size.height.rounded(.up)))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return CIImage.empty() }
        body(context)
        guard let image = context.makeImage() else { return CIImage.empty() }
        return bake(CIImage(cgImage: image), size: CGSize(width: width, height: height))
    }
}
