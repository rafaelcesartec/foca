import SwiftUI

/// As abas do inspetor: o que vale para o vídeo inteiro (o visual, o som e as ações que mexem nele todo). Uma aparece por
/// vez; o valor atual de cada uma vai na coluna de ícones, para leitores de tela.
enum InspectorGroup: String, CaseIterable {
    case scene, zoom, cursor, keystrokes, camera, captions, sound, silences

    /// As abas desta gravação, na ordem da coluna: o estilo, ajustado uma vez (`isStyle`), e, depois da divisória, o que
    /// sai da gravação e se revisa a cada vídeo. Zoom, Cursor e Teclas só com tela; Apresentador com câmera ou microfone
    /// (`presence`); Som com som da tela ou microfone (`sound`).
    static func tabs(kind: RecordingInfo.Kind?, presence: Bool, captions: Bool, sound: Bool) -> [InspectorGroup] {
        let screen = kind != .camera
        return [.scene] + (presence ? [.camera] : []) + (screen ? [.cursor, .keystrokes] : []) + (sound ? [.sound] : [])
            + (screen ? [.zoom] : []) + (captions ? [.captions] : []) + [.silences]
    }

    /// Estilo: ajustado uma vez, vale como ficou. Zoom, Legenda e Silêncios saem da gravação (cliques, fala, pausas) e se
    /// revisam a cada vídeo.
    var isStyle: Bool { self != .zoom && self != .captions && self != .silences }

    var title: LocalizedStringResource {
        switch self {
        case .scene: "Cena"
        case .zoom: "Zoom"
        case .cursor: "Cursor"
        case .keystrokes: "Teclas"
        case .camera: "Apresentador"
        case .captions: "Legenda"
        case .sound: "Som"
        case .silences: "Silêncios"
        }
    }

    /// O ícone da aba; o do Zoom é também o da faixa dele, e não repete a lupa com + e − que amplia a linha do tempo.
    var symbol: String {
        switch self {
        case .silences: "waveform.badge.minus"
        case .scene: "photo.artframe"
        case .zoom: "arrow.up.left.and.down.right.magnifyingglass"
        case .cursor: "cursorarrow"
        case .keystrokes: "command"
        case .camera: "person.crop.circle"
        case .captions: "captions.bubble"
        case .sound: "speaker.wave.2"
        }
    }

    /// O valor atual do grupo numa linha, para o leitor de tela: "Padrão · Margem 25%".
    func summary(_ edits: Edits, hasCamera: Bool, kind: RecordingInfo.Kind? = nil) -> String {
        switch self {
        case .silences:  // o valor vem da preferência e do último corte: `silenceSummary`
            return String(localized: "Cortar pausas")
        case .sound:  // as fontes que a gravação tem: `soundSummary`
            return Self.soundSummary(edits.audio, microphone: true, system: true)
        case .zoom:
            return Self.zoomCount(edits.zoom.count)
        case .scene:
            let background = edits.frame.background
            let name: String
            if let preset = BackgroundPresets.all.first(where: { $0.background == background }) {
                name = String(localized: preset.name)
            } else if case .image(let url) = background, !MacWallpapers.isWallpaper(url) {
                name = url.deletingPathExtension().lastPathComponent
            } else if case .video(let url) = background {
                name = MacAerials.isAerial(url) ? String(localized: "Animado do Mac") : url.deletingPathExtension().lastPathComponent
            } else {
                name = String(localized: SceneTab(background).title)
            }
            let spacing = edits.frame.spacing.average.formatted(.percent.precision(.fractionLength(0)))
            return String(localized: "\(name) · Margem \(spacing)")
        case .cursor:
            return edits.cursor.visible ? edits.cursor.pack ?? String(localized: edits.cursor.shape.title) : String(localized: "Escondido")
        case .keystrokes:
            return edits.keystrokes.visible ? String(localized: edits.keystrokes.position.title) : String(localized: "Escondidas")
        case .camera:
            if kind == .camera { return String(localized: "Só a câmera") }
            // Sem câmera gravada só há o orbe ou nada (`Edits.presenter`, que também olha o microfone).
            let look = hasCamera || edits.camera.look == .hidden ? edits.camera.look : .orb
            let title = String(localized: look.title)
            guard hasCamera, look.showsCamera else { return title }
            guard edits.onInTrack(.camera, hasCamera: hasCamera) else { return String(localized: "\(title) · câmera desligada") }
            let place = edits.frame.stacked ? (edits.frame.cameraOnTop ? String(localized: "em cima") : String(localized: "embaixo"))
                : String(localized: edits.camera.shape.title).lowercased()
            return String(localized: "\(title) · \(place)")
        case .captions:
            guard let captions = edits.captions, captions.lineCount > 0 else { return String(localized: Captions.countTitle(0)) }
            guard captions.visible else { return String(localized: "Escondida") }
            let size = captions.size.formatted(.number.precision(.fractionLength(0...1)))
            let style = captions.preset.map { String(localized: $0.title) } ?? String(localized: "Estilo próprio")
            return String(localized: "\(style) · Tamanho \(size)×")
        }
    }
}

