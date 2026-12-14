/// A janela do GIF na linha do tempo: o trecho do vídeo editado que sai no GIF, em segundos. Funções puras.
enum GIFWindow {
    /// O menor e o maior tamanho da janela.
    static let lengths = 1.0...20.0  // os 350 quadros do X a 15 fps dão 23 s: 20 s cabe e, em 10 MB, é o que um GIF aguenta
    static let startLength = 10.0

    /// Preserva o começo marcado sempre que o tamanho mínimo couber até o fim.
    static func initial(at playhead: Double, duration: Double, range: TimeRange? = nil) -> ClosedRange<Double> {
        let length = min(max(range?.duration ?? startLength, lengths.lowerBound), lengths.upperBound)
        guard duration > length else { return 0...max(0, duration) }
        let start = min(max(0, range?.start ?? playhead), duration - length)
        return start...(start + length)
    }

    /// Anda `delta` sem mudar o tamanho e sem sair do vídeo.
    static func moved(_ range: ClosedRange<Double>, by delta: Double, duration: Double) -> ClosedRange<Double> {
        let length = range.upperBound - range.lowerBound
        let start = min(max(0, range.lowerBound + delta), max(0, duration - length))
        return start...(start + length)
    }

    /// Leva uma ponta (`start`: a de trás) para `t`, com o tamanho entre o mínimo e o máximo e dentro do vídeo.
    static func resized(_ range: ClosedRange<Double>, start: Bool, to t: Double, duration: Double) -> ClosedRange<Double> {
        let shortest = min(lengths.lowerBound, duration)
        if start {
            let lowest = max(0, range.upperBound - lengths.upperBound)
            return min(max(t, lowest), range.upperBound - shortest)...range.upperBound
        }
        let highest = min(duration, range.lowerBound + lengths.upperBound)
        return range.lowerBound...min(max(t, range.lowerBound + shortest), highest)
    }
}
