import SwiftUI

/// O aviso de versão nova: uma pílula azul discreta com "Atualizar" e "Agora não". Baixando, mostra o progresso nela mesma.
/// Quem usa decide quando mostrar (`updater.release != nil`).
struct UpdateBanner: View {
    let updater: Updater

    var body: some View {
        if let release = updater.release {
            VStack(alignment: .leading, spacing: Design.Space.xs) {
                // Sem largura para tudo numa linha (painel da barra de menus), os botões descem.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Design.Space.md) {
                        title(release)
                        Spacer(minLength: Design.Space.md)
                        buttons
                    }
                    VStack(alignment: .leading, spacing: Design.Space.sm) {
                        title(release)
                        buttons
                    }
                }
                .font(.subheadline)
                .padding(.horizontal, Design.Space.md)
                .padding(.vertical, Design.Space.sm)
                .background(.tint.opacity(0.15), in: Design.shape(Design.Radius.tile))
                if case .failed(let message) = updater.phase {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .padding(.horizontal, Design.Space.md)
                }
            }
        }
    }

    private func title(_ release: Release) -> some View {
        HStack(spacing: Design.Space.sm) {
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(.tint).accessibilityHidden(true)
            switch updater.phase {
            case .available, .failed:
                Text("Foca \(release.name) disponível").fixedSize()
            case .downloading(let fraction):
                Text("Baixando a atualização…").fixedSize()
                ProgressView(value: fraction).frame(width: 70)
            case .waiting:
                Text("Instala quando a gravação ou a exportação terminar")
            case .installing:
                Text("Instalando a atualização…").fixedSize()
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        switch updater.phase {
        case .available, .failed:
            HStack(spacing: Design.Space.md) {
                Button("Atualizar") { updater.update() }
                    .foregroundStyle(.tint)
                    .fontWeight(.medium)
                Button("Agora não") { updater.skip() }
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .clickable()
        case .downloading, .waiting, .installing:
            EmptyView()
        }
    }
}
