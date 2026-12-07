import SwiftUI

/// O slider padrão do Foca, em todo lugar (aprovado em 26/11/2026): o título à esquerda, o valor à direita num campo que se edita digitando, e o
/// `Slider` do sistema embaixo, na largura toda. Clique duplo no título volta ao padrão (`standard`). `editing` avisa o
/// começo e o fim de um arrasto ou de uma digitação: o editor junta tudo num desfazer só.
struct ValueSlider: View {
    enum Format: Equatable {
        case seconds           // 1,5 s
        case time              // 1:05.3, um instante do vídeo
        case percent           // 0...1 → 0–100%
        case relative(Double)  // 0...max → 0–100%
        case times             // 1,5×
        case degrees           // 135°
        case number(Int)       // casas decimais
        case names([LocalizedStringResource])  // um nome por passo inteiro (0, 1, 2…): o valor só se escolhe arrastando
    }

    let title: LocalizedStringResource
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: Format
    var step: Double? = nil
    let editing: (Bool) -> Void
    var standard: Double? = nil
    var mixed = false  // vários itens com valores diferentes: o campo mostra "—" e o slider o do primeiro

    @State private var draft = ""
    @FocusState private var typing: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(isEnabled ? .primary : .tertiary)  // travado, o título apaga junto com o slider
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { if let standard { set(standard) } }
                    .help(standard == nil ? Text(verbatim: "") : Text("Clique duplo volta ao padrão"))
                    .accessibilityHidden(true)
                Spacer(minLength: 6)
                if case .names = format {} else { field }
            }
            if case .names(let names) = format {
                // Níveis: o mesmo slider, com a faixa azul, preso nos pontos pelo `step` (o `step:` do sistema troca o
                // desenho no macOS 26 por um polegar em pílula sem a faixa), um ponto em cada nível e o nome embaixo.
                slider.overlay { levelDots(names.count) }
                levelNames(names)
            } else {
                slider
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityActions { if let standard { Button("Voltar ao padrão") { set(standard) } } }
    }

    private var slider: some View {
        Slider(value: Binding(get: { value }, set: set), in: range, onEditingChanged: editing)
            .labelsHidden()
            .tint(.accentColor)  // a parte cheia no azul do Foca
            .grabbable()
            .accessibilityLabel(title)
            .accessibilityValue(mixed ? String(localized: "Valores diferentes") : Self.text(value, format))
    }

    /// O valor num campo pequeno: mostra com a unidade; ao clicar, vira número para digitar. Enter ou sair do campo
    /// aplica (dentro da faixa), Esc desiste, ↑ e ↓ andam um passo.
    private var field: some View {
        TextField(String(localized: title), text: $draft)
            .textFieldStyle(.plain)
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundStyle(isEnabled ? .primary : .tertiary)
            .multilineTextAlignment(.trailing)
            .focused($typing)
            .frame(width: 52)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Design.Surface.well, in: Design.shape(Design.Radius.small))
            .overlay(Design.shape(Design.Radius.small).strokeBorder(typing ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 1.5))
            .focusedValue(\.typing, typing ? true : nil)  // digitando, ⌫ e as setas são do campo, não do vídeo
            .onAppear { draft = shown }
            .onChange(of: value) { if !typing { draft = shown } }
            .onChange(of: mixed) { if !typing { draft = shown } }
            // Digitando, só número: letras e outros símbolos não entram (o texto com a unidade só aparece fora do campo).
            .onChange(of: draft) { _, typed in
                guard typing else { return }
                let kept = Self.typeable(typed, format, negative: range.lowerBound < 0)
                if kept != typed { draft = kept }
            }
            .onChange(of: typing) { _, now in
                if now { draft = Self.editable(value, format) } else { commit() }
            }
            .onSubmit { typing = false }
            .onExitCommand {
                draft = shown
                typing = false
            }
            // Também a repetição da tecla segurada: segurar ↑ ou ↓ continua subindo ou descendo.
            .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
                nudge(press.key == .upArrow ? 1 : -1)
            }
            .clickable()
            .accessibilityLabel("\(String(localized: title)), valor")
    }

    /// Um ponto em cada nível sobre a faixa: claro na parte azul, cinza no resto; o do nível escolhido fica sob o polegar.
    private func levelDots(_ count: Int) -> some View {
        GeometryReader { geometry in
            // O meio do polegar nas pontas fica a meia largura dele (20 pt) da beira da faixa.
            let inset = 10.0, chosen = Int((value - range.lowerBound).rounded())
            ForEach(0..<count, id: \.self) { i in
                if i != chosen {
                    Circle()
                        .fill(i < chosen ? Color.white.opacity(0.7) : Color.secondary)
                        .frame(width: 4, height: 4)
                        .position(x: inset + (geometry.size.width - 2 * inset) * Double(i) / Double(max(count - 1, 1)),
                                  y: geometry.size.height / 2)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Os nomes dos níveis nas pontas e no meio, o escolhido em negrito; clicar num escolhe ele.
    private func levelNames(_ names: [LocalizedStringResource]) -> some View {
        HStack(spacing: 0) {
            ForEach(names.indices, id: \.self) { i in
                if i > 0 { Spacer(minLength: 4) }
                let chosen = Int(value.rounded()) == i
                Text(names[i])
                    .font(.system(size: 11, weight: chosen ? .semibold : .regular))
                    .foregroundStyle(!isEnabled ? .tertiary : chosen ? .primary : .secondary)
                    .lineLimit(1)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        editing(true)
                        set(range.lowerBound + Double(i))
                        editing(false)
                    }
                    .clickable()
            }
        }
        .accessibilityHidden(true)  // o slider já diz o nível
    }

    private func commit() {
        if let parsed = Self.parse(draft, format), parsed != value {
            editing(true)
            set(parsed)
            editing(false)
        }
        draft = shown
    }

    private var shown: String { mixed ? "—" : Self.text(value, format) }

    private func nudge(_ direction: Double) -> KeyPress.Result {
        set(value + direction * (step ?? Self.unit(format, range: range)))
        draft = Self.editable(value, format)
        return .handled
    }

    private func set(_ new: Double) {
        let clamped = min(max(new, range.lowerBound), range.upperBound)
        let snapped = step.map { Self.snapped(clamped, step: $0, in: range) } ?? clamped
        if snapped != value { value = snapped }
    }

    // MARK: Regras puras

    /// O valor como aparece: "31%", "1,5×", "0,25 s".
    nonisolated static func text(_ value: Double, _ format: Format) -> String {
        switch format {
        case .seconds: "\(value.formatted(.number.precision(.fractionLength(1...2)))) s"  // 0,25 s não vira 0,3
        case .time: formatTime(value)
        case .percent: value.formatted(.percent.precision(.fractionLength(0)))
        case .relative(let max): (value / max).formatted(.percent.precision(.fractionLength(0)))
        case .times: "\(value.formatted(.number.precision(.fractionLength(1))))×"
        case .degrees: "\(Int(value.rounded()))°"
        case .number(let places): value.formatted(.number.precision(.fractionLength(0...places)))
        case .names(let names): names.isEmpty ? "" : String(localized: names[min(max(Int(value.rounded()), 0), names.count - 1)])
        }
    }

    /// O número que o campo mostra ao começar a digitar: o do texto, sem a unidade.
    nonisolated static func editable(_ value: Double, _ format: Format) -> String {
        switch format {
        case .time: formatTime(value)
        case .percent: (value * 100).formatted(.number.precision(.fractionLength(0...1)))
        case .relative(let max): (value / max * 100).formatted(.number.precision(.fractionLength(0...1)))
        default: value.formatted(.number.precision(.fractionLength(0...2)))
        }
    }

    /// O que pode ficar no campo enquanto se digita: algarismos, uma vírgula ou ponto, o sinal de menos no começo (só se
    /// a faixa tem negativos) e, num instante do vídeo, os dois-pontos.
    nonisolated static func typeable(_ text: String, _ format: Format, negative: Bool) -> String {
        var kept = "", decimal = false
        for character in text {
            if character.isASCII, character.isNumber {
                kept.append(character)
            } else if character == "," || character == ".", !decimal {
                decimal = true
                kept.append(character)
            } else if character == ":", format == .time, !kept.contains(":") {
                kept.append(character)
                decimal = false  // os segundos depois dos dois-pontos podem ter a vírgula deles
            } else if character == "-", negative, kept.isEmpty {
                kept.append(character)
            }
        }
        return kept
    }

    /// O que a pessoa digitou, na unidade de `format`, com ou sem a unidade, vírgula ou ponto; nil se não é número.
    nonisolated static func parse(_ text: String, _ format: Format) -> Double? {
        let cleaned = text.replacingOccurrences(of: ",", with: ".")
            .filter { $0.isNumber || $0 == "." || $0 == "-" || $0 == ":" }
        if format == .time, cleaned.contains(":") {
            let parts = cleaned.split(separator: ":")
            guard parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1]) else { return nil }
            return minutes * 60 + seconds
        }
        guard let number = Double(cleaned) else { return nil }
        switch format {
        case .percent: return number / 100
        case .relative(let max): return number / 100 * max
        default: return number
        }
    }

    /// Um passo das setas quando não há `step`: 1 da unidade mostrada (1%, 1°) ou um centésimo da faixa.
    nonisolated static func unit(_ format: Format, range: ClosedRange<Double>) -> Double {
        switch format {
        case .percent: 0.01
        case .relative(let max): max / 100
        case .degrees: 1
        default: (range.upperBound - range.lowerBound) / 100
        }
    }

    /// Arredondado ao passo (sem a sobra de ponto flutuante) e dentro da faixa.
    nonisolated static func snapped(_ value: Double, step: Double, in range: ClosedRange<Double>) -> Double {
        let n = ((value - range.lowerBound) / step).rounded()
        let stepped = ((range.lowerBound + n * step) * 1e6).rounded() / 1e6
        return min(max(stepped, range.lowerBound), range.upperBound)
    }
}
