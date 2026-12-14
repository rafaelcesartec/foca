import SwiftUI

/// A aba Som do inspetor, no desenho da Cena: a voz primeiro (o microfone, o volume, remover ruído e o volume igual), depois o som da tela,
/// no vídeo todo, e a entrada e a saída suaves do som da gravação. O trecho que escolheu diferente ganha (painel do trecho).
struct SoundPanel: View {
    let model: EditorModel
    let info: RecordingInfo

    var body: some View {
        let sources = model.availableSources
        VStack(alignment: .leading, spacing: Design.Space.xl) {
            if sources.contains(.microphone) {
                VStack(alignment: .leading, spacing: 12) {
                    SourceTrackToggle(model: model, info: info, source: .microphone)
                    VStack(alignment: .leading, spacing: 12) {
                        ValueSlider(title: "Volume da voz", value: model.binding(\.audio.microphoneVolume, coalescing: true),
                                    range: 0...1, format: .percent, editing: gesture, standard: 1)
                        VolumeExceptions(model: model, source: .microphone)
                        if info.hasMicrophone {
                            InspectorSwitch(title: "Remover ruído", isOn: model.binding(\.audio.denoise))
                                .help("Tira o barulho de fundo da voz gravada, com o isolamento de voz do macOS")
                            InspectorSwitch(title: "Normalizar áudio", isOn: model.binding(\.audio.normalize))
                                .help("Deixa a voz no mesmo volume do começo ao fim")
                        }
                    }
                    .disabled(!model.edits.onInTrack(.microphone, hasCamera: info.hasCamera))
                }
            }
            if sources.contains(.system) {
                VStack(alignment: .leading, spacing: 12) {
                    SourceTrackToggle(model: model, info: info, source: .system)
                    // Desligado, o volume fica à mostra, travado, e volta ao religar.
                    ValueSlider(title: "Volume do som da tela", value: model.binding(\.audio.systemVolume, coalescing: true),
                                range: 0...1, format: .percent, editing: gesture, standard: 1)
                        .disabled(!model.edits.onInTrack(.system, hasCamera: info.hasCamera))
                    VolumeExceptions(model: model, source: .system)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                ValueSlider(title: "Entrada suave", value: fade(\.fadeIn) { $0.setRecordingFade(in: $1) }, range: 0...5,
                            format: .seconds, editing: gesture, standard: 0)
                ValueSlider(title: "Saída suave", value: fade(\.fadeOut) { $0.setRecordingFade(out: $1) }, range: 0...5,
                            format: .seconds, editing: gesture, standard: 0)
                Text("No começo e no fim do vídeo, na voz e no som da tela.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Entrada ou saída suave do som da gravação (voz e sistema), no começo e no fim do vídeo.
    private func fade(_ path: KeyPath<AudioMix, Double>, set: @escaping (inout Edits, Double) -> Void) -> Binding<Double> {
        Binding(get: { model.edits.audio[keyPath: path] }, set: { value in model.change { set(&$0, value) } })
    }

    private func gesture(_ editing: Bool) { editing ? model.beginGesture() : model.endGesture() }
}

/// Os trechos com o volume do som da tela ou da voz próprio: vê-los e fazê-los voltar ao do vídeo todo.
struct VolumeExceptions: View {
    let model: EditorModel
    let source: Edits.Source

    var body: some View {
        let clips = model.edits.volumeExceptionClips(source)
        if !clips.isEmpty {
            ExceptionsRow(text: ExceptionsRow.clips(clips.count), help: "Os trechos com volume próprio passam a usar o do vídeo todo",
                          show: { model.showChosen(clips.map(EditorSelection.clip)) }) {
                model.change(named: "Volume") { $0.applyTrackVolume(source) }
            }
        }
    }
}

