import SwiftUI

/// "Nova gravação" da página Início, o único botão de gravar dela: parado, abre o painel de escolher o que gravar;
/// gravando, vira Parar (ou Cancelar na contagem). `compact`: só o ícone, na barra lateral estreita.
struct NewRecordingButton: View {
    let model: AppModel
    var compact = false
    var prominent = true

    var body: some View {
        let (title, icon): (LocalizedStringResource, String) = switch model.session.state {
        case .idle: ("Nova gravação", "record.circle")
        case .countingDown, .warmingUp: ("Cancelar gravação", "xmark")
        case .recording, .finishing: ("Parar gravação", "stop.fill")
        }
        let button = Button { model.newRecording() } label: {
            if compact {
                Image(systemName: icon).accessibilityLabel(title)
            } else {
                Label(title, systemImage: icon).frame(maxWidth: .infinity)
            }
        }
        .controlSize(.large)
        .clickable()
        .disabled(model.session.state == .finishing)
        // No estilo de vidro só um por tela (o da barra lateral): o da tela vazia é comum.
        Group {
            if prominent { button.prominentButtonStyle() } else { button.buttonStyle(.bordered) }
        }
        .tooltip(title, when: compact)
    }
}

extension View {
    /// O balão da casa só quando o botão está sem texto (`condition`).
    @ViewBuilder
    func tooltip(_ text: LocalizedStringResource, shortcut: String? = nil, when condition: Bool) -> some View {
        if condition { tooltip(text, shortcut: shortcut) } else { self }
    }
}
