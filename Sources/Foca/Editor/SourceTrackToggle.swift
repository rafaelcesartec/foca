import SwiftUI

/// Uma fonte no vídeo todo (a regra da faixa) e, quando há trechos que escolheram diferente, quantos e o botão de igualar.
/// Tela e câmera ficam na aba Apresentador; som da tela e microfone, na aba Som.
struct SourceTrackToggle: View {
    let model: EditorModel
    let info: RecordingInfo
    let source: Edits.Source

    var body: some View {
        let hasCamera = info.hasCamera
        let exceptions = model.edits.exceptionClips(source, hasCamera: hasCamera)
        VStack(alignment: .leading, spacing: 4) {
            InspectorSwitch(title: source.title,
                            isOn: Binding(get: { model.edits.onInTrack(source, hasCamera: hasCamera) },
                                          set: { model.setSource(source, on: $0) }))
            if !exceptions.isEmpty {
                ExceptionsRow(text: ExceptionsRow.clips(exceptions.count),
                              help: "Os trechos que escolheram \(String(localized: source.title).lowercased()) diferente passam a seguir o vídeo todo",
                              show: { model.showChosen(exceptions.map(EditorSelection.clip)) }) {
                    model.change(named: source.title) { $0.applyTrack(source) }
                }
            }
        }
    }
}
