import SwiftUI

/// Cor em matiz, saturação e brilho (0...1), como o seletor a mostra; ida e volta com "#RRGGBB".
struct HSB: Equatable {
    var hue: Double
    var saturation: Double
    var brightness: Double

    init(hue: Double, saturation: Double, brightness: Double) {
        (self.hue, self.saturation, self.brightness) = (hue, saturation, brightness)
    }

    /// "#RRGGBB", com ou sem o "#"; nil se não forem seis dígitos hexadecimais.
    init?(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = UInt32(digits, radix: 16) else { return nil }
        let (r, g, b) = (Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255)
        let top = max(r, g, b), spread = top - min(r, g, b)
        var hue = 0.0
        if spread > 0 {
            hue = switch top {
            case r: (g - b) / spread
            case g: 2 + (b - r) / spread
            default: 4 + (r - g) / spread
            }
            hue = (hue / 6).truncatingRemainder(dividingBy: 1)
            if hue < 0 { hue += 1 }
        }
        self.init(hue: hue, saturation: top > 0 ? spread / top : 0, brightness: top)
    }

    var hex: String {
        let h = min(max(hue, 0), 1) * 6, s = min(max(saturation, 0), 1), v = min(max(brightness, 0), 1)
        func channel(_ n: Double) -> Int {
            let k = (n + h).truncatingRemainder(dividingBy: 6)
            return Int(((v - v * s * max(0, min(k, 4 - k, 1))) * 255).rounded())
        }
        return String(format: "#%02X%02X%02X", channel(5), channel(3), channel(1))
    }
}

/// Seletor de cor livre: o quadrado de saturação e brilho, a barra de matiz e o campo hexadecimal. `hex` é a cor atual
/// ("#RRGGBB"); `editing` avisa o começo e o fim de um arrasto, para o editor juntá-lo num desfazer só.
struct CustomColorPicker: View {
    @Binding var hex: String
    let editing: (Bool) -> Void
    // O matiz fica aqui e não sai do `hex`: preto, branco e cinza não têm matiz, e arrastar por eles o perderia.
    @State private var color: HSB
    @State private var text: String
    @State private var dragging = false
    @FocusState private var typing: Bool

    private static let width: CGFloat = 220

    init(hex: Binding<String>, editing: @escaping (Bool) -> Void) {
        _hex = hex
        self.editing = editing
        let start = HSB(hex: hex.wrappedValue) ?? HSB(hue: 0, saturation: 0, brightness: 1)
        _color = State(initialValue: start)
        _text = State(initialValue: start.hex)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Space.md) {
            let hue = Color(hue: color.hue, saturation: 1, brightness: 1)
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [.white, hue], startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                marker(Color(hue: color.hue, saturation: color.saturation, brightness: color.brightness))
                    .offset(x: color.saturation * Self.width - 8, y: (1 - color.brightness) * 150 - 8)
            }
            .frame(width: Self.width, height: 150)
            .clipShape(Design.shape(Design.Radius.small))
            .gesture(drag { point in
                color.saturation = min(max(point.x / Self.width, 0), 1)
                color.brightness = 1 - min(max(point.y / 150, 0), 1)
            })
            .accessibilityElement()
            .accessibilityLabel("Saturação e brilho")

            ZStack(alignment: .leading) {
                LinearGradient(colors: (0...6).map { Color(hue: Double($0) / 6, saturation: 1, brightness: 1) },
                               startPoint: .leading, endPoint: .trailing)
                    .clipShape(Capsule())
                marker(hue).offset(x: color.hue * (Self.width - 16))
            }
            .frame(width: Self.width, height: 16)
            .gesture(drag { color.hue = min(max(($0.x - 8) / (Self.width - 16), 0), 1) })
            .accessibilityElement()
            .accessibilityLabel("Matiz")

            HStack {
                Text("Cor hexadecimal").font(.callout).foregroundStyle(.secondary)
                Spacer(minLength: Design.Space.sm)
                TextField("Cor hexadecimal", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .font(.callout.monospaced())
                    .frame(width: 84)
                    .focused($typing)
                    .focusedValue(\.typing, typing ? true : nil)  // o Return e as teclas soltas são do campo, não do vídeo
                    .onSubmit { text = color.hex }
            }
        }
        .padding(Design.Space.md)
        .onChange(of: color) {
            hex = color.hex
            if !typing { text = color.hex }
        }
        .onChange(of: text) {
            // Inválido não muda a cor; ao sair do campo, ele volta ao valor que vale.
            if typing, let typed = HSB(hex: text), typed.hex != color.hex { color = typed }
        }
        .onChange(of: typing) { if !typing { text = color.hex } }
        .onChange(of: hex) {  // mudou por fora (desfazer, o comando `foca`)
            if let outside = HSB(hex: hex), outside.hex != color.hex { color = outside }
            if !typing { text = hex }
        }
    }

    private func marker(_ fill: Color) -> some View {
        Circle()
            .fill(fill)
            .frame(width: 16, height: 16)
            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.4), radius: 1.5)
            .allowsHitTesting(false)
    }

    private func drag(_ move: @escaping (CGPoint) -> Void) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !dragging { dragging = true; editing(true) }
                move(value.location)
            }
            .onEnded { value in
                move(value.location)
                dragging = false
                editing(false)
            }
    }
}
