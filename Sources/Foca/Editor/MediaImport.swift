import AVFoundation

/// Trazer um áudio (música, efeito) para a gravação, igual pelo editor e pelo comando `foca`.
enum MediaImport {
    /// Copia um áudio para `media/`, conferindo que ele tem som. Devolve o nome em `media/` e a duração.
    static func copy(_ url: URL, into project: Project) async throws -> (file: String, length: Double) {
        guard FileManager.default.fileExists(atPath: url.path) else { throw FocaError.message(String(localized: "Arquivo não encontrado: \(url.path)")) }
        let asset = AVURLAsset(url: url)
        guard try await !asset.loadTracks(withMediaType: .audio).isEmpty else {
            throw FocaError.message(String(localized: "\(url.path) não tem áudio."))
        }
        // Importar áudio não deve trazer a imagem de um vídeo sem querer.
        guard try await asset.loadTracks(withMediaType: .video).isEmpty else {
            throw FocaError.message(String(localized: "\(url.lastPathComponent) é um vídeo. Use Importar apresentador."))
        }
        return (try project.addMedia(url), try await asset.load(.duration).seconds)
    }
}

extension EditorModel {
    /// Abre o seletor de arquivo para pôr um áudio em `t` (tempo editado; nil = o cursor), na faixa `lane`
    /// ou, sem faixa, na primeira livre.
    func chooseMedia(_ kind: MediaKind, at t: Double? = nil, lane: Int? = nil) {
        mediaPlacement = (kind, t ?? clock.time, lane)
        importing = kind
    }

    /// `t`/`lane`: onde o áudio entra (arrastado para um ponto); sem eles, o lugar escolhido ao abrir o seletor.
    func importMedia(_ url: URL, at t: Double? = nil, lane: Int? = nil) {
        let placement = t.map { (kind: MediaKind.audio, time: $0, lane: lane) } ?? mediaPlacement ?? (.audio, clock.time, nil)
        mediaPlacement = nil
        let kind = placement.kind
        Task {
            importingMedia = true
            defer { importingMedia = false }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let (file, length) = try await MediaImport.copy(url, into: project)
                dropGesture()
                let video = duration
                let i = change {
                    $0.addMedia(kind, file: file, fileLength: length, at: placement.time, videoDuration: video, lane: placement.lane)
                }
                selection = .media(kind, i)
            } catch {
                problem = String(localized: "Não foi possível importar o áudio: \(error.localizedDescription)")
            }
        }
    }
}
