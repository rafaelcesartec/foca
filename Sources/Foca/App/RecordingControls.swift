import SwiftUI

struct RecordingControls: View {
    let model: AppModel
    let dismiss: () -> Void
    @State private var confirming = false
    private var paused: Bool { model.session.isPaused }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 9) {
                Image(systemName: paused ? "pause.fill" : "circle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(paused ? .orange : .red)
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
                    .background((paused ? Color.orange : .red).opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(paused ? "Pausada" : "Gravando").font(.headline)
                    if let capture = model.session.config {
                        let info = model.sources.details(for: capture.target)
                        Text(verbatim: info.name).font(.callout).foregroundStyle(.secondary)
                            .lineLimit(1).help(info.subtitle.isEmpty ? info.name : info.subtitle)
                    }
                }
                Spacer()
                Text(verbatim: model.recordingTime)
                    .font(.system(size: 24, weight: .medium, design: .rounded).monospacedDigit())
                    .fixedSize()
            }
            if confirming {
                Text("Descartar esta gravação?").font(.headline)
                Text("Para e apaga o que foi gravado").foregroundStyle(.secondary)
                HStack {
                    Button("Voltar") { confirming = false }.keyboardShortcut(.cancelAction).clickable()
                    Button("Descartar", role: .destructive) { dismiss(); model.cancel() }.clickable()
                }.controlSize(.large)
            } else {
                HStack(spacing: 10) {
                    Button { model.togglePause(viaMouse: true) } label: {
                        Label(paused ? "Continuar" : "Pausar", systemImage: paused ? "play.fill" : "pause.fill")
                            .frame(maxWidth: .infinity, minHeight: 27)
                    }
                    .buttonStyle(.bordered).clickable().help(HotKey.pause.label)
                    Button { dismiss(); model.stop() } label: {
                        Label("Parar", systemImage: "stop.fill").frame(maxWidth: .infinity, minHeight: 27)
                    }
                    .prominentButtonStyle().tint(.red).clickable().help(HotKey.record.label)
                }
                .controlSize(.large).fontWeight(.semibold)
                if model.session.cameraSession != nil {
                    Toggle(isOn: Binding(get: { model.showsMirror }, set: model.setShowsMirror)) {
                        Label("Prévia da câmera", systemImage: "video")
                    }
                    .toggleStyle(.switch).controlSize(.small).clickable()
                    .help("Mostra ou esconde o círculo com a câmera; ele nunca entra no vídeo")
                }
                Button { confirming = true } label: {
                    Label("Cancelar gravação", systemImage: "trash").padding(.horizontal, 8)
                }
                .font(.callout).chromeButton().clickable().help("Para e apaga o que foi gravado")
            }
        }
    }
}
