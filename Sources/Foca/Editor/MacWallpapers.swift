import AppKit
import ImageIO

/// Papéis de parede do macOS em resolução cheia, para usar como fundo do vídeo: o atual de cada tela e os que
/// vêm com o sistema ou já foram baixados nos Ajustes. Os que só têm miniatura ficam de fora (borrariam).
enum MacWallpapers {
    static let systemFolder = URL(filePath: "/System/Library/Desktop Pictures")
    static var downloadedFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support/com.apple.mobileAssetDesktop")
    }

    /// O atual de cada tela primeiro, depois os do sistema e os baixados, sem repetir.
    @MainActor
    static func all() -> [URL] {
        let current = NSScreen.screens.compactMap { NSWorkspace.shared.desktopImageURL(for: $0) }.compactMap(fullResolution)
        let files = [systemFolder, downloadedFolder].flatMap { folder in
            ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
                .filter { ["heic", "jpg", "jpeg", "png"].contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
        }
        var seen = Set<String>()
        return (current + files).filter { seen.insert($0.standardizedFileURL.path).inserted }
    }

    /// O papel de parede da tela principal em resolução cheia: o fundo das gravações novas. nil quando o macOS ainda não
    /// baixou a versão cheia (aí fica o degradê do Foca).
    // shortcut: a tela principal, não a gravada; guardar a tela no recording.json se alguém usar papéis diferentes por tela.
    @MainActor
    static func current() -> URL? {
        NSScreen.screens.first.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }.flatMap(fullResolution)
    }

    /// O papel de parede como estava na tela durante a gravação (o dinâmico de noite, por exemplo); sem a foto, o de agora.
    @MainActor
    static func current(for project: Project) -> URL? {
        FileManager.default.fileExists(atPath: project.desktopURL.path) ? project.desktopURL : current()
    }

    /// `.madesktop` só aponta para um papel de parede que o macOS baixa; sem ele baixado, não há versão cheia.
    static func fullResolution(_ url: URL) -> URL? {
        guard url.pathExtension == "madesktop" else { return FileManager.default.fileExists(atPath: url.path) ? url : nil }
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let id = plist["mobileAssetID"] as? String
        else { return nil }
        let file = downloadedFolder.appending(path: "\(id).heic")
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    /// Para o inspetor abrir na aba Mac quando o fundo é um papel de parede do sistema ou a foto dele na gravação.
    static func isWallpaper(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        return path.hasPrefix(systemFolder.path) || path.hasPrefix(downloadedFolder.path) || url.lastPathComponent == Project.desktopFileName
    }

    /// Miniatura pequena: o arquivo cheio tem 6016 px e decodificá-lo inteiro só para a grade travaria.
    @concurrent
    static func thumbnail(_ url: URL, index: Int = 0) async -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, index, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 240,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ] as CFDictionary)
    }
}
