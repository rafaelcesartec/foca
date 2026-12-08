import AVFoundation
import CoreImage
import SwiftUI

/// As frases do idioma mostrado, em dois modos: corrigir o que a transcrição errou, ou cortar o vídeo pelo texto
/// (`TranscriptCutter`). Abre como folha da janela, pelos botões da aba Legenda e pelo menu Vídeo.
struct CaptionEditor: View {
    let model: EditorModel
    var chosen: ClosedRange<Int>? = nil  // o retrato abre o corte com palavras escolhidas
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Picker("Modo", selection: Binding(get: { model.cuttingByText }, set: { model.cuttingByText = $0 })) {
                Label("Corrigir o texto", systemImage: "pencil").tag(false)
                Label("Cortar pelo texto", systemImage: "scissors").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .frame(maxWidth: .infinity)
            .padding(Design.Space.xl)
            .clickable()
            if model.cuttingByText {
                TranscriptCutter(model: model, chosen: chosen)
            } else if let captions = model.edits.captions, let lines = captions.tracks[captions.language] {
                List(lines.indices, id: \.self) { i in
                    let shown = model.edits.editedPieces(of: TimeRange(start: lines[i].start, end: lines[i].end)).first?.start
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Button(shown.map(formatTime) ?? "—") {
                            if let shown { model.seek(to: shown) }
                        }
                        .disabled(shown == nil)
                        .buttonStyle(.borderless)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .clickable()
                        .help("Ir para esta frase no vídeo")
                        TextField("Frase", text: Binding(get: { lines[i].text }, set: { text in
                            model.change(coalescing: \Edits.captions) { $0.setCaptionText(i, text) }
                        }))
                        .textFieldStyle(.plain)
                        .focusedValue(\.typing, true)
                    }
                }
                .softScrollEdge()
            }
            HStack {
                Spacer()
                Button("OK") { dismiss() }
                    .prominentButtonStyle()
                    .keyboardShortcut(.defaultAction)
                    .clickable()
            }
            .padding(Design.Space.xl)
        }
        .frame(width: 560, height: 560)
        .windowCanvas()
    }
}

extension EditorModel {
    /// Transcreve a fala no Mac e liga as legendas nesse idioma (nil: o Foca descobre qual). Desfazer volta para sem legendas.
    /// `visible`: a legenda aparece no vídeo; a gerada sozinha ao abrir fica pronta, mas desligada.
    func generateCaptions(language: String?, visible: Bool = true) {
        guard let info, transcribing == nil else { return }
        guard #available(macOS 26, *) else {
            problem = String(localized: "As legendas automáticas precisam do macOS 26 ou mais novo.")
            return
        }
        transcribing = 0
        transcription = Task {
            defer {
                transcribing = nil
                transcription = nil
            }
            do {
                let spoken = if let language { language } else { await Transcriber.detectLanguage(project, info: info) }
                let lines = try await Transcriber.transcribe(project, info: info, language: spoken) { progress in
                    Task { @MainActor in
                        // Os avisos chegam fora de ordem e podem chegar depois do fim: só avança, e só durante a transcrição.
                        if let now = self.transcribing { self.transcribing = max(now, progress) }
                    }
                }
                change { $0.startCaptions(spoken: spoken, lines: lines, visible: visible) }
                Usage.captionsGenerated.post()
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                problem = error.localizedDescription
            }
        }
    }

    func cancelTranscription() {
        transcription?.cancel()
    }

    /// Uma frase nova no bloco que a pílula da faixa mostrou (tempo editado), aberta para digitar. Sem legendas ainda,
    /// cria no idioma da fala padrão.
    func addCaption(_ block: TimeRange) {
        guard let info else { return }
        let (source, length) = sourceBlock(block)
        guard let i = change({ $0.addCaption(at: source, length: length, duration: info.duration, language: Transcriber.defaultLanguage) }) else {
            problem = String(localized: "Já tem uma frase nesse ponto, ou não sobra espaço para outra.")
            return
        }
        openOptions(.caption(i), editing: true)  // no painel dela, para digitar
    }
}

extension Captions {
    /// As frases do idioma mostrado.
    var lineCount: Int { tracks[language]?.count ?? 0 }

