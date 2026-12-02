import AppKit
import AVFoundation
import SwiftUI

enum PermissionStatus {
    case granted, notDetermined, denied
}

enum Permission: String, CaseIterable, Identifiable {
    case screen, accessibility, microphone, camera
    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .screen: "Gravação de tela"
        case .accessibility: "Acessibilidade"
        case .microphone: "Microfone"
        case .camera: "Câmera"
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .screen: "Permite gravar a tela ou uma janela."
        case .accessibility: "Permite que o zoom acompanhe o texto que você digita."
        case .microphone: "Permite gravar a sua voz junto com a tela."
        case .camera: "Permite mostrar o seu rosto no vídeo."
        }
    }

    /// Cor do ícone, no estilo dos Ajustes do Sistema.
    var color: Color {
        switch self {
        case .screen: .purple
        case .accessibility: .blue
        case .microphone: .orange
        case .camera: .green
        }
    }

    var icon: String {
        switch self {
        case .screen: "rectangle.dashed.badge.record"
        case .accessibility: "keyboard"
        case .microphone: "mic"
        case .camera: "camera"
        }
    }

    private var pane: String {
        switch self {
        case .screen: "Privacy_ScreenCapture"
        case .accessibility: "Privacy_Accessibility"
        case .microphone: "Privacy_Microphone"
        case .camera: "Privacy_Camera"
        }
    }

    // Tela e acessibilidade não informam "ainda não perguntei"; lembramos se já pedimos uma vez.
    private var askedKey: String { "permissionAsked.\(rawValue)" }
    private var asked: Bool { UserDefaults.standard.bool(forKey: askedKey) }

    var status: PermissionStatus {
        switch self {
        case .screen: CGPreflightScreenCaptureAccess() ? .granted : (asked ? .denied : .notDetermined)
        case .accessibility: AXIsProcessTrusted() ? .granted : (asked ? .denied : .notDetermined)
        case .microphone: Self.status(of: .audio)
        case .camera: Self.status(of: .video)
        }
    }

    private static func status(of media: AVMediaType) -> PermissionStatus {
        switch AVCaptureDevice.authorizationStatus(for: media) {
        case .authorized: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    /// Pede a permissão quando o sistema ainda aceita pedir; senão abre o painel certo dos Ajustes.
    func requestOrOpenSettings() async {
        guard status == .notDetermined else { return openSettings() }
        UserDefaults.standard.set(true, forKey: askedKey)
        switch self {
        case .screen: _ = CGRequestScreenCaptureAccess()
        case .accessibility: _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        case .microphone: _ = await AVCaptureDevice.requestAccess(for: .audio)
        case .camera: _ = await AVCaptureDevice.requestAccess(for: .video)
        }
    }

    private func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}

struct PermissionsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var statuses: [Permission: PermissionStatus] = [:]

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    ForEach(Permission.allCases) { permission in
                        row(permission, status: statuses[permission] ?? permission.status)
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("O Foca precisa da sua permissão").font(.title3.weight(.semibold))
                        Text("Só a gravação de tela é obrigatória. As outras liberam recursos extras e podem ficar para depois.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 8)
                } footer: {
                    Text("Depois de permitir a gravação de tela, o macOS pode pedir para reabrir o Foca.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            HStack {
                Spacer()
                Button("Continuar") { dismiss() }
                    .prominentButtonStyle()
                    .clickable()
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled((statuses[.screen] ?? Permission.screen.status) != .granted)
            }
            .padding([.horizontal, .bottom], Design.Space.xl)
        }
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
        .windowCanvas()
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private func row(_ permission: Permission, status: PermissionStatus) -> some View {
        let iconShape = Design.shape(Design.Radius.track)
        let required = permission == .screen
        return HStack(spacing: 12) {
            Image(systemName: permission.icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(permission.color.gradient, in: iconShape)
                .overlay(iconShape.strokeBorder(.white.opacity(0.22), lineWidth: 0.5))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(permission.title).fontWeight(.medium)
                    Text(required ? "Obrigatória" : "Opcional")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(required ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 1.5)
                        .background(required ? AnyShapeStyle(.tint.opacity(0.14)) : AnyShapeStyle(Design.Surface.cardHover),
                                    in: Capsule())
                }
                Text(permission.detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if status == .granted {
                // Verde só no ícone: texto verde não tem contraste suficiente no modo claro.
                Label {
                    Text("Permitida").foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                }
            } else {
                Button(status == .notDetermined ? "Permitir" : "Abrir Ajustes") {
                    Task {
                        await permission.requestOrOpenSettings()
                        refresh()
                    }
                }
                .clickable()
            }
        }
        .padding(.vertical, 4)
    }

    private func refresh() {
        statuses = Dictionary(uniqueKeysWithValues: Permission.allCases.map { ($0, $0.status) })
    }
}
