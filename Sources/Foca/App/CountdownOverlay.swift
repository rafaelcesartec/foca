import AppKit
import SwiftUI

/// Número grande no centro da tela que está sendo gravada; sem número, um círculo animado enquanto a câmera liga.
/// Não captura cliques.
@MainActor
final class CountdownOverlay {
    private var window: NSWindow?
    private var display: CGDirectDisplayID?

    func show(_ number: Int?, on display: CGDirectDisplayID) {
        guard let screen = NSScreen.screen(for: display) ?? NSScreen.main else { return hide() }
        if window == nil || self.display != display {
            hide()
            // Sem `screen:`: com ele, o AppKit lê o retângulo relativo à tela e, numa tela externa, a janela cai fora dela.
            let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.ignoresMouseEvents = true
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            w.contentView = NSHostingView(rootView: CountdownView(number: number))
            w.orderFrontRegardless()
            window = w
            self.display = display
        }
        (window?.contentView as? NSHostingView<CountdownView>)?.rootView = CountdownView(number: number)
    }

    func hide() {
        window?.close()
        window = nil
        display = nil
    }
}

struct CountdownView: View {
    let number: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = false

    var body: some View {
        circle
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityLabel(number.map { Text("Começando em \($0)") } ?? Text("Começando a gravar"))
    }

    // Círculo escuro e número branco: aparece sobre qualquer fundo. O vidro numa janela sobreposta à tela não aparecia.
    private var circle: some View {
        ZStack {
            if let number {
                Text("\(number)")
                    .font(.system(size: 168, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(reduceMotion ? .opacity : .numericText(countsDown: true))
                    .animation(Design.snappy(reduceMotion), value: number)
            } else {
                // Sem contagem: o botão de gravar cresce e um anel gira, disfarçando a câmera ligando.
                Circle().trim(from: 0, to: 0.3)
                    .stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(started && !reduceMotion ? 360 : 0))
                    .animation(reduceMotion ? nil : .linear(duration: 0.7).repeatForever(autoreverses: false), value: started)
                    .padding(26)
                Circle().fill(.red)
                    .frame(width: 96, height: 96)
                    .scaleEffect(started || reduceMotion ? 1 : 0.4)
                    .animation(.spring(duration: 0.35, bounce: 0.3), value: started)
            }
        }
        .frame(width: 264, height: 264)
        .background(.black.opacity(0.62), in: Circle())
        .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1.5).padding(1))
        .shadow(color: .black.opacity(0.32), radius: 24, y: 8)
        .onAppear { started = true }
    }
}
