import AVFoundation
import SwiftUI

/// A montagem provisória toca sem alterar a agulha, o histórico ou o arquivo de edições.
struct CutPreview: View {
    let model: EditorModel
    @State private var player = AVPlayer()
    @State private var index = 0
    @State private var failure: String?
    @State private var ready = false
    @Environment(\.dismiss) private var dismiss

    nonisolated static func windows(_ ranges: [TimeRange], duration: Double) -> [TimeRange] {
        var removed = 0.0
        let end = duration - ranges.reduce(0) { $0 + $1.duration }
        return ranges.map { range in
            let seam = range.start - removed
            removed += range.duration
            return TimeRange(start: max(0, seam - 2), end: min(end, seam + 2))
        }
    }

    var body: some View {
        let windows = Self.windows(model.ranges, duration: model.duration)
        VStack(spacing: 12) {
            Text("Prévia do corte").font(.headline)
            ZStack {
                if let failure {
                    Text(failure).foregroundStyle(.secondary)
                } else if ready {
                    PlayerSurface(player: player)
                        .accessibilityLabel("Prévia do corte")
                } else {
                    ProgressView("Montando o vídeo")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                if windows.count > 1 {
                    Button("Anterior", systemImage: "chevron.left") { index -= 1 }
                        .labelStyle(.iconOnly).clickable().disabled(!ready || index == 0)
                    Text(verbatim: "\(index + 1) / \(windows.count)").monospacedDigit()
                    Button("Próximo", systemImage: "chevron.right") { index += 1 }
                        .labelStyle(.iconOnly).clickable().disabled(!ready || index + 1 >= windows.count)
                }
                Button("Repetir", systemImage: "arrow.clockwise") { play(windows) }
                    .clickable().disabled(!ready)
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction).clickable()
                Button(model.ranges.count > 1 ? LocalizedStringResource("Apagar seleção") : "Apagar trecho") {
                    player.pause()
                    dismiss()
                    model.deleteRange()
                }
                .prominentButtonStyle().clickable().disabled(!ready)
            }
        }
        .padding(16).frame(width: 560, height: 390)
        .task {
            guard let video = model.video else { return }
            do {
                var cut = model.edits
                try cut.retainSelection(model.ranges, keeping: false)
                let preview = try await video.making(cut, project: model.project)
                try Task.checkCancellation()
                player.replaceCurrentItem(with: preview.playerItem())
                player.isMuted = model.muted
                player.volume = Float(model.volume)
                ready = true
                play(windows)
            } catch is CancellationError {
            } catch { failure = error.localizedDescription }
        }
        .onChange(of: index) { play(windows) }
        .onDisappear { player.pause(); player.replaceCurrentItem(with: nil) }
    }

    private func play(_ windows: [TimeRange]) {
        guard let window = windows[safe: index], let item = player.currentItem else { return }
        player.pause()
        item.forwardPlaybackEndTime = CMTime(seconds: window.end, preferredTimescale: 60000)
        player.seek(to: CMTime(seconds: window.start, preferredTimescale: 60000), toleranceBefore: .zero, toleranceAfter: .zero)
        player.play()
    }
}
