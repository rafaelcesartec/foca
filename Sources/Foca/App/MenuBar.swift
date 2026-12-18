import AppKit
import SwiftUI

/// O painel da foca, da escolha das fontes até o fim da gravação.
struct MenuContent: View {
    let model: AppModel
    var dismiss: () -> Void = {}
    @AppStorage(SettingsKey.systemAudio) private var systemAudio = Settings.defaultSystemAudio
    @AppStorage(SettingsKey.microphone) private var microphone = ""
    @AppStorage(SettingsKey.camera) private var camera = ""
    @AppStorage(SettingsKey.recordsMac) private var recordsMac = Settings.defaultRecordsMac
    @AppStorage(SettingsKey.cameraOn) private var cameraOn = false
    @AppStorage(SettingsKey.microphoneOn) private var microphoneOn = false
    @AppStorage(SettingsKey.lastTarget) private var lastTarget = ""
    @AppStorage(SettingsKey.countdown) private var countdown = Settings.defaultCountdown
    @AppStorage(SettingsKey.maximumQuality) private var maximumQuality = false
    @AppStorage(SettingsKey.showsFoca) private var showsFoca = false
    private let screenAccess = CGPreflightScreenCaptureAccess()
    @State private var contentHeight: CGFloat = 0
    @State private var picking: SourcePickerView.Kind?
    // A consulta do painel aberto, que a prévia da escolha reaproveita; solta ao fechar.
    @State private var snapshot: CaptureSources.Snapshot?
    @State private var sourcesReady = false

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch model.session.state {
                case .idle:
                    if let picking {
                        SourcePickerView(kind: picking, sources: model.sources, selected: target) { chosen in
                            choose(chosen)
                            self.picking = nil
                        } back: { self.picking = nil } hover: { model.highlight($0) }
                    } else {
                        setup
                    }
                case .recording:
                    RecordingControls(model: model, dismiss: dismiss)
                case .countingDown, .warmingUp:
                    Button("Cancelar gravação", systemImage: "xmark.circle") { dismiss(); model.cancel() }
                        .controlSize(.large).clickable()
                case .finishing:
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("Salvando a gravação…")
                    }
                }
            }
            .padding(Design.Space.lg)
            if picking == nil { footer }
        }
        .frame(width: 352)
        .fixedSize(horizontal: false, vertical: true)
        .background(Design.Surface.panel.opacity(0.72))
        .overlay(Design.shape(Design.Radius.panel).strokeBorder(Design.Surface.rim, lineWidth: 0.75).allowsHitTesting(false))
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        .background(FitPanelHeight(height: contentHeight))
        .onDisappear {
            model.highlight(nil)
            snapshot = nil
            sourcesReady = false
        }
        // Gravando não há o que escolher: sem consultar telas e janelas nem fotografar a tela.
        .task(id: model.session.state == .idle) {
            guard model.session.state == .idle else { return }
            sourcesReady = false
            let loaded = await model.refreshSources()
            guard !Task.isCancelled else { return }
            snapshot = loaded
            sourcesReady = true
        }
    }

    private var setup: some View {
        let selected = target
        return VStack(spacing: 13) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high).frame(width: 30, height: 30)
                    .accessibilityHidden(true)
                Text("Nova gravação").font(.system(size: 15, weight: .semibold))
                Spacer(minLength: 2)
                Menu {
                    Picker("Contagem regressiva", selection: $countdown) {
                        ForEach(Settings.countdownOptions, id: \.self) { Text($0 == 0 ? "Sem contagem" : "\($0) segundos").tag($0) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "timer")
                        if countdown > 0 { Text("\(countdown) s").monospacedDigit() }
                        Image(systemName: "chevron.down").font(.caption2.bold())
                    }
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 10).frame(height: 27)
                    .background(Design.Surface.card, in: Capsule())
                    .contentShape(Capsule()).accessibilityElement(children: .combine)
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).clickable()
                .help("Contagem regressiva")
                .accessibilityLabel("Contagem regressiva")
                .accessibilityValue(countdown == 0 ? Text("Sem contagem") : Text("\(countdown) segundos"))
            }
            if !screenAccess {
                HStack {
                    Text("Permita a gravação de tela para começar.").fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Permitir…") { dismiss(); model.show(.permissions) }.clickable()
                }
            } else {
                VStack(spacing: Design.Space.md) {
                    HStack(spacing: Design.Space.sm) {
                        mode("Tela", "display", selected: active.mac && kind == .displays) {
                            if model.sources.displays.count > 1 { picking = .displays }
                            else { choose(.display(model.sources.displays.first?.id ?? CGMainDisplayID())) }
                        }
                        mode("Janela", "macwindow", selected: active.mac && kind == .windows) { picking = .windows }
                        if hasCamera {
                            mode("Só a câmera", "person.crop.rectangle", selected: !active.mac) { set(.mac, false) }
                        }
                    }
                    if active.mac {
                        Button { picking = kind } label: {
                            CaptureSummary(target: selected, sources: model.sources, snapshot: snapshot, ready: sourcesReady)
                        }
                        .buttonStyle(.plain).clickable()
                        .onHover { model.highlight($0 ? selected : nil) }
                    }
                }
            }
            VStack(spacing: 0) {
                if hasCamera {
                    OptionRow(title: "Câmera", symbol: "video.fill", color: .blue, devices: model.sources.cameras,
                              selection: $camera, isOn: Binding(get: { active.camera }, set: { set(.camera, $0) }))
                }
                if !model.sources.microphones.isEmpty {
                    if hasCamera { divider }
                    OptionRow(title: "Microfone", symbol: "mic.fill", color: .purple, devices: model.sources.microphones,
                              selection: $microphone, isOn: $microphoneOn)
                }
                if active.mac {
                    if hasCamera || !model.sources.microphones.isEmpty { divider }
                    OptionRow(title: "Som do Mac", symbol: "speaker.wave.2.fill", color: .teal, isOn: $systemAudio)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 2)
            .background(Design.Surface.card, in: Design.shape(Design.Radius.card))

            if screenAccess && active.mac {
                VStack(spacing: 0) {
                    OptionRow(title: "Qualidade máxima", symbol: "sparkles", color: .orange, isOn: $maximumQuality)
                        .help("Preserva mais detalhes da tela ou janela. A gravação e o MP4 ocupam mais espaço.")
                    if selected.isDisplay {
                        divider
                        OptionRow(title: "Mostrar janelas do Foca", symbol: "macwindow.on.rectangle", color: .indigo,
                                  isOn: $showsFoca)
                            .help("Mostrar as janelas do Foca na gravação")
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 2)
                .background(Design.Surface.card, in: Design.shape(Design.Radius.card))
            }

            Button {
                dismiss()
                model.start(selected, confirmedMac: active.mac)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "record.circle.fill").font(.title3)
                    Text("Gravar").font(.headline)
                    Spacer()
                    if model.hotKeyActive { Text(verbatim: HotKey.record.label).font(.callout).opacity(0.85) }
                }
                .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 30)
            }
            .controlSize(.large).prominentButtonStyle().clickable()
            .disabled(!screenAccess || (!recordsMac && !sourcesReady))
            .onHover { model.highlight($0 && active.mac ? selected : nil) }
        }
    }

    private var divider: some View {
        Design.Surface.divider.frame(height: 1).padding(.leading, 40)
    }

    private func mode(_ title: LocalizedStringResource, _ symbol: String, selected: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 19, weight: .medium)).frame(height: 22)
                Text(title).font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .background(selected ? AnyShapeStyle(.tint.opacity(0.14)) : AnyShapeStyle(Design.Surface.card),
                        in: Design.shape(Design.Radius.tile))
            .overlay { if selected { Design.shape(Design.Radius.tile).strokeBorder(.tint, lineWidth: 1.5) } }
            .contentShape(Design.shape(Design.Radius.tile))
        }
        .chromeButton(active: selected).clickable()
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var footer: some View {
        VStack(spacing: 5) {
            Design.Surface.divider.frame(height: 1)
            if model.session.state == .idle, let update = model.updater.button {
                Button {
                    model.updater.update()
                } label: {
                    HStack {
                        Label(update.title, systemImage: "arrow.down.circle.fill")
                        Spacer()
                        Text(update.detail)
                    }.padding(.horizontal, 8)
                }
                .chromeButton(active: true).clickable()
            }
            HStack(spacing: 6) {
                Button { dismiss(); model.show(.home) } label: {
                    Label("Início", systemImage: "house").padding(.horizontal, 7)
                }.chromeButton().clickable()
                Spacer()
                Button { dismiss(); model.show(.settings) } label: {
                    Label("Ajustes", systemImage: "gearshape").padding(.horizontal, 7)
                }.chromeButton().clickable().keyboardShortcut(",")
                Menu {
                    Button("Permissões…", systemImage: "lock.shield") { dismiss(); model.show(.permissions) }
                    Button("Apoiar o Foca", systemImage: "heart") {
                        dismiss()
                        NSWorkspace.shared.open(URL(string: "https://foca.rafaelcesar.com/donate/")!)
                    }
                    Divider()
                    Button("Sair do Foca", systemImage: "power") { NSApp.terminate(nil) }.keyboardShortcut("q")
                } label: {
                    Label("Mais", systemImage: "ellipsis.circle").labelStyle(.iconOnly).frame(width: 28, height: 28)
                }
                .menuStyle(.button).menuIndicator(.hidden).chromeButton().clickable().help("Mais")
            }
            .font(.callout.weight(.medium))
        }
        .padding(.horizontal, 12).padding(.bottom, 6)
    }

    private var active: (mac: Bool, camera: Bool) {
        Settings.inputs(mac: recordsMac, camera: cameraOn, hasCamera: hasCamera)
    }
    private var hasCamera: Bool { !model.sources.cameras.isEmpty }

    private func set(_ input: Settings.Input, _ on: Bool) {
        let switches = Settings.switching(input, to: on, mac: active.mac, camera: active.camera)
        recordsMac = switches.mac
        cameraOn = switches.camera
    }

    private var target: CaptureTarget {
        _ = lastTarget
        return model.savedTarget ?? .display(CGMainDisplayID())
    }

    private var kind: SourcePickerView.Kind {
        if case .window = target { return .windows }
        return .displays
    }

    private func choose(_ target: CaptureTarget) {
        set(.mac, true)
        lastTarget = target.stored
        model.highlight(target, for: 1.5)
    }
}

private struct OptionRow: View {
    let title: LocalizedStringResource
    let symbol: String
    let color: Color
    var devices: [CaptureSources.Device] = []
    var selection: Binding<String> = .constant("")
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(isOn ? color.gradient : Color.secondary.gradient, in: Design.shape(8))
                .accessibilityHidden(true)
            if isOn, let current = Settings.device(selection.wrappedValue, in: devices) {
                Menu {
                    Picker(title, selection: Binding(get: { current }, set: { selection.wrappedValue = $0 })) {
                        ForEach(devices) { Text(verbatim: $0.name).tag($0.id) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(title).fontWeight(.medium)
                            Image(systemName: "chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
                        }
                        Text(verbatim: devices.first { $0.id == current }?.name ?? "")
                            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).clickable()
                .accessibilityValue(devices.first { $0.id == current }?.name ?? "")
                .accessibilityLabel(String(localized: "\(String(localized: title)): escolher o aparelho"))
            } else {
                Text(title).fontWeight(.medium)
                Spacer(minLength: 0)
            }
            Toggle(title, isOn: $isOn).toggleStyle(.switch).labelsHidden().controlSize(.small).clickable()
        }.frame(minHeight: devices.isEmpty ? 45 : 52)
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
