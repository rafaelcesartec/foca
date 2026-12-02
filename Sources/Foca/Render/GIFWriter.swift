import CoreGraphics
import Foundation

/// Grava um GIF quadro a quadro, codificado aqui (LZW, o do formato GIF). O ImageIO não serve: ele segura todos os quadros
/// até o fim (um GIF de 20 s em 720p passava de 1 GB) e refaz a paleta de cada quadro por conta própria, dando à mesma cor
/// tons um pouco diferentes; numa tela escura, essa diferença desenhava a janela anterior e o rastro do cursor.
/// Aqui todo quadro usa a mesma `GIFPalette`, gravada uma vez no cabeçalho, e o que mudou se acha comparando os índices.
/// Numa gravação de tela quase tudo fica parado: cada quadro grava só o retângulo que mudou, por cima do anterior, com o
/// que não mudou dentro dele transparente (comprime quase de graça), e um quadro igual ao anterior só soma o tempo dele.
final class GIFWriter {
    private let file: FileHandle
    private let loops: Bool
    private var palette: GIFPalette
    /// O índice da paleta que o GIF mostra em cada pixel até agora, linha a linha de cima para baixo.
    private var shown: [UInt8] = []
    private var width = 0, height = 0
    /// O último quadro, esperando: se o próximo for igual, só o tempo dele cresce.
    private var pending: (bytes: [UInt8], delay: Int, transparent: Bool)?
    /// Os bytes que já foram para o arquivo e o peso do cabeçalho com o primeiro quadro, o inteiro: o `GIFFit` estima o
    /// peso do GIF por eles, sem ler o arquivo.
    private(set) var bytesWritten = 0
    private(set) var firstFrameBytes = 0

    /// A paleta tem no máximo 255 cores (0 a 254): o último índice fica para o transparente.
    static let transparent: UInt8 = 255
    /// O bloco de controle que vai antes de cada quadro.
    private static let controlSize = 8

    init(to url: URL, loops: Bool, palette: GIFPalette? = nil) throws {
        guard FileManager.default.createFile(atPath: url.path, contents: nil), let file = FileHandle(forWritingAtPath: url.path) else {
            throw FocaError.message(String(localized: "Não foi possível criar o GIF em \(url.path)."))
        }
        self.file = file
        self.loops = loops
        self.palette = palette ?? .uniform  // sem quadros de amostra: uma paleta neutra, não a do primeiro quadro
    }

    /// `delay` em centésimos de segundo, a unidade do GIF.
    func add(_ image: CGImage, delay: Int) throws {
        let indices = palette.indices(try Self.rgba(image), width: image.width)
        guard !shown.isEmpty else {
            (width, height, shown) = (image.width, image.height, indices)
            let head = header()
            try file.write(contentsOf: Data(head))
            bytesWritten += head.count
            let block = Self.block(indices, x: 0, y: 0, width: width, height: height)
            firstFrameBytes = head.count + Self.controlSize + block.count
            pending = (block, delay, false)
            return
        }
        guard image.width == width, image.height == height else { throw FocaError.message(String(localized: "Os quadros do GIF mudaram de tamanho.")) }
        guard let rect = Self.changed(indices, from: shown, width: width, height: height) else {
            pending?.delay += delay
            return
        }
        try flush()
        let (x, y, w, h) = (Int(rect.minX), Int(rect.minY), Int(rect.width), Int(rect.height))
        // O retângulo com o que mudou e o resto transparente.
        var patch = [UInt8](repeating: Self.transparent, count: w * h)
        for row in 0..<h {
            for column in 0..<w {
                let i = (y + row) * width + x + column
                if indices[i] != shown[i] { patch[row * w + column] = indices[i]; shown[i] = indices[i] }
            }
        }
        pending = (Self.block(patch, x: x, y: y, width: w, height: h), delay, true)
    }

    func finish() throws {
        try flush()
        try file.write(contentsOf: Data([0x3B]))
        bytesWritten += 1
        try file.close()
    }

    func cancel() { try? file.close() }

    /// O cabeçalho: o tamanho, a paleta de 256 entradas (as que faltam, pretas) e, repetindo, o bloco de laço.
    private func header() -> [UInt8] {
        var bytes = Array("GIF89a".utf8) + Self.word(width) + Self.word(height) + [0xF7, 0, 0]  // paleta global de 256 cores
        bytes += palette.colors + [UInt8](repeating: 0, count: 768 - palette.colors.count)
        // Sem este bloco o GIF toca uma vez; com ele, para sempre (0 = sem fim).
        if loops { bytes += [0x21, 0xFF, 0x0B] + Array("NETSCAPE2.0".utf8) + [3, 1, 0, 0, 0] }
        return bytes
    }

