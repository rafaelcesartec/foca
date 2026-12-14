import AppKit
import SwiftUI

/// "Cortar pelo texto", o segundo modo da folha das frases: o texto do vídeo editado, palavra por palavra. Clicar escolhe
/// a palavra e leva a agulha até ela; ⇧ + clique e arrastar escolhem um trecho; ⌫ ou o botão tiram aquele pedaço do vídeo.
struct TranscriptCutter: View {
    let model: EditorModel
    @State var chosen: ClosedRange<Int>?  // índices em `pieces`; o retrato começa com uma escolha

    private var pieces: [TranscriptPiece] { model.edits.transcript() }

    var body: some View {
        let pieces = pieces
        VStack(spacing: 0) {
            ScrollView {
                TranscriptText(pieces: pieces, chosen: $chosen) { cut(pieces) }
                    .padding(.horizontal, Design.Space.xl)
                    .padding(.vertical, 8)
            }
            .softScrollEdge()
            HStack(spacing: Design.Space.sm) {
                Text("Clique numa palavra e a agulha vai até ela. ⇧ + clique ou arraste escolhe mais; ⌫ corta.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                // A folha é outra janela: o ⌘Z dela não chega ao desfazer do editor, então os dois moram aqui.
                HStack(spacing: 2) {
                    Button("Desfazer", systemImage: "arrow.uturn.backward") { chosen = nil; model.undo() }
                        .keyboardShortcut(EditorShortcut.undo.shortcut)
                        .chromeButton()
                        .clickable()
                        .tooltip(model.undoTitle, shortcut: EditorShortcut.undo.label)
                        .unavailable(!model.canUndo)
                    Button("Refazer", systemImage: "arrow.uturn.forward") { chosen = nil; model.redo() }
                        .keyboardShortcut(EditorShortcut.redo.shortcut)
                        .chromeButton()
                        .clickable()
                        .tooltip(model.redoTitle, shortcut: EditorShortcut.redo.label)
                        .unavailable(!model.canRedo)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                if let chosen, let title = cutTitle(pieces, chosen) {
                    Button(title, systemImage: "scissors", role: .destructive) { cut(pieces) }
                        .clickable()
                }
            }
            .padding(.horizontal, Design.Space.xl)
            .padding(.top, Design.Space.sm)
        }
        .onChange(of: chosen) { _, now in
            if let now, pieces.indices.contains(now.lowerBound) { model.seek(to: pieces[now.lowerBound].at) }
        }
    }

    /// "Cortar 3 palavras · 1,2 s": quantas palavras saem e quanto o vídeo perde de fato. Nil se nada sairia.
    private func cutTitle(_ pieces: [TranscriptPiece], _ chosen: ClosedRange<Int>) -> String? {
        let cuts = model.edits.transcriptCuts(pieces, chosen: chosen)
        guard !cuts.isEmpty else { return nil }
        var after = model.edits
        guard after.cutTranscript(cuts) else { return nil }
        let saved = Self.seconds(model.duration - Timeline(keep: after.keep).duration)
        let words = chosen.filter(pieces.indices.contains).reduce(0) { $0 + (pieces[$1].text?.split(separator: " ").count ?? 0) }
        return switch words {
        case 0: String(localized: "Cortar a pausa · \(saved)")
        case 1: String(localized: "Cortar 1 palavra · \(saved)")
        default: String(localized: "Cortar \(words) palavras · \(saved)")
        }
    }

    private func cut(_ pieces: [TranscriptPiece]) {
        guard let chosen else { return }
        model.cutByText(pieces, chosen: chosen)
        self.chosen = nil
    }

    /// "1,2 s", com a vírgula ou o ponto do idioma.
    static func seconds(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1))) + " s"
    }
}

extension EditorModel {
    /// A folha das frases já no modo "Cortar pelo texto" (aba Legenda e menu Vídeo).
    func openTextCut() {
        editAllCaptions()
        cuttingByText = true
    }

    /// Tira do vídeo o pedaço das palavras escolhidas, fechando o buraco, num passo só de desfazer; a agulha fica na emenda.
    func cutByText(_ pieces: [TranscriptPiece], chosen: ClosedRange<Int>) {
        let cuts = edits.transcriptCuts(pieces, chosen: chosen)
        guard !cuts.isEmpty else { return }
        guard change(named: "Cortar pelo texto", { $0.cutTranscript(cuts) }) else {
            problem = String(localized: "Não dá para apagar o vídeo inteiro.")
            return
        }
        seek(to: pieces[chosen.lowerBound].at)  // o que vem antes da escolha não muda: o tempo editado dela vale
    }
}

