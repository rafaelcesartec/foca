import SwiftUI

/// Janela de Ajustes (⌘,): preferências que valem para todas as gravações.
struct SettingsView: View {
    let model: AppModel
    @AppStorage(SettingsKey.showsFoca) private var showsFoca = false
    @AppStorage(SettingsKey.showsInDock) private var showsInDock = true
    @AppStorage(SettingsKey.countdown) private var countdown = Settings.defaultCountdown
    @AppStorage(SettingsKey.confirmTrash) private var confirmTrash = true
    @AppStorage(SettingsKey.showsMirror) private var showsMirror = Settings.defaultShowsMirror
    @AppStorage(SettingsKey.appearance) private var appearance = AppAppearance.system
    @AppStorage(SettingsKey.agentSkills) private var agentSkills = Settings.defaultAgentSkills
    @AppStorage(SettingsKey.recordingsFolder) private var recordingsFolder = ""
    @AppStorage(SettingsKey.sharesUsage) private var sharesUsage = false
    @AppStorage(SettingsKey.testChannel) private var earlyUpdates = false
    @State private var opensAtLogin = LoginItem.isOn
    @State private var loginError: String?
    @State private var language = AppLanguage.chosen
    /// O idioma escolhido ao abrir: trocado, o macOS só aplica quando o Foca reabre.
    @State private var languageAtLaunch = AppLanguage.chosen

    private var shortcuts: [(title: LocalizedStringResource, label: String)] {
        [("Atalho para gravar e parar", HotKey.record.label), ("Atalho para pausar e continuar", HotKey.pause.label)]
    }

    var body: some View {
        Form {
            Section {
                Toggle("Abrir o Foca ao iniciar o Mac", isOn: Binding(get: { opensAtLogin }, set: { on in
                    do {
                        try LoginItem.set(on)
                        loginError = nil
                    } catch {
                        loginError = String(localized: "Não foi possível mudar: \(error.localizedDescription)")
                    }
                    opensAtLogin = LoginItem.isOn
                }))
                .clickable()
                Toggle("Mostrar o Foca no Dock", isOn: Binding(get: { showsInDock }, set: { model.setShowsInDock($0) }))
                    .clickable()
                Picker("Idioma", selection: Binding(get: { language }, set: { language = $0; AppLanguage.chosen = $0 })) {
                    Text("Automático (o do Mac)").tag(String?.none)
                    ForEach(AppLanguage.all, id: \.code) { Text(verbatim: $0.name).tag(String?.some($0.code)) }
                }
                .clickable()
                LabeledContent("Aparência") { AppearancePicker(selection: $appearance) }
                    .onChange(of: appearance) { $1.apply() }
                if language != languageAtLaunch {
                    LabeledContent("O idioma muda quando o Foca reabrir.") {
                        Button("Reabrir agora") { Relaunch.now(quiet: false) }
                            .clickable()
                    }
                }
            } header: {
                Text("Geral")
            } footer: {
                (loginError.map { Text($0) } ?? Text("Ao iniciar o Mac, o Foca abre direto na barra de menus, pronto para gravar. Sem o Dock, ele só aparece lá com uma janela aberta; sem janelas, fica no ícone da foca."))
                    .foregroundStyle(loginError == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
            }
            // Mudado nos Ajustes do Sistema com esta janela aberta: o botão acompanha.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                opensAtLogin = LoginItem.isOn
            }
            Section("Gravação") {
                Picker("Contagem regressiva", selection: $countdown) {
                    ForEach(Settings.countdownOptions, id: \.self) { Text($0 == 0 ? "Sem contagem" : "\($0) segundos").tag($0) }
                }
                .clickable()
                Toggle("Mostrar a prévia da câmera ao gravar",
                       isOn: Binding(get: { showsMirror }, set: { model.setShowsMirror($0) }))
                    .clickable()
                    .help("O círculo com a câmera ao vivo, só para você se ver; ele nunca entra no vídeo")
                Toggle("Mostrar as janelas do Foca na gravação",
                       isOn: Binding(get: { showsFoca }, set: { model.setShowsFoca($0) }))
                    .clickable()
                ForEach(shortcuts, id: \.label) { title, label in
                    LabeledContent {
                        Text(label)
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Design.Surface.cardHover, in: Design.shape(Design.Radius.small))
                    } label: { Text(title) }
                }
            }
            Section {
                Picker("Skill do Foca no Claude Code e no Codex", selection: $agentSkills) {
                    Text("Em todas as pastas").tag(AgentSetup.Scope.everywhere)
                    Text("Só na pasta das gravações").tag(AgentSetup.Scope.recordings)
                    Text("Não instalar").tag(AgentSetup.Scope.off)
                }
                .clickable()
                .onChange(of: agentSkills) { AgentSetup.apply($1) }
            } header: {
                Text("Agentes")
            } footer: {
                Text("Com a skill e o comando foca, o Claude Code e o Codex editam as suas gravações no app ou no terminal deles. Ela se atualiza junto com o Foca.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Perguntar antes de mover uma gravação para o Lixo", isOn: $confirmTrash)
                    .clickable()
                LabeledContent("Pasta das gravações") {
                    Text(((recordingsFolder.isEmpty ? Library.standardFolder.path : recordingsFolder) as NSString).abbreviatingWithTildeInPath)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                HStack {
                    Spacer()
                    Button("Alterar…") { Task { await model.chooseRecordingsFolder() } }
                        .clickable()
                    Button("Mostrar no Finder") {
                        try? FileManager.default.createDirectory(at: Library.folder, withIntermediateDirectories: true)
                        NSWorkspace.shared.activateFileViewerSelecting([Library.folder])
                    }
                    .clickable()
                }
            } header: {
                Text("Gravações")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Se você marcou “Não perguntar de novo”, ligue a primeira opção para voltar a confirmar.")
                    Text("Ao trocar a pasta, as gravações vão junto. Para trocar, termine antes a gravação em andamento.")
                }
                .foregroundStyle(.secondary)
            }
            if Updater.isUpdatable {
                Section {
                    Toggle("Receber as novidades antes", isOn: Binding(get: { earlyUpdates }, set: { on in
                        earlyUpdates = on
                        Task { await model.updater.check() }
                    }))
                    .clickable()
                } header: {
                    Text("Atualizações")
                } footer: {
                    Text("Cada versão nova chega assim que sai, uma semana antes de todo mundo, e pode ter defeitos. Ao desligar, você continua na versão que tem até sair uma mais nova para todos.")
                        .foregroundStyle(.secondary)
                }
            }
            if Telemetry.isConfigured {
                Section {
                    Toggle("Compartilhar dados anônimos de uso e de problemas",
                           isOn: Binding(get: { sharesUsage }, set: { Telemetry.setSharesUsage($0) }))
                        .clickable()
                } header: {
                    Text("Privacidade")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Ajuda a encontrar falhas e a saber o que mais se usa. Nunca leva a sua tela, a sua voz, nomes de arquivos nem o que você digita.")
                        Link("Política de privacidade", destination: Telemetry.privacyURL)
                            .clickable()
                    }
                    .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .softScrollEdge()
    }
}