    /// Grava o quadro que esperava, com o tempo que ele juntou. Descarte 1: o quadro fica, e o próximo retângulo entra por cima.
    private func flush() throws {
        guard let frame = pending else { return }
        pending = nil
        var delay = frame.delay
        while delay > 0 {  // o GIF guarda até 655,35 s por quadro: um tempo maior vira mais de um quadro igual
            let part = min(delay, 0xFFFF)
            // 0x04: descarte 1; o bit 1 liga o índice transparente.
            let control: [UInt8] = [0x21, 0xF9, 4, frame.transparent ? 0x05 : 0x04] + Self.word(part) + [Self.transparent, 0]
            try file.write(contentsOf: Data(control + frame.bytes))
            bytesWritten += control.count + frame.bytes.count
            delay -= part
        }
    }

    /// O descritor de imagem (sem paleta própria: vale a do cabeçalho) e os índices comprimidos.
    private static func block(_ indices: [UInt8], x: Int, y: Int, width: Int, height: Int) -> [UInt8] {
        [0x2C] + word(x) + word(y) + word(width) + word(height) + [0] + lzw(indices)
    }

    /// Os índices em LZW de 8 bits, como o GIF pede, na ordem do giflib: códigos de 9 a 12 bits, um bit a mais logo depois
    /// de escrever um código quando o próximo a criar chega a 2^bits (o leitor cria cada código um passo atrás), e o
    /// dicionário recomeça antes do código 4095; em blocos de até 255 bytes.
    static func lzw(_ indices: [UInt8]) -> [UInt8] {
        let clear = 256, end = 257
        var table: [Int: Int] = [:]  // (código do prefixo << 8 | próximo índice) → código
        var next = 258, size = 9
        var out: [UInt8] = [], buffer = 0, bits = 0
        func emit(_ code: Int) {
            buffer |= code << bits
            bits += size
            while bits >= 8 { out.append(UInt8(buffer & 0xFF)); buffer >>= 8; bits -= 8 }
            if next >= 1 << size, size < 12 { size += 1 }
        }
        emit(clear)
        var prefix = -1
        for index in indices {
            let value = Int(index)
            guard prefix >= 0 else { prefix = value; continue }
            if let code = table[prefix << 8 | value] { prefix = code; continue }
            emit(prefix)
            if next >= 4095 {  // cheio: o leitor recomeça junto com a gente
                emit(clear)
                table.removeAll(keepingCapacity: true)
                (next, size) = (258, 9)
            } else {
                table[prefix << 8 | value] = next
                next += 1
            }
            prefix = value
        }
        if prefix >= 0 { emit(prefix) }
        emit(end)
        if bits > 0 { out.append(UInt8(buffer & 0xFF)) }
        var blocks: [UInt8] = [8]  // o tamanho mínimo do código: índices de 8 bits
        for start in stride(from: 0, to: out.count, by: 255) {
            let chunk = out[start..<min(start + 255, out.count)]
            blocks.append(UInt8(chunk.count))
            blocks += chunk
        }
        return blocks + [0]
    }

    /// O retângulo onde os índices de `a` diferem dos de `b` (um por pixel); nil se nada mudou.
    static func changed(_ a: [UInt8], from b: [UInt8], width: Int, height: Int) -> CGRect? {
        var minX = width, minY = height, maxX = -1, maxY = -1
        a.withUnsafeBufferPointer { a in
            b.withUnsafeBufferPointer { b in
                for y in 0..<height {
                    let row = y * width
                    if memcmp(a.baseAddress! + row, b.baseAddress! + row, width) == 0 { continue }
                    for x in 0..<width where a[row + x] != b[row + x] {
                        (minX, maxX, minY, maxY) = (min(minX, x), max(maxX, x), min(minY, y), max(maxY, y))
                    }
                }
            }
        }
        return maxX < 0 ? nil : CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    private static func word(_ value: Int) -> [UInt8] { [UInt8(value & 0xFF), UInt8(value >> 8 & 0xFF)] }

    /// Os pixels em RGBA sRGB, a primeira linha em cima.
    private static func rgba(_ image: CGImage) throws -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                                          bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard drawn else { throw FocaError.message(String(localized: "Não foi possível ler um quadro do GIF.")) }
        return pixels
    }
}
