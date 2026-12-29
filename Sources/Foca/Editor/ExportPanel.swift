import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// O balão do botão Exportar da barra: formato e ajustes, com o resumo e o botão de exportar embaixo.
struct ExportPanel: View {
    let model: EditorModel
    @AppStorage("editor.exportOutput") private var output = Output.video
    @State private var exportsRange = false
    @State private var contentHeight: CGFloat = 0

    /// O que sai de Exportar: o vídeo, o vídeo com o .srt ao lado, ou só o .srt (do idioma em uso).
    enum Output: String { case video, both, captions }

    private var job: ExportJob { model.exportJob }
    private var settings: ExportSettings { model.edits.export }
    private var language: String { model.edits.captions?.language ?? "" }
    private var range: TimeRange? { exportsRange && !isAnimation && model.ranges.count == 1 ? model.range : nil }
    private var duration: Double { range?.duration ?? model.duration }
    private var title: String { range == nil ? model.exportTitle : String(localized: "\(model.exportTitle) (trecho)") }
    private var hasCaptions: Bool { model.edits.captions?.tracks[language]?.isEmpty == false }
    private var isAnimation: Bool { settings.format != .mp4 }
    /// Sem frases no idioma em uso (ou na animação), só há o vídeo para exportar.
    private var what: Output { hasCaptions && !isAnimation ? output : .video }
    private var needsCaptions: Bool { what != .video && range != nil && model.edits.srtCues(language: language, range: range).isEmpty }
    private var ready: Bool { model.video != nil && !model.isRebuilding && (isAnimation || !model.isPreparingVoice) && model.rebuildError == nil }

