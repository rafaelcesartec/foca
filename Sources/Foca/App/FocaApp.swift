import os
import SwiftUI


struct FocaApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    // Uma instância para o app inteiro; as views a recebem por parâmetro.
    private var model: AppModel { delegate.model }

    var body: some Scene {
        // Uma janela só: a página Início ou, dentro dela, o projeto aberto (`AppModel.openProject`).
        Window("Foca", id: "main") {
            ProjectWindow(model: model)
        }
        .defaultSize(width: 1200, height: 760)
        // Barra de título fina: o título e os botões numa linha só, mais baixa.
        .windowToolbarStyle(.unifiedCompact)
        .commands {
            LibraryCommands(model: model)
            EditorCommands()
        }

        Window("Permissões", id: "permissions") {
            PermissionsView()
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
    }
}

/// Sair sem perder uma gravação em andamento, e abrir sem janela quando o Mac inicia a sessão.
final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor let model = AppModel()
    @MainActor
    func applicationWillFinishLaunching(_ notification: Notification) { AppAppearance.applyStored() }

    @MainActor
    func applicationDidFinishLaunching(_ notification: Notification) {
        PopoverTyping.install()
        // Aberto sozinho ao iniciar o Mac (ou reaberto para ficar leve): a janela que o SwiftUI abre no começo fecha, e o Foca fica no ícone. O
        // evento de abertura só chega depois do `willFinishLaunching`: é aqui que ele pode ser lido.
        let quiet = LoginItem.launchedAtLogin || CommandLine.arguments.contains(Relaunch.argument)
        Telemetry.launch(quiet: quiet)
        Task.detached(priority: .utility) {
            do { try StyleBook.keepBackgrounds() }
            catch { Logger(subsystem: "app.foca.Foca", category: "app").error("Fundos dos estilos: \(error.localizedDescription, privacy: .public)") }
        }
        guard quiet else { return }
        Task { @MainActor in
            for window in NSApp.windows where window.isVisible && window.canBecomeMain { window.close() }
        }
    }

    @MainActor
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let quit = AppModel.quit(recording: model.session.state != .idle, exporting: ExportJob.running > 0, movingFolder: model.movingFolder)
        if quit.asks, !Dialogs.confirmInterruptExport() { return .terminateCancel }
        guard quit.waits else { return .terminateNow }
        Task {
            await model.finishBeforeQuit()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

