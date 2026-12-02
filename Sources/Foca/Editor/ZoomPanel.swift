import SwiftUI

/// A aba Zoom do inspetor: adicionar um zoom na agulha, quantos há, a ampliação de todos os que não têm a sua, gerar de
/// novo e limpar. A ampliação e o foco de um zoom só ficam no painel dele (clique no zoom) e no botão direito.
struct ZoomPanel: View {
    let model: EditorModel

    var body: some View {
        let edits = model.edits
        // Só os que aparecem no vídeo, como o "Zoom 3 de 12" do painel de um zoom: os que caíram num corte não contam.
        let shown = ItemPosition.ordered(model.items(like: .zoom(0)), in: edits).compactMap(\.item.index)
        let own = shown.filter { edits.zoom[$0].ownScale }
        VStack(alignment: .leading, spacing: Design.Space.xl) {
            Button { model.addZoomAtPlayhead() } label: {
                Label(EditorShortcut.addZoom.title, systemImage: "plus").frame(maxWidth: .infinity)
            }
            .prominentButtonStyle()
            .clickable()
            .tooltip(EditorShortcut.addZoom.title, shortcut: EditorShortcut.addZoom.label)
            VStack(alignment: .leading, spacing: 12) {
                ValueSlider(title: "Ampliação", value: Binding(get: { model.edits.zoomScale },
                                                              set: { v in model.change(coalescing: \Edits.zoomScale) { $0.setZoomScale(v) } }),
                            range: Edits.zoomScales, format: .times, editing: gesture, standard: ZoomTuning.scale)
                if own.isEmpty {
                    Text(verbatim: Self.count(shown.count, own: 0)).font(.caption).foregroundStyle(.secondary)
                } else {
                    ExceptionsRow(text: Self.count(shown.count, own: own.count),
                                  help: "Os zooms com ampliação própria passam a usar esta",
                                  show: { model.showChosen(own.map(EditorSelection.zoom)) }) {
                        model.change(named: "Ampliação do zoom") { $0.applyZoomScale() }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: Design.Space.sm) {
                    Button("Gerar de novo", systemImage: "arrow.clockwise") { model.regenerateZooms() }
                        .help("Cria de novo os zooms onde você clicou e digitou; os que você ajustou ficam")
                    if !edits.zoom.isEmpty {
                        Button("Limpar zooms", systemImage: "trash", role: .destructive) { model.clearZooms() }
                            .help("Tira todos os zooms do vídeo")
                    }
                }
                .clickable()
                Text("Clique num zoom na linha do tempo para a ampliação e o foco só dele.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// "48 zooms · 3 com ampliação própria".
    static func count(_ count: Int, own: Int) -> String {
        let total = InspectorGroup.zoomCount(count)
        return own == 0 ? total : String(localized: "\(total) · \(own) com ampliação própria")
    }

    private func gesture(_ editing: Bool) { editing ? model.beginGesture() : model.endGesture() }
}
