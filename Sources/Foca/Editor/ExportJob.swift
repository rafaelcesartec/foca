import AppKit
import Observation

/// Uma exportação em andamento ou terminada. Mora no `EditorModel` e roda em segundo plano com a janela editável
/// (usa uma cópia do estado de render de quando começou). Fechar a janela ou sair do Foca interrompe a exportação;
/// o arquivo só aparece com o nome escolhido quando ela termina, e um que já existia só é trocado no fim.
@MainActor @Observable
final class ExportJob {
    /// Quantas exportações rodam agora, em qualquer janela: o atualizador não troca o app no meio de uma.
    static private(set) var running = 0 { didSet { NotificationCenter.default.post(name: runningChanged, object: nil) } }
    nonisolated static let runningChanged = Notification.Name("app.foca.exportRunningChanged")
    var progress: Double? {
        didSet { if (oldValue == nil) != (progress == nil) { Self.running += progress == nil ? -1 : 1 } }
    }
    var destination: URL?  // o arquivo desta exportação, do começo até o cartão ser fechado; o nome e o formato saem dele
    @ObservationIgnored var startedAt = Date.now
    var finished: URL?
    var finishedBytes: Int64?  // o peso real do arquivo pronto, lido do disco
    var error: String?
    @ObservationIgnored var task: Task<Void, Never>?

    var isRunning: Bool { progress != nil }

    /// `excerpt`: as edições de um pedaço; vem, a tarefa monta o vídeo dele e exporta só ele (cancelar cancela tudo).
    /// `gif`: o tamanho e o fps que o `GIFFit` já escolheu para o pedaço. `onFinish` roda só quando o vídeo terminou de exportar.
    func start(_ video: EditedVideo, excerpt: Edits? = nil, settings: ExportSettings, gif: GIFFit.Option? = nil, to url: URL, project: Project,
               onFinish: (() -> Void)? = nil) {
        progress = 0
        destination = url
        startedAt = .now
        finished = nil
        finishedBytes = nil
        error = nil
        Usage.exportStarted.post(["format": .name(settings.format)])
        task = Task {
            do {
                var video = video
                if let excerpt { video = try await video.making(excerpt, project: project) }
                video = try await Self.markingStill(video, project: project)
                try await Exporter.export(video, settings: settings, gif: gif, to: url) { value in
                    Task { @MainActor in
                        // Os avisos chegam de qualquer thread e podem chegar fora de ordem.
                        // Só a cada 1%: chega um aviso por quadro exportado, centenas por segundo.
                        if let current = self.progress, value - current >= 0.01 || value >= 1 { self.progress = value }
                    }
                }
                finished = url
                finishedBytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init)
                onFinish?()
                // Só a marca na biblioteca: um library.json ilegível não estraga a exportação que deu certo.
                try? Library.markExported(project)
                Usage.exportFinished.post(["format": .name(settings.format), "seconds": .number(Date.now.timeIntervalSince(startedAt).rounded())])
                Self.announce(failed: false)
            } catch {
                if !Task.isCancelled, !(error is CancellationError) {
                    self.error = error.localizedDescription
                    Usage.exportFailed.post(["format": .name(settings.format)], error: error)
                    Self.announce(failed: true)
                }
            }
            progress = nil
            task = nil
            if finished == nil, self.error == nil { destination = nil }  // cancelada: nada a mostrar
        }
    }

    func cancel() { task?.cancel() }

    /// Fecha o cartão de uma exportação pronta ou com erro.
    func dismiss() {
        destination = nil
        finished = nil
        finishedBytes = nil
        error = nil
    }

    /// O tempo que falta, pelo ritmo até agora; `nil` no começo, quando o ritmo ainda é chute.
    nonisolated static func remaining(progress: Double, elapsed: TimeInterval) -> TimeInterval? {
        guard progress >= 0.05, elapsed >= 2 else { return nil }
        return elapsed * (1 - progress) / progress
    }

    /// Com a câmera automática ligada e nenhum trecho marcado ainda (o editor não terminou de medir a tela parada), mede
    /// agora (ou lê o `still.json`) e devolve o vídeo com os trechos dela. Sem dar para medir (sem eventos de mouse),
    /// exporta como está. Fora da thread principal: lê e decodifica o events.json (pode passar de 1 MB).
    @concurrent private nonisolated static func markingStill(_ video: EditedVideo, project: Project) async throws -> EditedVideo {
        var edits = video.edits
        guard edits.autoCamera, !edits.keep.contains(where: \.still), let info = try? project.loadInfo(), info.hasCamera else { return video }
        do {
            edits.markStill(try await StillScreen.load(project, info: info, events: (try? project.loadEvents()) ?? []))
        } catch is CancellationError {
            throw CancellationError()
        } catch {}
        // Os trechos mudaram: a composição montada vale para os de antes, e só um vídeo novo os pega.
        return edits == video.edits ? video : try await video.making(edits, project: project)
    }

    /// Com o Foca em segundo plano, o ícone do Dock pula uma vez e fica com ✓ (ou !) até a pessoa voltar.
    private static func announce(failed: Bool) {
        guard !NSApp.isActive else { return }
        _ = clearsBadge
        NSApp.dockTile.badgeLabel = failed ? "!" : "✓"
        NSApp.requestUserAttention(.informationalRequest)
    }

    private static let clearsBadge: Void = {
        _ = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { NSApp.dockTile.badgeLabel = nil }
        }
    }()
}
