import AppKit
import SwiftUI

/// O que aparece na barra de menus: a foca parada; a bola do focinho acende quando a gravação
/// começa (contagem e salvamento); gravando, a bola acesa e o tempo.
/// O painel da barra de menus: o que gravar, o botão de gravar, as entradas e os atalhos do app.
struct MenuContent: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @AppStorage(SettingsKey.systemAudio) private var systemAudio = Settings.defaultSystemAudio
    @AppStorage(SettingsKey.microphone) private var microphone = ""
    @AppStorage(SettingsKey.camera) private var camera = ""
    @AppStorage(SettingsKey.recordsMac) private var recordsMac = Settings.defaultRecordsMac
    @AppStorage(SettingsKey.cameraOn) private var cameraOn = false
    @AppStorage(SettingsKey.microphoneOn) private var microphoneOn = false
    @AppStorage(SettingsKey.lastTarget) private var lastTarget = ""
    @State private var screenAccess = CGPreflightScreenCaptureAccess()
    @State private var contentHeight: CGFloat = 0
    @State private var picking: SourcePickerView.Kind?  // escolhendo tela ou janela pela prévia

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                // Contando e gravando, o clique na foca para e o botão direito abre um menu curto (StatusItem).
                switch model.session.state {
                case .idle:
                    if let picking {
                        SourcePickerView(kind: picking, sources: model.sources, selected: target) { chosen in
                            choose(chosen)
                            self.picking = nil
                        } back: { self.picking = nil } hover: { model.highlight($0) }
                    } else {
                        idle
                    }
                case .countingDown, .warmingUp, .recording:
                    EmptyView()  // o painel fecha quando a contagem começa
                case .finishing:
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Salvando a gravação…").foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
            }
            .padding(Design.Space.lg)
            Rectangle()
                .fill(Design.Surface.divider)
                .frame(height: 1)
                .padding(.horizontal, Design.Space.lg)
            VStack(spacing: 2) {
                if let update = model.updater.button {
                    MenuRow(title: update.title, systemImage: "arrow.down.circle.fill", hint: update.detail, accent: true) {
                        model.updater.update()
                    }
                }
                MenuRow(title: "Início", systemImage: "house") { dismissAnd { model.show(.home) } }
                MenuRow(title: "Permissões…", systemImage: "lock.shield") { dismissAnd { model.show(.permissions) } }
                MenuRow(title: "Ajustes…", systemImage: "gearshape", hint: "⌘,") {
                    dismissAnd { model.show(.settings) }
                }
                MenuRow(title: "Apoiar o Foca", systemImage: "heart") {
                    dismissAnd { NSWorkspace.shared.open(URL(string: "https://github.com/sponsors/rafaelcesartec")!) }
                }
                MenuRow(title: "Sair do Foca", systemImage: "power", hint: "⌘Q") { NSApp.terminate(nil) }
            }
            .padding(8)
        }
        .frame(width: 324)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(Design.shape(Design.Radius.panel).strokeBorder(Design.Surface.rim, lineWidth: 0.75).allowsHitTesting(false))
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        .background(FitPanelHeight(height: contentHeight))
        .onDisappear { model.highlight(nil) }  // painel fechado no meio de um hover
        .task {
            model.openWindow = openWindow
            picking = nil  // reaberto, o painel volta ao começo
            screenAccess = CGPreflightScreenCaptureAccess()
            await model.refreshSources()
        }
    }

    // MARK: Parado

    private var idle: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !screenAccess {
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill").foregroundStyle(.secondary)
                    Text("Permita a gravação de tela para começar.")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Permitir…") { dismissAnd { model.show(.permissions) } }
                        .clickable()
                        .controlSize(.small)
                }
                .padding(Design.Space.md)
                .background(Design.Surface.card, in: Design.shape(Design.Radius.tile))
                .overlay(Design.shape(Design.Radius.tile).strokeBorder(Design.Surface.rim, lineWidth: 0.5))
            }
            macCard
            deviceCard("Câmera", symbol: "camera", isOn: Binding(get: { active.camera }, set: { set(.camera, $0) }),
                       devices: model.sources.cameras, selection: $camera, missing: hasCamera ? nil : "Nenhuma câmera conectada")
            deviceCard("Microfone", symbol: "mic",
                       isOn: Binding(get: { microphoneOn && !model.sources.microphones.isEmpty }, set: { microphoneOn = $0 }),
                       devices: model.sources.microphones, selection: $microphone,
                       missing: model.sources.microphones.isEmpty ? "Nenhum microfone encontrado" : nil)
            VStack(spacing: 5) {
                Button { dismissAnd { model.start(target) } } label: {
                    HStack {
                        Label("Gravar", systemImage: "record.circle.fill")
                            .fontWeight(.medium)
                        Spacer()
                        if let hotKeyHint {
                            Text(hotKeyHint)
                                .font(.callout.monospacedDigit())
                                .opacity(0.75)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .prominentButtonStyle()
                .clickable()
                .controlSize(.large)
                .disabled(!screenAccess)
                .onHover { model.highlight($0 && active.mac ? target : nil) }  // mostra na tela o que vai ser gravado
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Fontes

    /// O que vai ser gravado do Mac e da câmera: nunca nenhum dos dois.
    private var active: (mac: Bool, camera: Bool) {
        Settings.inputs(mac: recordsMac, camera: cameraOn, hasCamera: hasCamera)
    }

    private var hasCamera: Bool { !model.sources.cameras.isEmpty }

    /// Desligar o Mac liga a câmera e vice-versa; sem câmera conectada, o Mac não desliga.
    private func set(_ input: Settings.Input, _ on: Bool) {
        let switches = Settings.switching(input, to: on, mac: active.mac, camera: active.camera)
        recordsMac = switches.mac
        cameraOn = switches.camera
    }

    private var macCard: some View {
        VStack(alignment: .leading, spacing: Design.Space.md) {
            // Sem câmera, o Mac não desliga: a chave nem aparece.
            SourceRow(title: "Mac", symbol: "display", isOn: Binding(get: { active.mac }, set: { set(.mac, $0) }),
                      canToggle: hasCamera) { EmptyView() }
            // O que não vale agora some (o Mac desligado, sem a permissão de gravar a tela), em vez de ficar apagado.
            Group {
                HStack(spacing: Design.Space.sm) {
                    displayTile
                    windowTile
                }
                .unavailable(!screenAccess)
                HStack {
                    Text("Som do Mac").font(.callout)
                    Spacer(minLength: 8)
                    Toggle("Som do Mac", isOn: $systemAudio)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                        .clickable()
                }
                .padding(.leading, 26)
            }
            .unavailable(!active.mac)
        }
        .sourceCard()
    }

    /// Câmera e microfone: o aparelho escolhido fica guardado quando a chave desliga.
    private func deviceCard(_ title: LocalizedStringResource, symbol: String, isOn: Binding<Bool>, devices: [CaptureSources.Device],
                            selection: Binding<String>, missing: LocalizedStringResource?) -> some View {
        let current = Settings.device(selection.wrappedValue, in: devices) ?? ""
        return SourceRow(title: title, symbol: symbol, isOn: isOn) {
            DeviceMenu(title: title, devices: devices, missing: missing,
                       selection: Binding(get: { current }, set: { selection.wrappedValue = $0 }))
            .unavailable(!isOn.wrappedValue)
        }
        .sourceCard()
        .unavailable(missing != nil)  // sem o aparelho conectado, o cartão inteiro some
    }

    /// "Tela integrada · câmera · microfone", "Safari — Página · microfone", "Só a câmera · microfone".
    private var summary: String {
        let inputs = [active.mac ? targetDescription : String(localized: "Só a câmera"),
                      active.mac && active.camera ? String(localized: "câmera") : nil,
                      microphoneOn && !model.sources.microphones.isEmpty ? String(localized: "microfone") : nil]
        return inputs.compactMap { $0 }.joined(separator: " · ")
    }

    private var displayTile: some View {
        let displays = model.sources.displays
        return Button {
            // Com um monitor só não há o que escolher.
            if displays.count > 1 { picking = .displays } else { choose(.display(displays.first?.id ?? CGMainDisplayID())) }
        } label: {
            ModeTile.Label(title: "Tela", systemImage: "display", selected: target.isDisplay)
        }
        .buttonStyle(.plain)
        .clickable()
    }

    private var windowTile: some View {
        Button { picking = .windows } label: {
            ModeTile.Label(title: "Janela", systemImage: "macwindow", selected: target.isWindow)
        }
        .buttonStyle(.plain)
        .clickable()
        .unavailable(model.sources.windows.isEmpty)
    }

    // MARK: Alvo

    private var target: CaptureTarget {
        _ = lastTarget  // lido só para o painel se redesenhar quando a escolha muda
        return model.lastTarget
    }

    /// Guarda a escolha e acende a borda por um instante, para mostrar o que foi escolhido.
    private func choose(_ target: CaptureTarget) {
        lastTarget = target.stored
        model.highlight(target, for: 1.5)
    }

    /// "Tela integrada", "Safari — Página".
    private var targetDescription: String {
        switch target {
        case .display(let id):
            return model.sources.displays.first { $0.id == id }?.name ?? String(localized: "Tela principal")
        case .window(let id):
            guard let w = model.sources.windows.first(where: { $0.id == id }) else { return String(localized: "Janela") }
            return w.title.isEmpty ? w.app : "\(w.app) — \(w.title)"
        case .camera:
            return String(localized: "Só a câmera")  // o painel só guarda tela ou janela
        }
    }

    private var hotKeyHint: String? { model.hotKeyActive ? HotKey.record.label : nil }

    // O painel não fecha sozinho depois de um clique num botão.
    private func dismissAnd(_ action: () -> Void) {
        if let panel = NSApp.keyWindow as? NSPanel { panel.orderOut(nil) }
        action()
    }
}

private extension CaptureTarget {
    var isDisplay: Bool { if case .display = self { true } else { false } }
    var isWindow: Bool { if case .window = self { true } else { false } }
}

/// Um cartão de fonte do painel (Mac, câmera, microfone).
private extension View {
    func sourceCard() -> some View {
        padding(Design.Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Design.Surface.card, in: Design.shape(Design.Radius.card))
            .overlay(Design.shape(Design.Radius.card).strokeBorder(Design.Surface.rim, lineWidth: 0.5))
    }
}

/// A linha de uma fonte: ícone, nome, o que escolher (o aparelho) e a chave de ligar.
private struct SourceRow<Choice: View>: View {
    let title: LocalizedStringResource
    let symbol: String
    @Binding var isOn: Bool
    var canToggle = true
    @ViewBuilder let choice: Choice

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Space.sm) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.callout)
                    .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 18)
                Text(title).font(.callout.weight(.medium)).fixedSize()
                Spacer(minLength: 8)
                Toggle(title, isOn: $isOn)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .clickable()
                    .unavailable(!canToggle)
            }
            // Na linha de baixo, do ícone à chave como os tiles Tela e Janela: o nome do aparelho não é cortado.
            if Choice.self != EmptyView.self { choice }
        }
    }
}