    var body: some View {
        // O balão tem a altura do conteúdo, medida a cada troca (MP4 ↔ animação): sem a altura dada, ele ficava no tamanho com
        // que abriu. Mais alto que a tela, rola.
        ScrollView { content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 } }
            .softScrollEdge()
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: 340, height: contentHeight > 0 ? min(contentHeight, (NSScreen.main?.visibleFrame.height ?? 800) - 120) : nil)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Design.Space.lg) {
            Text("Exportar").font(.headline)
            VStack(alignment: .leading, spacing: Design.Space.lg) {
                InspectorBlock(title: "Formato") {
                    columns(2) {
                        ExportTile(title: "MP4", icon: "film", selected: !isAnimation) {
                            model.gifWindow = nil
                            choose { $0.format = .mp4 }
                        }
                        ExportTile(title: "GIF", icon: "photo.stack", selected: isAnimation) {
                            if !isAnimation { choose { $0.format = .gif } }
                        }
                    }
                }
                if isAnimation { animationSettings } else {
                    if let marked = model.range, model.ranges.count == 1 {
                        columns(2) {
                            ExportTile(title: "Vídeo inteiro", detail: TimeRange.durationLabel(model.duration), selected: !exportsRange) { exportsRange = false }
                            ExportTile(title: "Intervalo", detail: TimeRange.durationLabel(marked.duration), selected: exportsRange) { exportsRange = true }
                        }
                    }
                    if hasCaptions { files }
                    if what != .captions { videoSettings }
                }
            }
            .disabled(job.isRunning)

            // A barra da animação mostra a duração e a resolução.
            if !isAnimation, what != .captions, !summary.isEmpty {
                Text(summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
            }
            status
            footer
        }
        .padding(Design.Space.xl)
    }

    /// Muda a exportação deste vídeo e a guarda como a do próximo vídeo novo (`StyleBook.lastExport`).
    private func choose(_ change: (inout ExportSettings) -> Void) {
        model.change { change(&$0.export) }
        model.updateStyles { [export = model.edits.export] in $0.lastExport = export }
    }

    private func columns(_ count: Int, @ViewBuilder _ tiles: () -> some View) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Design.Space.sm), count: count), spacing: Design.Space.sm) { tiles() }
    }

    // MARK: Seções

    private var files: some View {
        InspectorBlock(title: "Arquivos") {
            columns(3) {
                ExportTile(title: "Vídeo", selected: what == .video, help: "Só o .mp4") { output = .video }
                ExportTile(title: "Vídeo + .srt", selected: what == .both, help: "O .mp4 e o arquivo de legenda ao lado") { output = .both }
                ExportTile(title: "Só o .srt", selected: what == .captions,
                           help: "O arquivo de legenda em \(Transcriber.name(of: language)), sem o vídeo") { output = .captions }
            }
            Text("A legenda ligada no editor já sai desenhada no vídeo; o .srt é o arquivo à parte.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var videoSettings: some View {
        InspectorBlock(title: "Resolução") {
            resolutionTile(.original)
            columns(2) {
                ForEach(ExportSettings.Resolution.allCases.filter { $0 != .original }, id: \.self) { resolutionTile($0) }
            }
        }
        InspectorBlock(title: "Quadros por segundo") {
            columns(3) {
                ForEach(ExportSettings.fpsChoices, id: \.self) { fps in
                    ExportTile(title: LocalizedStringResource(stringLiteral: "\(fps)"), selected: settings.fps == fps,
                               recommended: fps == ExportSettings.recommendedFPS) { choose { $0.fps = fps } }
                }
            }
        }
        InspectorBlock(title: "Codificação") {
            columns(2) {
                let h264Fits = model.video.map { ExportSettings.h264Fits($0.outputSize(settings)) } ?? true
                if h264Fits {
                    ExportTile(title: "H.264", detail: String(localized: "abre em qualquer lugar"), selected: settings.codec == .h264,
                               recommended: ExportSettings.recommendedCodec == .h264) { choose { $0.codec = .h264 } }
                }
                ExportTile(title: "HEVC", detail: String(localized: "arquivo menor"), selected: settings.codec == .hevc || !h264Fits,
                           recommended: ExportSettings.recommendedCodec == .hevc) { choose { $0.codec = .hevc } }
            }
            InspectorSwitch(title: "Qualidade máxima", isOn: model.binding(\.export.maximumQuality))
                .help("Reduz a compressão e aumenta o tamanho do MP4. Para preservar a nitidez, use a resolução Original.")
        }
    }

    private func resolutionTile(_ resolution: ExportSettings.Resolution) -> some View {
        ExportTile(title: resolution.title, detail: sizeText(settings.with(resolution: resolution)),
                   selected: settings.resolution == resolution, recommended: resolution == ExportSettings.recommendedResolution) {
            choose { $0.resolution = resolution }
        }
    }

    @ViewBuilder
    private var animationSettings: some View {
        InspectorBlock(title: "Codificação") {
            columns(2) {
                ExportTile(title: "GIF", detail: String(localized: "maior compatibilidade"), selected: settings.format == .gif) {
                    choose { $0.format = .gif }
                }
                ExportTile(title: "JXL", detail: String(localized: "Mais qualidade e arquivo menor"), selected: settings.format == .jxl) {
                    choose { $0.format = .jxl }
                }
            }
            Text("Alguns apps mostram só o primeiro quadro do JXL.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if model.ranges.count == 1 { Text("A animação usa o intervalo marcado. Ajuste a duração de 1 a 20 segundos.").font(.caption) }
        InspectorSwitch(title: "Repetir sem parar", isOn: Binding(get: { settings.gif.loops }, set: { loops in choose { $0.gif.loops = loops } }))
        Text(model.edits.captions?.visible == true ? String(localized: "Sem som. A legenda ligada no editor sai desenhada.") : String(localized: "Sem som."))
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    // MARK: Estado e rodapé

    @ViewBuilder
    private var status: some View {
        if model.ranges.count > 1 {
            Text("Marque um único intervalo para exportar uma seleção.").font(.caption)
        } else if needsCaptions {
            Text("O intervalo não tem legendas. Escolha Vídeo para exportar só o MP4.")
                .font(.caption)
        } else if let error = model.rebuildError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .textSelection(.enabled)
        } else if what != .captions, !ready {
            Label("Preparando o vídeo…", systemImage: "hourglass").foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        VStack(spacing: Design.Space.md) {
            if !job.isRunning, !(isAnimation && model.gifWindow != nil) {  // a barra da animação já tem o botão de exportar
                Button(action: chooseFileAndExport) {
                    Label(buttonTitle, systemImage: choosesWindow ? "timeline.selection" : "square.and.arrow.down").frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .prominentButtonStyle(glass: false)
                .clickable()
                .keyboardShortcut(.defaultAction)
                .disabled((isAnimation && model.ranges.count > 1) || needsCaptions || (what != .captions && !ready))
            }
        }
    }

    /// A animação sai de um trecho escolhido na linha do tempo.
    private var choosesWindow: Bool { isAnimation && model.gifWindow == nil }

    private var buttonTitle: LocalizedStringResource {
        if what == .captions { return "Exportar legenda" }
        if choosesWindow { return "Escolher o trecho" }
        if !isAnimation, model.hasRange { return range != nil ? "Exportar intervalo" : "Exportar vídeo inteiro" }
        if job.finished != nil { return "Exportar de novo" }
        return "Exportar vídeo"
    }

    // MARK: Tamanhos

    /// O teto do peso do que sai, em bytes: o arquivo real fica abaixo, quanto mais parada a tela, mais.
    private var estimatedBytes: Double? {
        model.video.map { Exporter.estimatedBytes(settings, size: $0.outputSize(settings), duration: duration) }
    }

    /// "1920 × 1080"; sem o vídeo ainda, nada.
    private func sizeText(_ settings: ExportSettings) -> String? {
        model.video.map { video in
            let size = video.outputSize(settings)
            return "\(Int(size.width)) × \(Int(size.height))"
        }
    }

    /// "1920 × 1080 · 60 fps · 0:17 · até 26 MB"
    private var summary: String {
        guard let size = sizeText(settings) else { return "" }
        let bytes = estimatedBytes ?? 0
        // `.file`: MB até 1000, depois GB ("até 2,9 GB" em vez de "2.935 MB").
        return String(localized: "\(size) · \(settings.fps) fps · \(TimeRange.durationLabel(duration)) · até \(Int64(bytes).formatted(.byteCount(style: .file)))")
    }

    // MARK: Exportar

    // O painel de salvar pode fechar o balão ao abrir: o que vale depois dele é lido antes.
    private func chooseFileAndExport() {
        if what == .captions { return exportCaptions() }
        if isAnimation {
            model.startGIFWindow()
            model.exporting = false
            return
        }
        guard let video = model.video else { return }
        let model = self.model, job = self.job, settings = self.settings, language = self.language
        let range = self.range
        let cues = what == .both ? model.edits.srtCues(language: language, range: range) : []
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.nameFieldStringValue = "\(title).\(settings.format.rawValue)"
        guard Usage.modal(panel.runModal) == .OK, let url = panel.url else { return }
        model.updateStyles { $0.lastExport = settings }  // a usada para exportar, mesmo vinda de um estilo aplicado
        // A legenda é gravada depois que o vídeo termina (uma exportação cancelada não deixa .srt solto).
        job.start(video, range: range, settings: settings, to: url, project: model.project, findingFace: { model.findingFace }) {
            guard !cues.isEmpty else { return }
            let file = url.deletingPathExtension().appendingPathExtension(language).appendingPathExtension("srt")
            do { try SRT.format(cues).write(to: file, atomically: true, encoding: .utf8) } catch {
                model.report(String(localized: "O vídeo foi exportado, mas não foi possível salvar a legenda: \(error.localizedDescription)"))
            }
        }
        model.exporting = false  // a exportação segue em segundo plano; o andamento fica no cartão do canto da janela
    }

    private func exportCaptions() {
        let model = self.model, language = self.language
        let cues = model.edits.srtCues(language: language, range: range)
        let panel = NSSavePanel()
        panel.allowedContentTypes = UTType(filenameExtension: "srt").map { [$0] } ?? []
        panel.nameFieldStringValue = "\(title).\(language).srt"
        guard Usage.modal(panel.runModal) == .OK, let url = panel.url else { return }
        do {
            try SRT.format(cues).write(to: url, atomically: true, encoding: .utf8)
            model.exporting = false
        } catch {
            model.report(String(localized: "Não foi possível salvar a legenda: \(error.localizedDescription)"))
        }
    }
}

extension ExportSettings.Resolution {
    var title: LocalizedStringResource {
        switch self {
        case .original: "Original"
        case .p720: "HD"
        case .p1080: "Full HD"
        case .p1440: "Quad HD"
        case .p2160: "4K"
        }
    }
}

private extension ExportSettings {
    func with(resolution: Resolution) -> ExportSettings {
        var copy = self
        (copy.format, copy.resolution) = (.mp4, resolution)
        return copy
    }
}

/// A dica da casa só quando há explicação a mais.
private struct HelpIfAny: ViewModifier {
    let help: LocalizedStringResource?

    @ViewBuilder func body(content: Content) -> some View {
        if let help { content.tooltip(help) } else { content }
    }
}

/// Um cartão de escolha do balão, no jeito das abas da Cena: o escolhido vira destaque.
private struct ExportTile: View {
    let title: LocalizedStringResource
    var detail: String?
    var icon: String?
    let selected: Bool
    /// A escolha que o Foca recomenda no grupo: ganha a estrela, e o porquê no tooltip.
    var recommended = false
    var help: LocalizedStringResource?
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    init(title: LocalizedStringResource, detail: String? = nil, icon: String? = nil, selected: Bool, recommended: Bool = false,
         help: LocalizedStringResource? = nil, action: @escaping () -> Void) {
        (self.title, self.detail, self.icon, self.selected, self.recommended, self.help, self.action) =
            (title, detail, icon, selected, recommended, help, action)
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                HStack(spacing: 5) {
                    if recommended {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9))
                            .accessibilityLabel(Text("Recomendado"))
                    }
                    if let icon { Image(systemName: icon) }
                    Text(title)
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(selected ? Color.accentColor : .primary)
                if let detail {
                    Text(detail)
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Design.Space.sm)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 32)
            .padding(.vertical, 3)
            .background(selected ? AnyShapeStyle(Color.accentColor.opacity(0.15)) : AnyShapeStyle(hovering ? Design.Surface.cardHover : Design.Surface.card),
                        in: Design.shape(12))
            .contentShape(Design.shape(12))
        }
        .buttonStyle(PressScale())
        .onHover { hovering = $0 }
        .clickable()
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .modifier(HelpIfAny(help: help ?? (recommended ? "Recomendado: o melhor equilíbrio entre qualidade e tamanho do arquivo" : nil)))
    }
}