    /// O cabeçalho do painel Legenda: "Sem legendas", "1 legenda", "12 legendas".
    static func countTitle(_ count: Int) -> LocalizedStringResource {
        switch count {
        case 0: "Sem legendas"
        case 1: "1 legenda"
        default: "\(count) legendas"
        }
    }
}

extension Captions {
    /// Se `look` é o de um estilo fixo, normal ou invertido.
    static func isFixed(_ look: Look) -> Bool {
        Preset.allCases.contains { preset in [false, true].contains { Self.look(preset, inverted: $0) == look } }
    }

    /// A fileira Estilo, além do [+] e dos fixos: o visual do vídeo quando não é nenhuma peça (veio do comando `foca`, de um
    /// edits.json antigo ou saiu da galeria), que entra logo depois do [+], escolhido; e os estilos da pessoa, sem os iguais a
    /// um fixo. Escolhida fica a peça da pessoa igual a `look`, ou o fixo de `preset`.
    func styleRow(mine: [Look]) -> (loose: Look?, mine: [Look]) {
        let mine = mine.filter { !Self.isFixed($0) }
        return (preset == nil && !mine.contains(look) ? look : nil, mine)
    }
}

extension Captions.Preset {
    var title: LocalizedStringResource {
        switch self {
        case .classic: "Clássica"
        case .box: "Caixa"
        }
    }
}

/// A aba Legenda do inspetor, no padrão da Cena. Sem frases: o idioma da fala e Gerar legendas. Com frases: no topo, quantas
/// há e a chave de mostrar; depois o que se ajusta (os estilos em miniatura, tamanho, destaque, lugar) e o que se corrige (as
/// frases, cortar pelo texto); no fim, discretos como no Zoom, gerar de novo e apagar, que trocam as correções. A miniatura é
/// desenhada pelo mesmo código da legenda no vídeo (`CaptionImages.sample`).
struct CaptionPanel: View {
    let model: EditorModel
    let info: RecordingInfo
    @State private var language = ""  // "" = o Foca descobre o idioma da fala: é o padrão, mesmo depois de descoberto
    @State private var samples: [Captions.Look: CGImage] = [:]
    @State private var mine: [Captions.Look] = []  // a galeria de estilos da pessoa
    @State private var editingStyle = false