/// O aparelho escolhido numa pílula com a setinha, como os menus dos Ajustes do Sistema: parece botão sem o peso do seletor.
private struct DeviceMenu: View {
    let title: LocalizedStringResource
    let devices: [CaptureSources.Device]
    let missing: LocalizedStringResource?
    @Binding var selection: String
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        let shape = Design.shape(Design.Radius.small)
        Menu {
            Picker(title, selection: $selection) {
                ForEach(devices) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 6) {
                (devices.first { $0.id == selection }.map { Text(verbatim: $0.name) } ?? missing.map { Text($0) } ?? Text(verbatim: ""))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                if !devices.isEmpty { Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.secondary) }
            }
            .font(.callout)
            .padding(.horizontal, Design.Space.sm)
            .frame(maxWidth: .infinity, minHeight: 24)
            .background(hovering && isEnabled ? Design.Surface.cardHover : Design.Surface.card, in: shape)
            .overlay(shape.strokeBorder(Design.Surface.rim, lineWidth: 0.5))
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.5)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .clickable()
        .onHover { hovering = $0 }
        .accessibilityLabel(String(localized: "\(String(localized: title)): escolher o aparelho"))
    }
}

/// Um dos botões grandes de "o que gravar", como na barra de captura do macOS (⌘⇧5).
private enum ModeTile {
    struct Label: View {
        let title: LocalizedStringResource
        let systemImage: String
        let selected: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovering = false

