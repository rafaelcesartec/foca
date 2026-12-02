import Foundation

/// Onde o rosto estava na câmera ao longo da gravação, alguns pontos por segundo: o centro dele no quadro da câmera
/// (0...1, origem em cima). Sem rosto num instante, não há ponto ali. Gerado de `camera.mov` e guardado em `faces.json`.
struct FaceTrack: Codable, Equatable, Sendable {
    struct Point: Codable, Equatable, Sendable {
        var t: Double  // segundos da gravação
        var x: Double
        var y: Double
    }

    var points: [Point]
}
