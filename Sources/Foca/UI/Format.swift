import Foundation

// Textos formatados que mais de uma janela mostra.

enum Format {
    /// `m:ss`, ou `h:mm:ss` a partir de uma hora.
    static func elapsed(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }
}
