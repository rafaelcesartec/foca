import Foundation

/// O Foca nos agentes da pessoa (Claude Code, Codex): a skill do comando `foca` e o comando no terminal, para ela editar
/// também fora do chat do Foca, no app ou no terminal do agente. São links para o app: uma versão nova, ou o app movido
/// de lugar, se refaz ao abrir. O que é da pessoa (uma skill ou um `foca` que não são links para o Foca) não muda.
enum AgentSetup {
    enum Scope: String, CaseIterable {
        case everywhere  // em qualquer pasta
        case recordings  // só abrindo o agente na pasta das gravações (Filmes/Foca ou a que a pessoa escolheu)
        case off
    }

    static var stored: Scope {
        UserDefaults.standard.string(forKey: SettingsKey.agentSkills).flatMap(Scope.init) ?? Settings.defaultAgentSkills
    }

    /// Aplica a escolha com o app de verdade; rodando nos testes, não mexe nos agentes desta máquina.
    static func apply(_ scope: Scope = stored, bundle: Bundle = .main) {
        guard bundle.bundleURL.pathExtension == "app", let executable = bundle.executableURL,
              let guide = bundle.url(forResource: "comando-foca", withExtension: "md") else { return }
        // A Aurora só põe o `foca-aurora` no terminal: o `foca` e a skill dos agentes são do Foca instalado.
        let dev = bundle.bundleIdentifier != "app.foca.Foca"
        apply(scope, home: FileManager.default.homeDirectoryForCurrentUser, recordings: Library.folder, guide: guide,
              executable: executable, command: dev ? "foca-aurora" : "foca", skills: !dev)
    }

    static func apply(_ scope: Scope, home: URL, recordings: URL, guide: URL, executable: URL, command: String = "foca", skills: Bool = true) {
        // Só para o agente que existe neste Mac: criar ~/.codex para quem não usa o Codex seria lixo.
        for agent in [".claude", ".codex"] where skills && FileManager.default.fileExists(atPath: home.appending(path: agent).path) {
            let skill = "\(agent)/skills/foca/SKILL.md"
            link(home.appending(path: skill), to: guide, wanted: scope == .everywhere)
            link(recordings.appending(path: skill), to: guide, wanted: scope == .recordings)
        }
        // ~/.local/bin é onde o Claude Code se instala: costuma estar no PATH de quem usa um agente.
        link(home.appending(path: ".local/bin/\(command)"), to: executable, wanted: scope != .off)
    }

    /// Põe ou tira o link `path` → `target`. Um link que aponta para outro Foca (outra cópia do app, o `make cli`) é
    /// nosso e é trocado; qualquer outra coisa nesse lugar fica.
    private static func link(_ path: URL, to target: URL, wanted: Bool) {
        let files = FileManager.default
        let current = try? files.destinationOfSymbolicLink(atPath: path.path)
        let ours = current.map { $0.hasSuffix("/comando-foca.md") || $0.hasSuffix("/MacOS/Foca") } ?? false
        guard ours || (current == nil && !files.fileExists(atPath: path.path)) else { return }
        if wanted {
            guard current != target.path else { return }
            try? files.removeItem(at: path)
            try? files.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? files.createSymbolicLink(at: path, withDestinationURL: target)
        } else if ours {
            try? files.removeItem(at: path)
            // A pasta da skill (skills/foca) fica vazia sem o link; a ~/.local/bin, não se apaga.
            let folder = path.deletingLastPathComponent()
            if path.lastPathComponent == "SKILL.md", (try? files.contentsOfDirectory(atPath: folder.path))?.isEmpty == true {
                try? files.removeItem(at: folder)
            }
        }
    }
}