/// O texto corrido, só de leitura, num `NSTextView`: clique, ⇧ + clique e arrasto vêm prontos, e a escolha anda de
/// palavra inteira em palavra inteira.
private struct TranscriptText: NSViewRepresentable {
    let pieces: [TranscriptPiece]
    @Binding var chosen: ClosedRange<Int>?
    let cut: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WordTextView {
        let text = WordTextView(usingTextLayoutManager: false)  // TextKit 1: a escolha passa pelo delegate
        text.isEditable = false
        text.isSelectable = true
        text.drawsBackground = false
        text.textContainerInset = .zero
        text.textContainer?.lineFragmentPadding = 0
        text.delegate = context.coordinator
        text.selectedTextAttributes = [.backgroundColor: Coordinator.chosenColor]
        text.setAccessibilityLabel(String(localized: "Cortar pelo texto"))
        return text
    }

    func updateNSView(_ text: WordTextView, context: Context) {
        let c = context.coordinator
        text.onDelete = cut
        c.chosen = $chosen
        if c.pieces != pieces { c.load(pieces, into: text) }
        c.show(chosen, in: text)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView text: WordTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, let container = text.textContainer, let layout = text.layoutManager else { return nil }
        container.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        layout.ensureLayout(for: container)
        return CGSize(width: width, height: ceil(layout.usedRect(for: container).height))
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        static let chosenColor = NSColor.controlAccentColor.withAlphaComponent(0.35)
        var pieces: [TranscriptPiece] = []
        var ranges: [NSRange] = []  // onde cada pedaço está no texto
        var chosen: Binding<ClosedRange<Int>?>?
        private var shown: ClosedRange<Int>?
        private var updating = false

        func load(_ pieces: [TranscriptPiece], into text: NSTextView) {
            self.pieces = pieces
            let string = NSMutableAttributedString()
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 5
            let word: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.labelColor, .paragraphStyle: style]
            let pause: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12, weight: .medium),
                                                        .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: style]
            ranges = pieces.map { piece in
                if string.length > 0 { string.append(NSAttributedString(string: " ", attributes: word)) }
                // Espaços que não quebram: a marca da pausa nunca se parte entre duas linhas.
                let shown = piece.text ?? "· \(TranscriptCutter.seconds(piece.end - piece.start)) ·".replacingOccurrences(of: " ", with: "\u{00A0}")
                let range = NSRange(location: string.length, length: (shown as NSString).length)
                string.append(NSAttributedString(string: shown, attributes: piece.isPause ? pause : word))
                return range
            }
            updating = true
            text.textStorage?.setAttributedString(string)
            text.setSelectedRange(NSRange(location: 0, length: 0))
            updating = false
            shown = nil
        }

        /// Pinta a escolha e, com o texto em foco, põe a seleção nela (fora de foco, a seleção do sistema sai cinza).
        func show(_ chosen: ClosedRange<Int>?, in text: NSTextView) {
            guard chosen != shown, let storage = text.textStorage else { return }
            shown = chosen
            updating = true
            storage.removeAttribute(.backgroundColor, range: NSRange(location: 0, length: storage.length))
            if let range = chosen.flatMap(characters) {
                storage.addAttribute(.backgroundColor, value: Self.chosenColor, range: range)
                if text.window?.firstResponder === text { text.setSelectedRange(range) }
                text.scrollRangeToVisible(range)
            } else {
                text.setSelectedRange(NSRange(location: text.selectedRange().location, length: 0))
            }
            updating = false
        }

        /// Os pedaços que a seleção pega. Sem largura, o pedaço onde se clicou (ou o seguinte, num espaço).
        private func indices(_ r: NSRange) -> ClosedRange<Int>? {
            guard !ranges.isEmpty else { return nil }
            let lo = (r.length == 0 ? ranges.firstIndex { NSMaxRange($0) >= r.location } : ranges.firstIndex { NSMaxRange($0) > r.location })
                ?? ranges.count - 1
            let hi = r.length == 0 ? lo : ranges.lastIndex { $0.location < NSMaxRange(r) } ?? lo
            return min(lo, hi)...max(lo, hi)
        }

        private func characters(_ i: ClosedRange<Int>) -> NSRange? {
            guard ranges.indices.contains(i.lowerBound), ranges.indices.contains(i.upperBound) else { return nil }
            return NSRange(location: ranges[i.lowerBound].location, length: NSMaxRange(ranges[i.upperBound]) - ranges[i.lowerBound].location)
        }

        func textView(_ textView: NSTextView, willChangeSelectionFromCharacterRange old: NSRange,
                      toCharacterRange new: NSRange) -> NSRange {
            guard !updating, let range = indices(new).flatMap(characters) else { return new }
            return range
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !updating, let text = notification.object as? NSTextView else { return }
            let now = text.selectedRange().length > 0 ? indices(text.selectedRange()) : nil
            guard now != shown else { return }
            chosen?.wrappedValue = now
        }
    }
}

/// O `NSTextView` do texto: ⌫ e ⌦ cortam a escolha.
private final class WordTextView: NSTextView {
    var onDelete: () -> Void = {}

    override func keyDown(with event: NSEvent) {
        if [51, 117].contains(event.keyCode) { onDelete() } else { super.keyDown(with: event) }
    }
}
