import SwiftUI

/// Quantos itens escolheram diferente do vídeo todo, com um botão que os escolhe na linha do tempo (para ver quais são) e
/// outro que os faz voltar ao valor do vídeo todo: a exceção à regra de que o item ganha.
struct ExceptionsRow: View {
    let text: String  // já com o número: `ExceptionsRow.clips(3)`
    let help: LocalizedStringResource  // o que o Igualar faz
    let show: () -> Void
    let apply: () -> Void

    /// A redação única das exceções dos trechos.
    static func clips(_ count: Int) -> String {
        count == 1 ? String(localized: "1 trecho com escolha própria") : String(localized: "\(count) trechos com escolha própria")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Space.xs) {
            Text(verbatim: text)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: Design.Space.sm) {
                Button("Mostrar", systemImage: "eye", action: show)
                    .help("Escolhe esses itens na linha do tempo")
                Button("Igualar ao vídeo", systemImage: "arrow.uturn.backward", action: apply)
                    .help(help)
            }
            .controlSize(.small)
            .clickable()
        }
    }
}
