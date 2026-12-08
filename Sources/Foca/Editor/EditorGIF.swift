import AppKit
import UniformTypeIdentifiers

/// O modo de exportar um GIF: a pessoa escolhe o trecho numa janela da linha do tempo (`gifWindow`).
extension EditorModel {
    /// Entra no modo: a janela nasce na agulha (ou, em `reopening`, onde estava), que vai ao começo dela, e toca em repetição.
    func startGIFWindow(reopening previous: ClosedRange<Double>? = nil) {
        let window = previous.flatMap { $0.upperBound <= duration ? $0 : nil } ?? GIFWindow.initial(at: clock.time, duration: duration)
        gifWindow = window
        seek(to: window.lowerBound)
        if player.rate == 0 { togglePlay() }
        fitGIF()
    }

    /// Soltou a janela: a agulha que ficou fora dela volta ao começo, e o GIF dela é calculado.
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
        guard let window = gifWindow, let video else { return }
        gifFitTask = Task {
            do {
                try await Task.sleep(for: .milliseconds(300))
                gifFit = (window, try await GIFFit.choose(video, from: window.lowerBound, to: window.upperBound))
            } catch is CancellationError {
            } catch {
                report(String(localized: "Não foi possível calcular o GIF: \(error.localizedDescription)"))
            }
        }
    }

    /// O nome sugerido ao salvar: a data padrão tem ":" e o título digitado pode ter "/", que o painel de salvar troca.
    var exportTitle: String {
        project.displayTitle(info: info).replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
    }

    /// Exporta o trecho da janela como GIF, com o tamanho e o fps calculados: pergunta onde salvar, começa em segundo plano
    /// e sai do modo.
    func exportGIFWindow() {
        guard let window = gifWindow, let video, let choice = gifChoice, !exportJob.isRunning else { return }
        let excerpt: Edits
        do { excerpt = try edits.excerpt(fromEdited: window.lowerBound, to: window.upperBound) } catch {
            return report(error.localizedDescription)
        }
        var settings = edits.export
        settings.format = .gif
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.gif]
        panel.nameFieldStringValue = String(localized: "\(exportTitle) (trecho).gif")
        guard Usage.modal(panel.runModal) == .OK, let url = panel.url else { return }
        exportJob.start(video, excerpt: excerpt, settings: settings, gif: choice.option, to: url, project: project)
        gifExported = window
        gifWindow = nil
        exporting = false
    }
}