extension InspectorGroup {
    /// "Sem zooms", "1 zoom", "48 zooms".
    static func zoomCount(_ count: Int) -> String {
        switch count {
        case 0: String(localized: "Sem zooms")
        case 1: String(localized: "1 zoom")
        default: String(localized: "\(count) zooms")
        }
    }

    /// Som: o volume da voz e o do som da tela, só das fontes que a gravação tem.
    static func soundSummary(_ audio: AudioMix, microphone: Bool, system: Bool) -> String {
        let percent = { (v: Double) in v.formatted(.percent.precision(.fractionLength(0))) }
        return [microphone ? String(localized: "Voz \(percent(audio.microphoneVolume))") : nil,
                system ? String(localized: "Som da tela \(percent(audio.systemVolume))") : nil].compactMap(\.self).joined(separator: " · ")
    }

    /// Silêncios: a partir de quanto corta, ou o que a procura ou o último corte fez.
    static func silenceSummary(minimum: Double, running: Bool, last: (count: Int, saved: Double)?) -> String {
        if running { return String(localized: "Procurando…") }
        guard let last else { return String(localized: "Corta a partir de \(minimum.formatted(.number.precision(.fractionLength(1)))) s") }
        let saved = TimeRange.durationLabel(last.saved)
        return switch last.count {
        case 0: String(localized: "Nenhum silêncio cortado")
        case 1: String(localized: "1 cortado, \(saved) a menos")
        default: String(localized: "\(last.count) cortados, \(saved) a menos")
        }
    }
}

/// O item cujas opções o inspetor mostra no lugar da aba: um item da linha do tempo, ou a transição da emenda onde o
/// trecho `clip` começa (a emenda não se escolhe: só o botão dela pede).
enum InspectorItem: Hashable {
    case item(EditorSelection)
    case seam(Int)

    /// O painel que o inspetor mostra agora; nil mostra a aba. `requested`: o que foi pedido (duplo clique, Return, Opções…, o
    /// botão da emenda); `tabChosen`: a pessoa foi para uma aba com o item escolhido. Zooms, frases ou áudios escolhidos (um
    /// tipo só) mostram o painel sem pedir; trechos só pedidos, porque clicar neles é levar a agulha. Pedido numa seleção de
    /// tipos misturados, o painel diz quantos são.
    static func shown(requested: InspectorItem?, selected: Set<EditorSelection>, tabChosen: Bool) -> InspectorItem? {
        guard !tabChosen else { return nil }
        switch requested {
        case .seam? where selected.isEmpty: return requested
        case .item(let item)? where selected.contains(item): return requested
        default: break
        }
        guard let first = EditorSelection.representative(selected), selected.allSatisfy(first.sameKind) else { return nil }
        if case .clip = first { return nil }
        return .item(first)
    }

    /// O pedido depois que a seleção mudou: fica enquanto o item segue escolhido; com o painel do trecho aberto, escolher
    /// outro trecho leva o painel junto; a emenda sai quando algo é escolhido.
    static func following(_ requested: InspectorItem?, selected: Set<EditorSelection>) -> InspectorItem? {
        switch requested {
        case .item(let item)? where selected.contains(item): return requested
        case .item(.clip)? where selected.count == 1:
            if let only = selected.first, case .clip = only { return .item(only) }
            return nil
        case .seam? where selected.isEmpty: return requested
        default: return nil
        }
    }

    /// O mesmo pedido depois de uma edição que mudou os índices (apagar, dividir, desfazer, o agente); nil se o item sumiu.
    func following(_ edits: Edits, from old: Edits) -> InspectorItem? {
        switch self {
        case .item(let item): return edits.following(item, from: old).map(InspectorItem.item)
        case .seam(let clip):
            if case .clip(let j)? = edits.following(.clip(clip), from: old) { return .seam(j) }
            return nil
        }
    }
}

/// Um bloco de uma aba do inspetor: subtítulo pequeno e, abaixo, o controle.
struct InspectorBlock<Content: View>: View {
    let title: LocalizedStringResource
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Space.sm) {
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// Uma chave do inspetor, como as da Cena: o rótulo à esquerda e a chave pequena do sistema na direita. Travada, o rótulo
/// apaga junto.
struct InspectorSwitch: View {
    let title: LocalizedStringResource
    @Binding var isOn: Bool
    var mixed = false  // vários itens, uns ligados e outros não: a chave fica desligada e um "—" avisa
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isEnabled ? .primary : .tertiary)
                .accessibilityHidden(true)
            Spacer(minLength: 8)
            if mixed {
                Text(verbatim: "—").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            let toggle = Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .clickable()
            if mixed { toggle.accessibilityValue(Text("Valores diferentes")) } else { toggle }
        }
    }
}

/// Linha do inspetor com rótulo à esquerda e controle alinhado à direita.
struct InspectorRow<Control: View>: View {
    let title: LocalizedStringResource
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 12, weight: .medium))  // como o rótulo das chaves e dos sliders
            Spacer(minLength: 8)
            control
        }
    }
}
