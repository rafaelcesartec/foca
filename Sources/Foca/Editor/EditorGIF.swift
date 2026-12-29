import AppKit
import UniformTypeIdentifiers

/// O modo de exportar uma animação: a pessoa escolhe o trecho numa janela da linha do tempo (`gifWindow`).
extension EditorModel {
    /// Uma nova exportação aproveita a marcação. Tentar de novo recupera a janela que falhou.
    func startGIFWindow(reopening previous: ClosedRange<Double>? = nil) {
        rangeTool = false
        let retry = previous.flatMap { $0.upperBound <= duration ? $0 : nil }
        let window = retry ?? GIFWindow.initial(at: clock.time, duration: duration, range: range)
        if retry == nil, let range, !GIFWindow.lengths.contains(range.duration), duration >= GIFWindow.lengths.lowerBound {
            report(String(localized: "Ajustamos o intervalo porque a animação precisa ter de 1 a 20 segundos."))
        }
        pickingFocus = false
        gifWindow = window
        seek(to: window.lowerBound)
        if player.rate == 0 { togglePlay() }
        fitGIF()
    }

    /// Soltou a janela: a agulha que ficou fora dela volta ao começo, e o peso do GIF é recalculado.
    func endGIFDrag() {
        if let window = gifWindow, !window.contains(clock.time) { seek(to: window.lowerBound) }
        fitGIF()
    }

    /// O GIF da janela de agora, se já foi calculado; nil enquanto calcula.
    var gifChoice: GIFFit.Choice? { gifFit.flatMap { $0.window == gifWindow ? $0.choice : nil } }

    /// Calcula em segundo plano o tamanho, o fps e o peso do GIF da janela. A espera curta junta uma rajada de mudanças
    /// (soltar o arrasto, uma edição) num cálculo só.
    func fitGIF() {
        gifFitTask?.cancel()
        gifFit = nil
        guard edits.export.format == .gif, let window = gifWindow, let video else { return }
        gifFitTask = Task {
            do {
                try await Task.sleep(for: .milliseconds(300))
                let choice = try await GIFFit.choose(video, from: window.lowerBound, to: window.upperBound)
                try Task.checkCancellation()
                gifFit = (window, choice)
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                report(String(localized: "Não foi possível calcular o GIF: \(error.localizedDescription)"))
            }
        }
    }

    /// O nome sugerido ao salvar: a data padrão tem ":" e o título digitado pode ter "/", que o painel de salvar troca.
    var exportTitle: String {
        project.displayTitle(info: info).replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
    }

    var animationOption: GIFFit.Option? {
        if edits.export.format == .jxl { return video.map(JXLWriter.option) }
        return gifChoice?.option
    }

    /// O painel e o codificador usam o mesmo formato, mesmo que os ajustes mudem enquanto se salva.
    func exportAnimationWindow() {
        let settings = edits.export
        guard let window = gifWindow, let video, let option = animationOption, !exportJob.isRunning,
              settings.format != .mp4 else { return }
        let panel = NSSavePanel()
        let ext = settings.format.rawValue
        guard let type = UTType(filenameExtension: ext) else {
            return report(String(localized: "Não foi possível codificar a animação em JPEG XL."))
        }
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = String(localized: "\(exportTitle) (trecho)") + "." + ext
        guard Usage.modal(panel.runModal) == .OK, let url = panel.url else { return }
        exportJob.start(video, range: TimeRange(start: window.lowerBound, end: window.upperBound), settings: settings, gif: option, to: url, project: project,
                        findingFace: { [weak self] in self?.findingFace == true })
        gifExported = window
        gifWindow = nil
        exporting = false
    }
}
