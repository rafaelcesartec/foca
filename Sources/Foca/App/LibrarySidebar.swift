import SwiftUI

/// A barra lateral da página Início: Nova gravação, Início e Ajustes. Estreita (`compact`), só ícones.
struct LibrarySidebar: View {
    static let width: CGFloat = 220, compactWidth: CGFloat = 60

    let model: AppModel
    let compact: Bool

    var body: some View {
        VStack(spacing: Design.Space.xs) {
            NewRecordingButton(model: model, compact: compact)
                .padding(.bottom, Design.Space.md)
            row("Início", icon: "house", selected: !model.showsSettingsAtHome) { model.showsSettingsAtHome = false }
            Spacer(minLength: 0)
            row("Ajustes", icon: "gearshape", selected: model.showsSettingsAtHome) { model.showsSettingsAtHome = true }
        }
        .padding(Design.Space.md)
        .frame(width: compact ? Self.compactWidth : Self.width)
    }

    private func row(_ title: LocalizedStringResource, icon: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        SidebarRow(title: title, icon: icon, selected: selected, compact: compact, action: action)
    }
}

private struct SidebarRow: View {
    let title: LocalizedStringResource
    let icon: String
    let selected: Bool
    let compact: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        let shape = Design.shape(Design.Radius.tile)
        Button(action: action) {
            HStack(spacing: Design.Space.md) {
                Image(systemName: icon)
                    .frame(width: 20)
                    .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                if !compact {
                    Text(title).lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, Design.Space.md)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: compact ? .center : .leading)
            .background(selected ? AnyShapeStyle(.tint.opacity(0.14))
                        : hovering ? AnyShapeStyle(Design.Surface.cardHover) : AnyShapeStyle(.clear), in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .clickable()
        .onHover { inside in withAnimation(Design.snappy(reduceMotion)) { hovering = inside } }
        .tooltip(title, when: compact)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
