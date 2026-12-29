import SwiftUI

/// A aba Silêncios do inspetor: tirar as pausas sem perder o que a pessoa está mostrando. O corte vale para o vídeo
/// inteiro (tela, câmera, som da tela e microfone saem juntos), por isso mora no inspetor.
struct EditorSilences: View {
    static let minimumKey = "editor.silenceMinimum"
    static let minimumDefault = 0.8
    static let keepsActivityKey = "editor.silenceKeepsActivity"

    let model: EditorModel
    @AppStorage(Self.minimumKey) private var minimum = Self.minimumDefault
    @AppStorage(Self.keepsActivityKey) private var keepActivity = true

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Space.xl) {
            // Lê-se como uma frase: "Cortar a partir de 0,8 s"; os mais curtos ficam.
            ValueSlider(title: "Cortar a partir de", value: $minimum, range: 0.4...3, format: .seconds, editing: { _ in },
                        standard: Self.minimumDefault)
                .help("Silêncios mais curtos que isso ficam")
            VStack(alignment: .leading, spacing: Design.Space.sm) {
                InspectorSwitch(title: "Manter silêncios com movimento na tela", isOn: $keepActivity)
                Text("Clique, digitação, mouse, som da tela ou a tela mudando.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // O botão, o resultado e a explicação juntos, como o "Gerar legendas" da Legenda.
            VStack(alignment: .leading, spacing: 12) {
                let cuts = model.silenceMeasure?.cuts(minimum: minimum, keepActivity: keepActivity)
                let preview = cuts.map { model.edits.silencePreview(SilenceCuts.unspared($0, spared: model.sparedSilences)) }
                if let progress = model.silenceProgress {
                    // Numa gravação longa a medição leva um tempo: a pessoa vê o andamento e pode desistir.
                    LabeledContent {
                        Button("Cancelar") { model.cancelSilenceCut() }
                            .clickable()
                    } label: {
                        ProgressView(value: progress) {
                            Text("Procurando silêncios… \(progress.formatted(.percent.precision(.fractionLength(0))))")
                                .monospacedDigit()
                        }
                    }
                } else if preview?.count != 0 {  // sem nada a cortar, o botão some
                    Button { model.cutSilences(minimum: minimum, keepActivity: keepActivity) } label: {
                        Label(title(preview?.count), systemImage: "waveform.badge.minus").frame(maxWidth: .infinity)
                    }
                    .prominentButtonStyle()
                    .clickable()
                }
                Group {
                    if let preview, preview.count > 0 {
                        Text("O vídeo fica \(TimeRange.durationLabel(preview.saved)) mais curto.")
                        Text("Clique na parte listrada para manter a pausa.")
                    } else if let cuts, model.lastSilenceCut == nil {
                        if model.edits.silenceMarks(cuts, spared: model.sparedSilences).isEmpty {
                            Text("Nenhum silêncio longo para cortar.")
                        } else {
                            Text("Todos os silêncios ficam. Clique num deles na linha do tempo para cortá-lo.")
                        }
                    }
                    if let result = model.lastSilenceCut { Text(summary(result)) }
                    Text("O corte vale para o vídeo todo: tela, câmera, som da tela e microfone saem juntos.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            let pauses = model.edits.restorableSilences
            if !pauses.isEmpty {
                InspectorBlock(title: "Pausas removidas") {
                    LazyVStack(spacing: 8) {
                        ForEach(pauses, id: \.pause) { entry in
                            HStack {
                                Button { model.seek(to: entry.time) } label: {
                                    Label(formatTime(entry.time), systemImage: "scope").monospacedDigit()
                                }
                                .buttonStyle(.plain).clickable().tooltip("Ir até a emenda")
                                Spacer()
                                Text(TimeRange.durationLabel(model.edits.restored(entry.pause, at: entry.index).editedDuration))
                                    .foregroundStyle(.secondary).monospacedDigit()
                                Button("Restaurar") { model.restoreSilence(entry.pause) }.clickable()
                            }
                        }
                    }
                }
            }
        }
        // Mede ao abrir a aba: a contagem aparece antes de cortar e muda na hora com a pausa mínima e a chave.
        .task { model.measureSilences() }
    }

    private func title(_ count: Int?) -> String {
        switch count {
        case nil: String(localized: "Cortar silêncios")
        case 1: String(localized: "Cortar 1 silêncio")
        case let count?: String(localized: "Cortar \(count) silêncios")
        }
    }
}

extension EditorSilences {
    private func summary(_ result: (count: Int, saved: Double)) -> String {
        let saved = TimeRange.durationLabel(result.saved)
        return switch result.count {
        case 0: String(localized: "Nenhum silêncio longo para cortar.")
        case 1: String(localized: "1 silêncio cortado, \(saved) a menos. ⌘Z desfaz.")
        default: String(localized: "\(result.count) silêncios cortados, \(saved) a menos. ⌘Z desfaz.")
        }
    }
}

extension EditorModel {
    var cuttingSilences: Bool { silenceProgress != nil }

    /// Mede a gravação uma vez (fala, ação, som da tela e tela mudando): com a medição guardada, o painel conta os silêncios na hora.
    /// Com `cut`, corta ao terminar.
    func measureSilences(cut: (minimum: Double, keepActivity: Bool)? = nil) {
        guard let info, !cuttingSilences, silenceMeasure == nil else { return }
        silenceProgress = 0
        silenceTask = Task {
            defer {
                silenceProgress = nil
                silenceTask = nil
            }
            do {
                let measure = try await SilenceCuts.measure(project, info: info, events: events) { value in
                    Task { @MainActor in
                        // Os avisos chegam de outra thread e podem chegar fora de ordem.
                        if let current = self.silenceProgress { self.silenceProgress = max(current, value) }
                    }
                }
                try Task.checkCancellation()
                silenceMeasure = measure
                if let cut {
                    dropGesture()
                    cutSilences(minimum: cut.minimum, keepActivity: cut.keepActivity)
                }
            } catch is CancellationError {
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    /// Corta os silêncios em que nada acontece; sem a medição (a pessoa cancelou a da abertura), mede antes. Desfazer volta tudo.
    func cutSilences(minimum: Double, keepActivity: Bool) {
        guard let measure = silenceMeasure else { return measureSilences(cut: (minimum, keepActivity)) }
        let cuts = SilenceCuts.unspared(measure.cuts(minimum: minimum, keepActivity: keepActivity), spared: sparedSilences)
        let hits = edits.cutsTouchingKeep(cuts), before = duration
        lastSilenceCut = nil
        if hits > 0, !change(named: "Cortar silêncios", { $0.cutSilences(cuts) }) {
            problem = String(localized: "Isso cortaria o vídeo inteiro; nada mudou.")
            return
        }
        lastSilenceCut = (hits, before - duration)
        Usage.silencesCut.post(["seconds": .number((before - duration).rounded())])
    }

    func restoreSilence(_ pause: TimeRange) {
        if let time = change(named: "Restaurar pausa", { $0.restoreSilence(pause) }) {
            sparedSilences.append((pause.start + pause.end) / 2)
            seek(to: time)
        }
    }

    func cancelSilenceCut() { silenceTask?.cancel() }

    /// Clicar num silêncio marcado na faixa Gravação: mantém ou devolve ao corte. Estado da janela, fora do desfazer.
    func toggleSilence(_ cut: TimeRange) { sparedSilences = SilenceCuts.toggling(cut, in: sparedSilences) }
}

/// Os silêncios que "Cortar silêncios" tiraria, marcados na faixa Gravação enquanto a aba Silêncios está à mostra: o tom
/// com listras na banda da onda sai no corte; o contorno tracejado fica. Clicar na banda troca um pelo outro. Por cima dos
/// trechos e abaixo das emendas.
struct SilenceMarks: View {
    let model: EditorModel
    let pps: Double
    let visible: CGRect
    let band: Double  // altura da banda da onda (`ClipsTrack.waveBand`)
    @AppStorage(EditorSilences.minimumKey) private var minimum = EditorSilences.minimumDefault
    @AppStorage(EditorSilences.keepsActivityKey) private var keepActivity = true
    @AppStorage(EditorInspector.shownKey) private var inspectorShown = true

    var body: some View {
        if inspectorShown, model.inspectorTab == .silences, model.inspectorItem == nil, let measure = model.silenceMeasure {
            let marks = model.edits.silenceMarks(measure.cuts(minimum: minimum, keepActivity: keepActivity), spared: model.sparedSilences)
                .flatMap { mark in mark.pieces.map { (cut: mark.cut, piece: $0, spared: mark.spared) } }
                .filter { $0.piece.end * pps >= visible.minX && $0.piece.start * pps <= visible.maxX }
            ZStack(alignment: .leading) {
                Color.clear
                ForEach(marks.indices, id: \.self) { n in
                    // Uma pausa curta na gravação longa ajustada à janela dá menos de 2 pt: fica com 4, para ver e clicar.
                    let width = max(marks[n].piece.duration * pps, 4)
                    SilenceMark(model: model, cut: marks[n].cut, spared: marks[n].spared)
                        .frame(width: width, height: band)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .offset(x: (marks[n].piece.start + marks[n].piece.duration / 2) * pps - width / 2)
                }
            }
        }
    }
}

private struct SilenceMark: View {
    let model: EditorModel
    let cut: TimeRange
    let spared: Bool
    @State private var hovering = false

    var body: some View {
        let shape = Design.shape(Design.Radius.small)
        let tint = Design.TrackColor.silence
        let text: LocalizedStringResource = spared ? "Este silêncio fica. Clique para cortá-lo." : "Este silêncio sai no corte. Clique para mantê-lo."
        shape
            .fill(tint.opacity(spared ? 0 : hovering ? 0.55 : 0.4))
            .overlay {
                if spared {
                    shape.strokeBorder(.black.opacity(0.5), lineWidth: hovering ? 3.5 : 3)
                    shape.strokeBorder(.white.opacity(0.9), style: StrokeStyle(lineWidth: hovering ? 2 : 1.5, dash: [4, 3]))
                } else {
                    Stripes().stroke(tint.opacity(hovering ? 1 : 0.85), lineWidth: 1.5).clipShape(shape)
                    shape.strokeBorder(tint, lineWidth: hovering ? 2.5 : 1.5)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { model.toggleSilence(cut) }
            .onHover { hovering = $0 }
            .clickable()
            .tooltip(text)
            .accessibilityElement()
            .accessibilityLabel(Text(text))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.toggleSilence(cut) }
    }
}

/// Listras diagonais, o sinal de "isto sai" dos editores.
struct Stripes: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for x in stride(from: rect.minX - rect.height, to: rect.maxX, by: 7) {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
        }
        return path
    }
}
