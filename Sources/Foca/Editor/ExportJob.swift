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

    /// `gif`: o tamanho e o fps que o `GIFFit` já escolheu para o pedaço. `findingFace`: o editor ainda procura o rosto na câmera,
    /// e a exportação espera por ele. `onFinish` roda só quando o vídeo terminou de exportar.
    func start(_ video: EditedVideo, range: TimeRange? = nil, settings: ExportSettings, gif: GIFFit.Option? = nil, to url: URL, project: Project,
               findingFace: @escaping @MainActor () -> Bool = { false }, onFinish: (() -> Void)? = nil) {
        progress = 0
        destination = url
        startedAt = .now
        finished = nil
        finishedBytes = nil
        error = nil
        Usage.exportStarted.post(["format": .name(settings.format)])
        let edits = video.edits  // agora: a pessoa segue editando enquanto a exportação espera
        task = Task {
            do {
                // Perguntando, e não esperando a tarefa do editor: assim cancelar a exportação vale na hora.
                while findingFace() { try await Task.sleep(for: .milliseconds(200)) }
                let video = try await Self.prepared(video, edits: edits, project: project)
                try await Exporter.export(video, range: range, settings: settings, gif: gif, to: url) { value in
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

    /// O vídeo a exportar, com `edits` (as de quando a pessoa mandou), o rosto da câmera e a câmera automática nos trechos: logo
    /// depois de abrir, o editor pode não ter terminado de medir. Mede agora (ou lê o `faces.json` e o `still.json`); sem dar
    /// para medir, exporta como está. Fora da thread principal: lê e decodifica o events.json (pode passar de 1 MB).
    @concurrent nonisolated static func prepared(_ video: EditedVideo, edits: Edits, project: Project) async throws -> EditedVideo {
        var edits = edits, face: FacePath?
        if let info = try? project.loadInfo(), info.hasCamera {
            if edits.camera.followFace, video.state.current.face == nil, let track = await FaceDetector.load(project) {
                face = FacePath(track, duration: info.duration)
            }
            if edits.autoCamera, !edits.keep.contains(where: \.still) {
                do {
                    edits.markStill(try await StillScreen.load(project, info: info, events: (try? project.loadEvents()) ?? []))
                } catch is CancellationError {
                    throw CancellationError()
                } catch {}
            }
        }
        // Um vídeo novo, e não o do editor: os trechos podem ter mudado, e a composição montada vale para os de antes.
        return face == nil && edits == video.edits ? video : try await video.making(edits, project: project, face: face)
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
