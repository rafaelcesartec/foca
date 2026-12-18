import AVFoundation

extension EditorModel {
    func togglePlay() {
        endScrub()
        if player.rate != 0 {
            player.pause()
            playsUntil = nil
            clock.time = player.currentTime().seconds
        } else {
            playFromSkimmer()
            // Repetir com um intervalo: a reprodução fica nele, a partir do começo se a agulha estava fora.
            if loops, let range, !ranges.contains(where: { $0.contains(clock.time) }) { seek(to: range.start) }
            if clock.time >= duration - frameDuration / 2 { seek(to: 0) }
            player.rate = Float(playbackRate)
        }
        clock.isPlaying = player.rate != 0
        clock.rate = player.rate
    }

    /// Um clique passa para a próxima velocidade: 1×, 1,5×, 2× e de volta a 1×, então de 2× ao normal é um clique só.
    func cycleRate() {
        let rates = [1.0, 1.5, 2]
        playbackRate = rates[((rates.firstIndex(of: playbackRate) ?? rates.count - 1) + 1) % rates.count]
    }

    /// Espaço, L e J tocam a partir do skimmer, como no Final Cut; o player já está nele.
    private func playFromSkimmer() {
        if let s = clock.skim { clock.time = s; clock.skim = nil }
    }

    /// Anda `seconds` (negativo volta) a partir do cursor, pausando antes.
    func step(by seconds: Double) {
        endScrub()
        if player.rate != 0 { togglePlay() }
        seek(to: clock.time + seconds)
    }

    /// J, K e L, como nos editores profissionais: K pausa; L toca e, apertado de novo, acelera (2×, 4×, 8×); J faz o
    /// mesmo para trás, ou volta 1 s quando o vídeo não toca de trás para frente.
    func shuttle(_ direction: Int) {
        endScrub()
        guard direction != 0 else {
            if player.rate != 0 { togglePlay() }
            return
        }
        playFromSkimmer()
        let rate = player.rate
        let sameWay = rate != 0 && (rate > 0) == (direction > 0)
        if direction < 0, player.currentItem?.canPlayReverse != true { return step(by: -1) }
        if direction > 0, !sameWay, clock.time >= duration - frameDuration / 2 { seek(to: 0) }
        player.rate = Float(direction) * (sameWay ? min(abs(rate) * 2, 8) : Float(playbackRate))
        clock.isPlaying = true
        clock.rate = player.rate
    }

    /// Vai ao ponto de edição seguinte (ou anterior): começo e fim de trechos, zooms, frases e áudios.
    func seekToEdit(forward: Bool) {
        endScrub()
        if player.rate != 0 { togglePlay() }
        let points = edits.editPoints(), t = clock.time
        let target = forward ? points.first { $0 > t + 1e-3 } : points.last { $0 < t - 1e-3 }
        seek(to: target ?? (forward ? duration : 0))
    }

    /// Vai ao marcador seguinte (ou anterior); sem nenhum daquele lado, a agulha fica onde está.
    func seekToMarker(forward: Bool) {
        guard let target = edits.editedMarker(from: clock.time, forward: forward) else { return }
        endScrub()
        if player.rate != 0 { togglePlay() }
        seek(to: target)
    }

    func setTimelineZoom(_ zoom: Double) {
        timelineZoom = min(max(zoom, 1), max(timelineMaxZoom, 1))
    }

    /// Um quadro no fps de exportação, o mesmo do preview.
    var frameDuration: Double { 1 / Double(max(edits.export.fps, 1)) }
}
