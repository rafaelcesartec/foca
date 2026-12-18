import SwiftUI

struct TimelineOverview: View {
    let model: EditorModel
    let viewport: TimelineViewport
    let pps: Double
    let markers: [Double]
    let scroll: (Double) -> Void
    @State private var dragging = false

    nonisolated static func offset(fraction: Double, width: Double, total: Double) -> Double {
        min(max(0, total - width), max(0, fraction * total - width / 2))
    }

    var body: some View {
        let total = max(1, model.duration * pps), rect = viewport.rect
        GeometryReader { geometry in
            let width = geometry.size.width, scale = width / total
            ZStack(alignment: .leading) {
                Capsule().fill(Design.Surface.well)
                Canvas { context, size in
                    var path = Path()
                    for t in markers { path.addRect(CGRect(x: t * pps * scale, y: 0, width: 2, height: size.height)) }
                    context.fill(path, with: .color(.orange))
                }
                Capsule().fill(Color.accentColor.opacity(0.35))
                    .overlay(Capsule().strokeBorder(Color.accentColor))
                    .frame(width: max(3, rect.width * scale))
                    .offset(x: rect.minX * scale)
                Rectangle().fill(Design.TrackColor.playhead).frame(width: 2)
                    .offset(x: model.clock.time * pps * scale)
            }
            .frame(height: 9).frame(height: 16).contentShape(Rectangle())
            .grabbable(dragging: dragging)
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                dragging = true
                scroll(Self.offset(fraction: value.location.x / max(width, 1), width: rect.width, total: total))
            }.onEnded { _ in dragging = false })
            .accessibilityElement()
            .accessibilityLabel("Visão geral da linha do tempo")
            .accessibilityValue(formatTime(rect.minX / max(pps, 1e-6)))
            .accessibilityAdjustableAction { direction in
                scroll(Self.offset(fraction: (rect.midX + (direction == .increment ? 1 : -1) * rect.width / 2) / total,
                                   width: rect.width, total: total))
            }
        }
        .frame(height: 16)
    }
}