        var body: some View {
            VStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 19, weight: .medium))
                    .frame(height: 22)
                Text(title).font(.caption.weight(.medium))
            }
            .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity, minHeight: 58)
            .selectableTile(selected: selected, hovering: hovering && isEnabled)
            .opacity(isEnabled ? 1 : 0.4)
            .onHover { inside in
                withAnimation(Design.snappy(reduceMotion)) { hovering = inside }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        }
    }
}

/// Linha de ação na base do painel, com realce suave ao passar o mouse.
private struct MenuRow: View {
    let title: LocalizedStringResource
    let systemImage: String
    var hint: String?
    var checked: Bool?  // linha que liga e desliga: a marca aparece ligada
    var accent = false  // na cor de destaque: o botão de atualizar
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        let shape = Design.shape(Design.Radius.clip)
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.callout)
                    .foregroundStyle(accent ? AnyShapeStyle(.tint) : hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .frame(width: 18)
                Text(title)
                    .font(.callout)
                    .foregroundStyle(accent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                Spacer()
                if let hint {
                    Text(hint)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if checked == true {
                    Image(systemName: "checkmark").font(.callout.weight(.semibold))
                }
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, Design.Space.md)
            .frame(height: 28)
            .background {
                if hovering { shape.fill(Design.Surface.cardHover) }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .clickable()
        .accessibilityValue(checked.map { $0 ? Text("ligado") : Text("desligado") } ?? Text(verbatim: ""))
        .onHover { inside in
            withAnimation(Design.snappy(reduceMotion)) { hovering = inside }
        }
    }
}

/// O painel da barra de menus cresce com o conteúdo, mas não encolhe sozinho: de parado para
/// gravando, sobrava espaço em volta. Ajusta a altura da janela ao conteúdo, com o topo fixo na barra.
struct FitPanelHeight: NSViewRepresentable {
    let height: CGFloat

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        let height = height
        // Depois do layout atual, para não mexer na janela no meio dele.
        DispatchQueue.main.async {
            guard let window = view.window, height > 0 else { return }
            let content = window.contentRect(forFrameRect: window.frame)
            guard abs(content.height - height) > 0.5 else { return }
            var frame = window.frameRect(forContentRect: CGRect(x: content.minX, y: content.maxY - height,
                                                                width: content.width, height: height))
            frame.origin.x = window.frame.minX
            window.setFrame(frame, display: true)
        }
    }
}
