import SwiftUI

struct AgentSetupView: View {
    @AppStorage(SettingsKey.agentSkills) private var scope = Settings.defaultAgentSkills
    @AppStorage(SettingsKey.claudeSkill) private var claude = false
    @AppStorage(SettingsKey.sharedSkill) private var shared = false
    @AppStorage(SettingsKey.codexSkill) private var legacyCodex = false
    @AppStorage(SettingsKey.recordingsFolder) private var folder = ""
    @State private var failed: [URL] = []

    var body: some View {
        Section {
            if AgentSetup.installsSkills {
                Picker("Skill do Foca", selection: $scope) {
                    Text("Em todas as pastas").tag(AgentSetup.Scope.everywhere)
                    Text("Só na pasta das gravações").tag(AgentSetup.Scope.recordings)
                    Text("Não instalar").tag(AgentSetup.Scope.off)
                }
                .clickable()
                if scope != .off {
                    Toggle(isOn: $claude) { Text(verbatim: "Claude Code") }.clickable()
                    if legacyCodex {
                        Toggle(isOn: $legacyCodex) { Text(verbatim: "Codex (.codex)") }.clickable()
                    }
                    Toggle(isOn: $shared) {
                        Text(verbatim: "Codex, Antigravity, Grok Build")
                        Text("A pasta .agents é compartilhada com outros agentes compatíveis.")
                    }
                    .clickable()
                }
            } else {
                Toggle("Instalar o comando foca-dev", isOn: Binding(
                    get: { scope != .off }, set: { scope = $0 ? .everywhere : .off }
                ))
                .clickable()
            }
        } header: {
            Text("Agentes")
        } footer: {
            VStack(alignment: .leading, spacing: Design.Space.sm) {
                if !failed.isEmpty {
                    Text("Confira se já existe um arquivo ou se falta permissão para alterar estes caminhos.")
                    ForEach(failed, id: \.self) { path in
                        Text(verbatim: (path.path as NSString).abbreviatingWithTildeInPath)
                            .font(.caption.monospaced()).textSelection(.enabled).cursor(.iBeam)
                    }
                    Button("Tentar de novo") { apply() }.clickable()
                } else if !AgentSetup.installsSkills {
                    Text("O Foca Dev deixa as skills a cargo do Foca instalado.")
                } else if scope != .off && (claude || shared || legacyCodex) {
                    Text("Skill instalada. Abra uma nova conversa no agente e peça “Use o Foca para listar minhas gravações”.")
                    if scope == .recordings {
                        Text(verbatim: (Library.folder.path as NSString).abbreviatingWithTildeInPath)
                            .textSelection(.enabled).cursor(.iBeam)
                    }
                } else {
                    Text("A skill ensina sua IA a editar e exportar vídeos com o comando foca.")
                }
            }
            .foregroundStyle(.secondary)
        }
        .onAppear { apply() }
        .onChange(of: scope) { apply() }
        .onChange(of: claude) { apply() }
        .onChange(of: shared) { apply() }
        .onChange(of: legacyCodex) { apply() }
        .onChange(of: folder) { apply() }
    }

    private func apply() {
        failed = AgentSetup.apply()
        // O link antigo só sai depois de instalar o compartilhado com sucesso.
        if shared && legacyCodex && scope != .off && failed.isEmpty { legacyCodex = false }
    }
}

struct AgentWelcomeView: View {
    @AppStorage(SettingsKey.agentSetupComplete) private var complete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Design.Space.sm) {
                Label("Use o Foca com a sua IA", systemImage: "wand.and.stars")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                if AgentSetup.installsSkills {
                    Text("Escolha os agentes ou continue sem instalar a skill. Você pode mudar isso nos Ajustes.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding([.horizontal, .top], Design.Space.xl)
            Form { AgentSetupView() }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .softScrollEdge()
            HStack {
                Spacer()
                Button("Continuar") { complete = true }
                    .prominentButtonStyle().controlSize(.large).clickable()
                    .keyboardShortcut(.defaultAction)
            }
            .padding(Design.Space.xl)
        }
        .frame(maxHeight: 410)
    }
}
