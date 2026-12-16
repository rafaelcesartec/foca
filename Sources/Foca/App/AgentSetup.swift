import Foundation
import Synchronization

/// A skill é um link para o guia do app. A pasta .agents é lida por vários clientes.
enum AgentSetup {
    enum Scope: String, CaseIterable {
        case everywhere, recordings, off
    }

    private static let installation = Mutex(())

    static var stored: Scope {
        UserDefaults.standard.string(forKey: SettingsKey.agentSkills).flatMap(Scope.init) ?? Settings.defaultAgentSkills
    }

    static var installsSkills: Bool { Bundle.main.bundleIdentifier == "app.foca.Foca" }

    /// Só quem já usava o Foca mantém a instalação automática antiga. Compartilhar com outros agentes é uma escolha nova.
    static func migrate(defaults: UserDefaults, home: URL) {
        guard defaults.object(forKey: SettingsKey.agentSetupComplete) == nil else { return }
        let existing = defaults.object(forKey: SettingsKey.cameraOn) != nil || defaults.object(forKey: SettingsKey.agentSkills) != nil
        defaults.set(existing, forKey: SettingsKey.agentSetupComplete)
        guard existing else { return }
        for (key, folder) in [(SettingsKey.claudeSkill, ".claude"), (SettingsKey.codexSkill, ".codex")] {
            defaults.set(FileManager.default.fileExists(atPath: home.appending(path: folder).path), forKey: key)
        }
    }

    /// O Foca Dev só instala foca-dev. Quem roda fora do app, inclusive os testes, não altera os agentes.
    @discardableResult
    static func apply(previousFolder: URL? = nil) -> [URL] {
        installation.withLock { _ in install(previousFolder: previousFolder) }
    }

    private static func install(previousFolder: URL?) -> [URL] {
        let bundle = Bundle.main
        guard bundle.bundleURL.pathExtension == "app" else { return [] }
        guard let executable = bundle.executableURL,
              let guide = bundle.url(forResource: "comando-foca", withExtension: "md") else { return [bundle.bundleURL] }
        let defaults = UserDefaults.standard
        var destinations: Set<String> = []
        if defaults.bool(forKey: SettingsKey.claudeSkill) { destinations.insert(".claude") }
        if defaults.bool(forKey: SettingsKey.sharedSkill) { destinations.insert(".agents") }
        if defaults.bool(forKey: SettingsKey.codexSkill) { destinations.insert(".codex") }
        return apply(stored, home: FileManager.default.homeDirectoryForCurrentUser, recordings: Library.folder,
                     guide: guide, executable: executable, destinations: installsSkills ? destinations : nil,
                     previousFolder: previousFolder)
    }

    /// Devolve os caminhos que não ficaram como a pessoa pediu, inclusive se já houver um arquivo dela.
    @discardableResult
    static func apply(_ scope: Scope, home: URL, recordings: URL, guide: URL, executable: URL,
                      destinations: Set<String>?, previousFolder: URL? = nil) -> [URL] {
        var failed: [URL] = []
        let command = destinations == nil ? "foca-dev" : "foca"
        let bin = home.appending(path: ".local/bin/\(command)")
        if !link(bin, to: executable, wanted: scope != .off) { failed.append(bin) }
        guard let destinations else { return failed }
        let folders = Set([home, recordings, previousFolder].compactMap { $0?.standardizedFileURL.path })
        for agent in [".claude", ".codex", ".agents"] {
            let skill = "\(agent)/skills/foca/SKILL.md"
            let selected = destinations.contains(agent) && scope != .off
            let target = (scope == .recordings ? recordings : home).appending(path: skill)
            for folder in folders {
                let path = URL(filePath: folder).appending(path: skill)
                if !link(path, to: guide, wanted: selected && path.path == target.standardizedFileURL.path) {
                    failed.append(path)
                }
            }
        }
        return failed
    }

    private static func link(_ path: URL, to target: URL, wanted: Bool) -> Bool {
        let files = FileManager.default
        let current = try? files.destinationOfSymbolicLink(atPath: path.path)
        let skill = path.lastPathComponent == "SKILL.md"
        let ours = current.map {
            $0 == target.path || (skill ? $0.hasSuffix(".app/Contents/Resources/comando-foca.md")
                                       : $0.hasSuffix(".app/Contents/MacOS/Foca"))
        } ?? false
        if current == target.path && wanted { return true }
        if !ours && (current != nil || files.fileExists(atPath: path.path)) { return !wanted }
        do {
            if ours { try files.removeItem(at: path) }
            let folder = path.deletingLastPathComponent()
            if wanted {
                try files.createDirectory(at: folder, withIntermediateDirectories: true)
                try files.createSymbolicLink(at: path, withDestinationURL: target)
                return try files.destinationOfSymbolicLink(atPath: path.path) == target.path
            }
            if ours && skill && (try? files.contentsOfDirectory(atPath: folder.path))?.isEmpty == true {
                try? files.removeItem(at: folder)
            }
            return true
        } catch {
            return false
        }
    }
}
