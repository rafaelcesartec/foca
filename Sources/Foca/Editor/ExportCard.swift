import AppKit
import SwiftUI

/// O cartão de notificação da exportação, no canto de cima à direita da janela do editor: o andamento com cancelar;
/// pronta, o arquivo com Abrir, Finder e Copiar; com erro, o motivo e Tentar de novo. Fica até a pessoa fechar ou
/// começar outra exportação.
struct ExportCard: View {
    let model: EditorModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var job: ExportJob { model.exportJob }
    private var isAnimation: Bool { job.destination?.pathExtension.lowercased() != "mp4" }

    var body: some View {
        Group {
            if let url = job.destination {
                card(url)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)))
            }
        }
        .animation(Design.smooth(reduceMotion), value: job.destination)
    }

    private func card(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: Design.Space.md) {
            HStack(alignment: .top, spacing: Design.Space.md) {
                icon
                    .font(.title3)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    (job.error == nil ? Text(verbatim: url.lastPathComponent) : Text("Não foi possível exportar"))
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    detail
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
                Button(job.isRunning ? LocalizedStringResource("Cancelar exportação") : "Fechar", systemImage: "xmark") {
                    if job.isRunning { job.cancel() } else { job.dismiss() }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .clickable()
                .tooltip(job.isRunning ? "Cancelar exportação" : "Fechar")
            }
            if let progress = job.progress {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(Color.accentColor)
            } else if job.finished != nil {
                HStack(spacing: Design.Space.sm) {
                    pill("Abrir") { NSWorkspace.shared.open(url) }
                    pill("Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    pill("Copiar") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(url.path, forType: .string)
                    }
                    .tooltip("Copiar o caminho do arquivo")
                }
            } else if job.error != nil {
                pill("Tentar de novo") {
                    job.dismiss()
                    if url.pathExtension.lowercased() == model.edits.export.format.rawValue, model.edits.export.format != .mp4 {
                        model.startGIFWindow(reopening: model.gifExported)
                    } else { model.exporting = true }
                }
            }
        }
        .padding(Design.Space.lg)
        .frame(width: 320)
        .glassBackground(in: Design.shape(Design.Radius.panel))
        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        .padding(.top, Design.Space.md)
        .padding(.trailing, 20)  // a folga do botão Exportar até a borda da janela
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var icon: some View {
        if job.error != nil {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
        } else if job.finished != nil {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        } else {
            Image(systemName: isAnimation ? "photo.stack" : "film").foregroundStyle(Color.accentColor)
        }
    }

    @ViewBuilder private var detail: some View {
        if let progress = job.progress {
            let percent = progress.formatted(.percent.precision(.fractionLength(0)))
            if let left = ExportJob.remaining(progress: progress, elapsed: Date.now.timeIntervalSince(job.startedAt)), left >= 1 {
                let remaining = left < 60 ? String(localized: "\(Int(left.rounded())) s") : String(localized: "\(Int((left / 60).rounded())) min")
                Text("\(percent) · cerca de \(remaining)")
            } else {
                Text(percent)
            }
        } else if job.finished != nil {
            Text(job.finishedBytes.map { String(localized: "Exportado · \($0.formatted(.byteCount(style: .file)))") } ?? String(localized: "Exportado"))
        } else if let error = job.error {
            Text(error).lineLimit(4).textSelection(.enabled)
        }
    }

    /// Pílula de borda fina; as da fileira têm a mesma largura.
    private func pill(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.4), lineWidth: 0.5))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .clickable()
    }
}