    private var captions: Captions? { model.edits.captions }
    private var count: Int { captions?.lineCount ?? 0 }
    private var hasAudio: Bool { info.hasMicrophone || info.hasSystemAudio }

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Space.xl) {
            if let captions, count > 0 {
                InspectorSwitch(title: Captions.countTitle(count), isOn: Binding(get: { captions.visible },
                                                                                set: { on in model.change { $0.captions?.visible = on } }))
            } else {
                Text(Captions.countTitle(0)).font(.system(size: 12, weight: .medium))
            }
            if let captions, count > 0 {
                // Escondida, a legenda guarda o visual: tudo fica à mostra, travado, e volta ao religar.
                VStack(alignment: .leading, spacing: Design.Space.xl) {
                    VStack(alignment: .leading, spacing: 12) {
                        styles(captions)
                        // Troca a cor da letra com a da borda ou da caixa; só nos fixos, um estilo próprio tem as cores dele.
                        InspectorSwitch(title: "Inverter cores", isOn: Binding(get: { captions.inverted },
                                                                        set: { on in model.change { $0.captions?.apply(captions.preset ?? .classic, inverted: on) } }))
                            .unavailable(captions.preset == nil)
                    }
                    ValueSlider(title: "Tamanho", value: Binding(get: { captions.size },
                                                                 set: { v in model.change(coalescing: \Edits.captions) { $0.captions?.size = v } }),
                                range: 0.6...1.8, format: .times, editing: gesture, standard: 1)
                    VStack(alignment: .leading, spacing: 12) {
                        InspectorSwitch(title: "Destacar a palavra falada",
                                        isOn: Binding(get: { captions.karaoke }, set: { on in model.change { $0.captions?.karaoke = on } }))
                        if captions.karaoke {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Cor do destaque").font(.system(size: 12, weight: .medium))
                                ColorTiles(options: highlightColors,
                                           current: ColorDot(id: captions.highlight, name: "\(captions.highlight)", fill: captions.highlight),
                                           custom: Binding(get: { captions.highlight }, set: { hex in
                                               model.change(coalescing: \Edits.captions) { $0.captions?.highlight = hex }
                                           }), editing: gesture) { color in
                                    model.change { $0.captions?.highlight = color.id }
                                }
                            }
                        }
                    }
                    InspectorBlock(title: "Posição") {
                        Text("Arraste a legenda no vídeo para mudar o lugar dela.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if captions.position != nil || captions.systemPosition != nil {
                            Button("Voltar a legenda para o lugar padrão", systemImage: "arrow.uturn.backward") {
                                model.change { $0.captions?.position = nil; $0.captions?.systemPosition = nil }
                            }
                            .clickable()
                        }
                    }
                }
                .disabled(!captions.visible)
                VStack(alignment: .leading, spacing: 12) {
                    Button("Editar todas as frases…", systemImage: "pencil") { model.editAllCaptions() }
                        .clickable()
                    Button("Cortar pelo texto…", systemImage: "scissors") { model.openTextCut() }
                        .clickable()
                }
            }
            transcription
        }
    }

    // MARK: Gerar e apagar

    private func generate() { model.generateCaptions(language: language.isEmpty ? nil : language) }

    private var canTranscribe: Bool {
        guard #available(macOS 26, *) else { return false }
        return hasAudio
    }

    @ViewBuilder private var transcription: some View {
        if let progress = model.transcribing {
            // Na primeira vez o macOS baixa o idioma antes de começar: o andamento fica parado no zero.
            LabeledContent {
                Button("Cancelar") { model.cancelTranscription() }
                    .clickable()
            } label: {
                Text(progress == 0 ? String(localized: "Preparando a transcrição…") : String(localized: "Transcrevendo \(Int(progress * 100))%…"))
                ProgressView(value: progress)
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if canTranscribe {
                    InspectorRow(title: "Idioma da fala") {
                        Picker("Idioma da fala", selection: $language) {
                            Text("Detectar").tag("")
                            ForEach(Transcriber.languages, id: \.id) { Text(verbatim: $0.name).tag($0.id) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .clickable()
                    }
                }
                HStack(spacing: Design.Space.sm) {
                    if canTranscribe, count == 0 {
                        Button { generate() } label: {
                            Label("Gerar legendas", systemImage: "captions.bubble").frame(maxWidth: .infinity)
                        }
                        .prominentButtonStyle()
                        .clickable()
                    } else if canTranscribe {
                        // Gerada, refazer troca as correções: botão comum, como o do Zoom, e não o principal do painel.
                        Button("Gerar de novo", systemImage: "arrow.clockwise") { generate() }
                            .clickable()
                    }
                    if count > 0 {
                        Button("Apagar as legendas", systemImage: "trash", role: .destructive) {
                            model.change(named: "Limpar legendas") { $0.clearCaptions() }
                        }
                        .labelStyle(.iconOnly)
                        .clickable()
                        .tooltip("Apagar as legendas")
                        .accessibilityLabel("Apagar as legendas")
                    }
                }
                Text(canTranscribe && count > 0
                     ? String(localized: "Transcrita no próprio Mac, sem internet, com o tempo de cada palavra. Gerar de novo troca as correções; ⌘Z desfaz.")
                     : canTranscribe ? String(localized: "Transcrita no próprio Mac, sem internet, com o tempo de cada palavra.")
                     : hasAudio ? String(localized: "As legendas automáticas precisam do macOS 26 ou mais novo.")
                     : String(localized: "Esta gravação não tem áudio para transcrever."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Estilos

    private func styles(_ captions: Captions) -> some View {
        let row = captions.styleRow(mine: mine)
        // Com um estilo próprio a chave Inverter some: os fixos voltam ao jeito normal.
        let inverted = captions.preset != nil && captions.inverted
        let fixed = Captions.Preset.allCases.map { ($0, Captions.look($0, inverted: inverted)) }
        let shown = (row.loose.map { [$0] } ?? []) + fixed.map(\.1) + row.mine
        return VStack(alignment: .leading, spacing: 6) {
            Text("Estilo")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(captions.visible ? .primary : .tertiary)
            // A peça retangular da Cena: a frase precisa de largura.
            ChoiceGrid(shape: .wide) {
                AddTile(title: "Criar estilo", shape: .wide) { editingStyle = true }
                if let loose = row.loose {
                    ChoiceTile(title: "Estilo próprio", selected: true, shape: .wide) {} face: { sample(loose) }
                }
                ForEach(fixed, id: \.0) { preset, look in
                    ChoiceTile(title: preset.title, selected: captions.preset == preset, shape: .wide) {
                        model.change { $0.captions?.apply(preset, inverted: inverted) }
                    } face: { sample(look) }
                }
                ForEach(Array(row.mine.enumerated()), id: \.element) { index, look in
                    ChoiceTile(title: "Estilo \(index + 1)", selected: captions.look == look, shape: .wide) {
                        model.change { $0.captions?.look = look }
                    } face: { sample(look) }
                    // Os campos já estão no edits.json: tirar da galeria nunca muda o vídeo.
                    .removable("Remover o estilo \(index + 1) da galeria") { updateGallery { try CaptionGallery.remove(look) } }
                }
            }
        }
        .task { mine = CaptionGallery.styles() }
        // O destaque da palavra falada, ligado, aparece em todas as miniaturas.
        .task(id: "\(shown)\(captions.karaoke)\(captions.highlight)") {
            // Um arrasto na cor do destaque dispara vários desenhos: o que foi trocado não pode chegar por último.
            let made = await Self.samples(captions, looks: shown)
            if !Task.isCancelled { samples = made }
        }
        .sheet(isPresented: $editingStyle) {
            CaptionStyleEditor(captions: captions, save: { look in
                editingStyle = false
                // Igual a um fixo é o fixo: só aplica, sem uma peça repetida na galeria.
                if !Captions.isFixed(look) { updateGallery { try CaptionGallery.add(look) } }
                model.change { $0.captions?.look = look }
            }, cancel: { editingStyle = false })
        }
    }

    private func sample(_ look: Captions.Look) -> some View {
        Self.sampleBackdrop.overlay {
            if let image = samples[look] { Image(decorative: image, scale: 2).resizable().scaledToFill() }
        }
    }

    /// Guarda ou tira da galeria e a lê de novo.
    private func updateGallery(_ body: () throws -> Void) {
        do { try body() } catch { model.report(String(localized: "Não foi possível guardar na galeria: \(error.localizedDescription)")) }
        mine = CaptionGallery.styles()
    }

    // 4:3, a peça retangular, no dobro da largura máxima dela (a imagem sai em escala 2).
    nonisolated private static let sampleSize = CGSize(width: 160, height: 120)
    // Cinza do meio, igual nos dois temas: sobre o quadro do painel, a letra da mesma cor dele (preta no escuro com o
    // Inverter, branca no claro) virava só contorno. Aqui a branca e a preta têm o mesmo contraste.
    static let sampleBackdrop = Color(white: 0.46)

    @concurrent
    private static func samples(_ captions: Captions, looks: [Captions.Look]) async -> [Captions.Look: CGImage] {
        let text = String(localized: "Legenda aqui")
        return Dictionary(looks.compactMap { look in
            var style = captions
            style.look = look
            let image = CaptionImages.sample(text, style: style, size: sampleSize)
            return RenderContext.shared.createCGImage(image, from: CGRect(origin: .zero, size: sampleSize)).map { (look, $0) }
        }, uniquingKeysWith: { first, _ in first })
    }

    private func gesture(_ editing: Bool) { editing ? model.beginGesture() : model.endGesture() }
}

private let highlightColors: [ColorDot] = [
    ColorDot(id: Captions.defaultHighlight, name: "Amarelo", fill: Captions.defaultHighlight),
    ColorDot(id: "#4ADE80", name: "Verde", fill: "#4ADE80"), ColorDot(id: "#22D3EE", name: "Ciano", fill: "#22D3EE"),
    ColorDot(id: "#FF5FA2", name: "Rosa", fill: "#FF5FA2"), ColorDot(id: "#FF9F1C", name: "Laranja", fill: "#FF9F1C"),
    ColorDot(id: "#FF4D4D", name: "Vermelho", fill: "#FF4D4D"), ColorDot(id: "#FFFFFF", name: "Branco", fill: "#FFFFFF"),
]
