import Accelerate
import CoreVideo
import Foundation
import jxl

/// JPEG XL animado em sRGB. Só o quadro mais recente espera para saber se é o último.
final class JXLWriter {
    private let encoder: OpaquePointer
    private let settings: OpaquePointer
    private let runner: UnsafeMutableRawPointer?
    private let file: FileHandle
    private let width: Int, height: Int
    private var pixels: [UInt8] = []
    private var ticks: UInt32 = 0
    private var output = [UInt8](repeating: 0, count: 65536)

    static func option(for video: EditedVideo) -> GIFFit.Option {
        let size = video.originalSize
        return GIFFit.Option(shortSide: min(720, Int(min(size.width, size.height))), fps: 15)
    }

    private static var failure: FocaError {
        .message(String(localized: "Não foi possível codificar a animação em JPEG XL."))
    }

    init(to url: URL, size: CGSize, fps: Int, loops: Bool) throws {
        width = Int(size.width)
        height = Int(size.height)
        try Data().write(to: url)
        file = try FileHandle(forWritingTo: url)
        guard let encoder = JxlEncoderCreate(nil) else { throw Self.failure }
        guard let settings = JxlEncoderFrameSettingsCreate(encoder, nil) else {
            JxlEncoderDestroy(encoder)
            throw Self.failure
        }
        self.encoder = encoder
        self.settings = settings
        runner = JxlThreadParallelRunnerCreate(nil, min(4, JxlThreadParallelRunnerDefaultNumWorkerThreads()))
        if let runner {
            try check(JxlEncoderSetParallelRunner(encoder, JxlThreadParallelRunner, runner))
        }
        var info = JxlBasicInfo()
        JxlEncoderInitBasicInfo(&info)
        info.xsize = UInt32(width)
        info.ysize = UInt32(height)
        info.have_animation = 1
        info.animation.tps_numerator = UInt32(fps)
        info.animation.tps_denominator = 1
        info.animation.num_loops = loops ? 0 : 1
        try check(JxlEncoderSetBasicInfo(encoder, &info))
        var color = JxlColorEncoding()
        JxlColorEncodingSetToSRGB(&color, 0)
        try check(JxlEncoderSetColorEncoding(encoder, &color))
        try check(JxlEncoderFrameSettingsSetOption(settings, JXL_ENC_FRAME_SETTING_EFFORT, 3))
        try check(JxlEncoderSetFrameDistance(settings, 1))
    }

    deinit {
        JxlEncoderDestroy(encoder)
        if let runner { JxlThreadParallelRunnerDestroy(runner) }
    }

    private func check(_ status: JxlEncoderStatus) throws {
        guard status == JXL_ENC_SUCCESS else { throw Self.failure }
    }

    func add(_ buffer: CVPixelBuffer) throws {
        guard CVPixelBufferGetWidth(buffer) == width, CVPixelBufferGetHeight(buffer) == height,
              CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA,
              CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { throw Self.failure }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        var source = vImage_Buffer(data: CVPixelBufferGetBaseAddress(buffer), height: vImagePixelCount(height),
                                   width: vImagePixelCount(width), rowBytes: CVPixelBufferGetBytesPerRow(buffer))
        var rgb = [UInt8](repeating: 0, count: width * height * 3)
        try rgb.withUnsafeMutableBytes { bytes in
            var result = vImage_Buffer(data: bytes.baseAddress, height: source.height, width: source.width, rowBytes: width * 3)
            guard vImageConvert_BGRA8888toRGB888(&source, &result, 0) == kvImageNoError else { throw Self.failure }
        }
        if pixels == rgb { ticks += 1; return }
        if ticks > 0 { try flush(last: false) }
        pixels = rgb
        ticks = 1
    }

    func finish() throws {
        guard ticks > 0 else { throw Self.failure }
        try flush(last: true)
        try file.close()
    }

    private func flush(last: Bool) throws {
        var header = JxlFrameHeader()
        JxlEncoderInitFrameHeader(&header)
        header.duration = ticks
        try check(JxlEncoderSetFrameHeader(settings, &header))
        var format = JxlPixelFormat(num_channels: 3, data_type: JXL_TYPE_UINT8, endianness: JXL_NATIVE_ENDIAN, align: 0)
        try check(JxlEncoderAddImageFrame(settings, &format, pixels, pixels.count))
        if last { JxlEncoderCloseInput(encoder) }
        var status = JXL_ENC_NEED_MORE_OUTPUT
        while status == JXL_ENC_NEED_MORE_OUTPUT {
            try Task.checkCancellation()
            var remaining = output.count
            status = output.withUnsafeMutableBufferPointer { bytes in
                var next = bytes.baseAddress
                return JxlEncoderProcessOutput(encoder, &next, &remaining)
            }
            try file.write(contentsOf: output.prefix(output.count - remaining))
        }
        try check(status)
    }
}
