import SwiftUI
import UniformTypeIdentifiers

/// O espaço vazio de uma faixa: um clique adiciona ali, como no Screen Studio, no Cap e no Recordly. Passando o mouse,
/// uma pílula tracejada com "+" mostra o bloco que vai entrar, no tamanho e no lugar exatos (`Edits.newBlock`), sem texto.
/// Onde não cabe um bloco, o clique leva a agulha. Fica por baixo dos itens (`occupied`: onde já há um, em tempo
/// editado). `block`: zoom e frase, que entram com um tamanho; sem ele (áudio), uma linha com "+" marca o ponto.
struct EmptySpaceAdder: View {
    let model: EditorModel
    let pps: Double
    let title: LocalizedStringResource  // "Adicionar zoom": para o VoiceOver
    var occupied: [TimeRange] = []
    var block: (length: Double, minimum: Double)?
    let add: (TimeRange) -> Void  // em tempo editado; sem `block`, começo e fim no ponto clicado
    @State private var hover: Double?  // x do ponteiro, fora dos itens

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Color.clear
                if let x = hover {
                    if let range = target(x / max(pps, 1e-6)), block != nil {
                        ghost(range, height: geometry.size.height)
                    } else {
                        Rectangle().fill(Color.accentColor).frame(width: 1.5).offset(x: x)
                        plus.offset(x: x - 8)
                    }
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                guard case .active(let point) = phase, NSEvent.pressedMouseButtons == 0 else { hover = nil; return }
                let x = min(max(point.x, 0), model.duration * pps)
                hover = target(x / max(pps, 1e-6)) != nil ? x : nil
            }
            .onTapGesture(coordinateSpace: .local) { point in
                let t = min(max(point.x, 0), model.duration * pps) / max(pps, 1e-6)
                if let range = target(t) {
                    hover = nil
                    add(range)
                } else {
                    model.deselect()
                    model.pickingFocus = false
                    model.seek(to: t)
                }
            }
            .clickable()
            .accessibilityElement()
            .accessibilityLabel(Text(title))
            .accessibilityAddTraits(.isButton)
        }
    }

    /// O que entra num clique em `t`: o bloco inteiro, ou só o ponto (áudio). Nil onde já há um item ou não cabe.
    private func target(_ t: Double) -> TimeRange? {
        guard let block else {
            return occupied.contains { $0.start - 1e-6 <= t && t <= $0.end + 1e-6 } ? nil : TimeRange(start: t, end: t)
        }
        return Edits.newBlock(at: t, occupied: occupied, length: block.length, minimum: block.minimum, limit: model.duration)
    }

    private var plus: some View {
        Image(systemName: "plus").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.accentColor).frame(width: 16, height: 16)
    }

    /// O bloco que vai entrar, no tamanho dele, com o "+" no meio quando cabe.
    private func ghost(_ range: TimeRange, height: Double) -> some View {
        let shape = Design.shape(Design.Radius.clip)
        let width = max(range.duration * pps, 4)  // fino, mas sempre visível
        return Color.clear
            .frame(width: width, height: max(height - 4, 0))
            .overlay { if width >= 18 { plus } }
            .glassBackground(in: shape)
            .overlay(shape.strokeBorder(Color.accentColor.opacity(0.9), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            .offset(x: range.start * pps)
            .allowsHitTesting(false)
    }
}

/// Embaixo das faixas, só enquanto um arquivo é arrastado sobre a linha do tempo: onde a faixa nova vai aparecer.
/// Só aviso: quem recebe o arquivo é a linha do tempo inteira (`AudioDrop` sem faixa).
struct AddTrackRow: View {
    var body: some View {
        let shape = Design.shape(Design.Radius.track)
        Label("Solte para pôr o áudio numa faixa nova", systemImage: "music.note")
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.leading, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Color.accentColor.opacity(0.12), in: shape)
            .overlay(shape.strokeBorder(Design.accent, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            .allowsHitTesting(false)
    }
}

/// Um arquivo arrastado sobre uma faixa de áudio: a linha mostra onde ele entra, e soltar traz o áudio ali, na faixa
/// `lane` (ou na próxima livre, se ali já toca outro) ou, sem ela (o resto da linha do tempo), numa faixa nova.
struct AudioDrop: DropDelegate {
    let model: EditorModel
    let pps: Double
    let lane: Int?
    @Binding var at: Double?
    var shift = 0.0  // somado ao x do ponteiro para virar x no conteúdo das faixas

    private func x(_ info: DropInfo) -> Double { min(max(info.location.x + shift, 0), model.duration * pps) }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        at = x(info)
        return DropProposal(operation: .copy)
    }

    // Passar de um alvo a outro (a linha do tempo e uma faixa de Áudio dentro dela) sai de um e entra no outro em
    // qualquer ordem: contar os alvos em que o arquivo está não deixa a linha de soltar piscar.
    func dropEntered(info: DropInfo) { model.fileDragTargets += 1 }

    func dropExited(info: DropInfo) {
        at = nil
        model.fileDragTargets = max(0, model.fileDragTargets - 1)
    }

    func performDrop(info: DropInfo) -> Bool {
        let t = x(info) / max(pps, 1e-6)
        at = nil
        model.fileDragTargets = 0
        guard let provider = info.itemProviders(for: [.fileURL]).first else { return false }
        let model = model, lane = lane
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            Task { @MainActor in model.importMedia(url, at: t, lane: lane ?? model.edits.newLane(.audio)) }
        }
        return true
    }
}
