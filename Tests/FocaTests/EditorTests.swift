import AppKit
import AVFoundation
import Foundation
import SwiftUI
import Testing
@testable import Foca

private func range(_ a: Double, _ b: Double) -> TimeRange { TimeRange(start: a, end: b) }
private func zoom(_ a: Double, _ b: Double, manual: Bool = false) -> ZoomSegment {
    ZoomSegment(start: a, end: b, x: 0.5, y: 0.5, manual: manual)
}

@Test func dividirCriaDoisTrechosEncostados() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    let split = edits.split(atEdited: 4)
    #expect(split)
    #expect(edits.keep == [range(0, 4), range(4, 10)])
    #expect(edits.clipEditedStarts == [0, 4])
    let nearEdge = edits.split(atEdited: 4.05)
    let outside = edits.split(atEdited: 12)
    #expect(!nearEdge && !outside)
    #expect(Timeline(keep: edits.keep).duration == 10)
}

@Test func emendaNovaNasceEmCorteSecoEAsAntigasFicam() {
    var edits = Edits(keep: [range(0, 10), range(20, 30)], zoom: [])
    edits.setTransition(1, .dissolve, duration: 0.7)
    edits.split(atEdited: 4)  // 0–4 | 4–10 (encosta) | 20–30: a transição segue no trecho que começa na mesma emenda
    #expect(edits.keep.map(\.transition) == [.none, .none, .dissolve] && edits.keep[2].transitionDuration == 0.7)
    edits.cut([range(1, 2)])  // o corte abre uma emenda nova no meio do primeiro trecho
    #expect(edits.keep.map(\.transition) == [.none, .none, .none, .dissolve])
    let copy = edits.duplicateClip(3)  // a cópia do trecho com transição: a emenda entre os dois é nova
    #expect(copy == 4 && edits.keep.map(\.transition) == [.none, .none, .none, .dissolve, .none])
    edits.delete([.clip(3)])  // o 20–30 some: a emenda que sobra, entre o 4–10 e a cópia, é nova
    #expect(edits.keep.map(\.transition) == [.none, .none, .none, .none])
}

@Test func usarEmTodasCopiaTipoEDuracaoSoParaEmendasDeVerdade() {
    var edits = Edits(keep: [range(0, 2), range(5, 6), range(6, 7), range(9, 10)], zoom: [])  // 6–7 encosta no de antes
    edits.setTransition(3, .fadeBlack, duration: 0.9)
    edits.useTransitionEverywhere(from: 3)
    #expect(edits.keep.map(\.transition) == [.none, .fadeBlack, .none, .fadeBlack])
    #expect(edits.keep.map(\.transitionDuration) == [0.5, 0.9, 0.5, 0.9])
    edits.setTransition(0, .dissolve)  // o primeiro trecho e o que encosta não têm emenda
    edits.setTransition(2, .dissolve)
    edits.setTransition(1, duration: 5)  // a duração fica no máximo
    #expect(edits.keep.map(\.transition) == [.none, .fadeBlack, .none, .fadeBlack] && edits.keep[1].transitionDuration == TimeRange.longestTransition)
}

@Test func apagarTrechoViraCorteMasSobraUm() {
    var edits = Edits(keep: [range(0, 4), range(4, 10)], zoom: [])
    edits.delete([.clip(0)])
    #expect(edits.keep == [range(4, 10)])
    #expect(edits.clipEditedStarts == [0])
    edits.delete([.clip(0)])
    #expect(edits.keep == [range(4, 10)])
}

@Test func trechoSoFicaComOsSelecionadosNaOrdemQueTocam() {
    var edits = Edits(keep: [range(10, 14), range(0, 4), range(20, 26)], zoom: [])  // tocam fora da ordem da gravação
    edits.sounds = [MediaClip(file: "m.mp3", start: 5, length: 2)]  // sobre o 0–4 (no vídeo editado, de 4 a 8)
    let excerpt = edits.excerpt(clips: [2, 0])
    #expect(excerpt.keep == [range(10, 14), range(20, 26)])
    #expect(Timeline(keep: excerpt.keep).duration == 10)
    #expect(excerpt.sounds[0].start == 4)  // o trecho de antes dela ficou, o dela saiu: a música vai para o ponto do corte
    #expect(edits.excerpt(clips: []) == edits && edits.excerpt(clips: [0, 7]) == edits)
    #expect(edits.keep.count == 3)  // o original não muda
}

@Test func trechoPeloTempoEditadoDivideNasPontasECorta() throws {
    let edits = Edits(keep: [range(0, 10), range(20, 30)], zoom: [])
    let middle = try edits.excerpt(fromEdited: 4, to: 14)  // 4–10 do primeiro e 20–24 do segundo
    #expect(middle.keep == [range(4, 10), range(20, 24)])
    #expect(Timeline(keep: middle.keep).duration == 10)
    let whole = try edits.excerpt(fromEdited: 0, to: 20)
    #expect(whole.keep == edits.keep)
    let nearEdge = try edits.excerpt(fromEdited: 0.05, to: 9.95)  // pontas coladas na emenda: o trecho entra inteiro
    #expect(nearEdge.keep == [range(0, 10)])
}

@Test func trechoPeloTempoEditadoComIntervaloInvalidoDaErro() {
    let edits = Edits(keep: [range(0, 10)], zoom: [])
    #expect(throws: FocaError.self) { try edits.excerpt(fromEdited: 5, to: 5) }
    #expect(throws: FocaError.self) { try edits.excerpt(fromEdited: 6, to: 5) }
    #expect(throws: FocaError.self) { try edits.excerpt(fromEdited: -1, to: 5) }
    #expect(throws: FocaError.self) { try edits.excerpt(fromEdited: 5, to: 11) }
    #expect(throws: FocaError.self) { try edits.excerpt(fromEdited: 0.02, to: 0.08) }  // cai dentro de um trecho sem dividi-lo
}

@Test func apararNaoPassaDaGravacaoNemDoMinimo() {
    var edits = Edits(keep: [range(0, 3), range(5, 10)], zoom: [])
    edits.trimClip(0, start: 1, duration: 10)
    edits.trimClip(1, end: 8, duration: 10)
    #expect(edits.keep == [range(1, 3), range(5, 8)])
    edits.trimClip(0, start: -5, duration: 10)
    edits.trimClip(1, end: 50, duration: 10)
    #expect(edits.keep == [range(0, 3), range(5, 10)])
    edits.trimClip(0, start: 9, duration: 10)  // não passa do fim do próprio trecho
    #expect(edits.keep[0] == range(3 - Edits.minClip, 3))
}

@Test func apararJuncaoInternaAbreEFechaOBuraco() {
    var edits = Edits(keep: [range(0, 4), range(6, 10)], zoom: [])
    edits.trimClip(0, end: 6, duration: 10)          // o primeiro cresce até encostar no segundo
    #expect(Timeline(keep: edits.keep).keep == [range(0, 10)])
    edits.trimClip(1, start: 8, duration: 10)        // e o segundo abre um buraco de volta, no meio do vídeo
    #expect(edits.keep == [range(0, 6), range(8, 10)])
}

@Test func apararEmpurraMidiaQueVemDepois() {
    var edits = Edits(keep: [range(0, 4), range(6, 10)], zoom: [])
    edits.sounds = [MediaClip(file: "a.mp3", start: 1, length: 1), MediaClip(file: "b.mp3", start: 5, length: 1)]
    edits.trimClip(0, end: 5, duration: 10)          // o primeiro trecho ganha 1 s
    #expect(edits.sounds.map(\.start) == [1, 6])
    edits.trimClip(1, start: 7, duration: 10)        // o segundo perde 1 s no começo, onde está o "b"
    #expect(edits.sounds.map(\.start) == [1, 5])
}

@Test func apararTrechoAceleradoEmpurraAMidiaNoTempoEditado() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 4, speed: 2), range(4, 8)], zoom: [])
    edits.sounds = [clip(3)]
    edits.trimClip(0, end: 2, duration: 10)             // o trecho passa de 2 s para 1 s editado
    #expect(edits.sounds.map(\.start) == [2])
}

@Test func duplicarTrechoInsereCopiaLogoDepoisEEmpurraMidia() {
    var edits = Edits(keep: [range(0, 2), range(5, 8)], zoom: [])
    edits.sounds = [clip(1), clip(3)]
    let copy = edits.duplicateClip(0)
    #expect(copy == 1)
    #expect(edits.keep == [range(0, 2), range(0, 2), range(5, 8)])
    #expect(edits.sounds.map(\.start) == [1, 5])       // o que estava depois do trecho anda 2 s
    #expect(Timeline(keep: edits.keep).duration == 7)
}

@Test func mudarVelocidadeEmpurraAMusicaQueVemDepois() {
    var edits = Edits(keep: [range(0, 4), range(4, 8)], zoom: [])
    edits.sounds = [clip(5)]
    edits.setSpeed(0, 2)                                // o primeiro trecho passa de 4 s para 2 s
    #expect(Timeline(keep: edits.keep).duration == 6)
    #expect(edits.sounds.map(\.start) == [3])
    edits.setSpeed(0, 3)                                // fora da lista: nada muda
    #expect(edits.keep[0].speed == 2 && edits.sounds.map(\.start) == [3])
}

@Test func mudarVelocidadeMantemOSomSobreOMesmoPontoDoConteudo() {
    var edits = Edits(keep: [range(0, 4)], zoom: [])
    edits.sounds = [clip(3)]
    edits.setSpeed(0, 2)
    #expect(edits.sounds.map(\.start) == [1.5])
    edits.setSpeed(0, 0.5)                              // de 2 s para 8 s: o som vai de 1,5 s para 6 s
    #expect(edits.sounds.map(\.start) == [6])
}

@Test func moverTrechoMudaAOrdemENaoMoveMidia() {
    var edits = Edits(keep: [range(0, 2), range(4, 6), range(8, 9)], zoom: [])
    edits.sounds = [clip(3)]
    let first = edits.moveClip(2, to: 0)               // o último vai para o começo
    #expect(first == 0 && edits.keep == [range(8, 9), range(0, 2), range(4, 6)])
    let last = edits.moveClip(0, to: 3)                // e volta para o fim
    #expect(last == 2)
    #expect(edits.keep == [range(0, 2), range(4, 6), range(8, 9)])
    #expect(edits.sounds.map(\.start) == [3])
}

@Test func soltarTrechoCaiNaJuncaoMaisPerto() {
    let edits = Edits(keep: [range(0, 2), range(4, 6), range(8, 9)], zoom: [])  // junções em 0, 2, 4 e 5
    #expect(edits.clipJunction(nearest: 0.4) == 0)
    #expect(edits.clipJunction(nearest: 2.9) == 1)
    #expect(edits.clipJunction(nearest: 4.6) == 3)
}

@Test func dividirTrechoDuplicadoDivideACopiaDoCursor() {
    var edits = Edits(keep: [range(0, 4), range(0, 4)], zoom: [])
    let split = edits.split(atEdited: 5)                // 1 s dentro da segunda cópia
    #expect(split && edits.keep == [range(0, 4), range(0, 1), range(1, 4)])
}

@Test func dividirTrechoAceleradoMantemAVelocidadeNasDuasMetades() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 10, speed: 2)], zoom: [])
    let split = edits.split(atEdited: 2)
    #expect(split && edits.keep == [TimeRange(start: 0, end: 4, speed: 2), TimeRange(start: 4, end: 10, speed: 2)])
    #expect(Timeline(keep: edits.keep).duration == 5)
}

// Um pedaço de 1 s a 48 kHz que começa em 10 s; a amostra k vale k, para dar para conferir a ordem.
private let pedacoDeSom = AudioScrubber.Chunk(start: 10, left: (0..<48_000).map(Float.init), right: (0..<48_000).map { -Float($0) })

@Test func scrubParaFrenteDevolveAsAmostrasEmOrdem() throws {
    let grao = try #require(AudioScrubber.grain(from: pedacoDeSom, at: 10.5, forward: true))
    #expect(grao.left.count == 3_840 && grao.right.count == 3_840)  // 80 ms a 48 kHz
    #expect(grao.left[1_000] == 25_000 && grao.left[1_001] == 25_001)
    #expect(grao.right[1_000] == -25_000)
}

@Test func scrubParaTrasDevolveAsAmostrasInvertidas() throws {
    let grao = try #require(AudioScrubber.grain(from: pedacoDeSom, at: 10.5, forward: false))
    // o grão cobre [10,42 s; 10,5 s] e toca do fim para o começo: a amostra do meio de um é a do meio do outro
    #expect(grao.left[1_000] == 20_160 + 3_840 - 1_000 - 1)
    #expect(grao.left[1_000] > grao.left[1_001])
    #expect(grao.right[1_000] == -grao.left[1_000])
}

@Test func scrubForaDoPedacoNaoToca() {
    #expect(AudioScrubber.grain(from: pedacoDeSom, at: 9.9, forward: true) == nil)
    #expect(AudioScrubber.grain(from: pedacoDeSom, at: 10.97, forward: true) == nil)  // o grão passa do fim
    #expect(AudioScrubber.grain(from: pedacoDeSom, at: 10.03, forward: false) == nil)  // o grão começa antes
}

@Test func scrubTemFadeNasPontasParaNaoEstalar() throws {
    let cheio = AudioScrubber.Chunk(start: 0, left: .init(repeating: 1, count: 48_000), right: .init(repeating: 1, count: 48_000))
    for forward in [true, false] {
        let grao = try #require(AudioScrubber.grain(from: cheio, at: 0.5, forward: forward))
        #expect(grao.left.first == 0 && grao.left.last == 0 && grao.right.first == 0 && grao.right.last == 0)
        #expect(grao.left[1_920] == 1)  // o meio fica intacto
    }
}

@Test func zoomEmCorteSomeEOResteVaiParaOTempoEditado() {
    let edits = Edits(keep: [range(0, 4), range(6, 10)], zoom: [zoom(3, 7), zoom(4.5, 5.5), zoom(8, 9)])
    #expect(edits.zoomEditedPieces(0) == [range(3, 5)])  // as duas pontas se encontram no corte
    let cutInside = Edits(keep: [range(0, 4), range(6, 10)], zoom: [zoom(3, 5)])
    #expect(cutInside.zoomEditedPieces(0) == [range(3, 4)])
    #expect(edits.zoomEditedPieces(1).isEmpty)
    #expect(edits.zoomEditedPieces(2) == [range(6, 7)])
    // Trechos encostados (depois de "Dividir") não partem o zoom.
    let split = Edits(keep: [range(0, 4), range(4, 10)], zoom: [zoom(3, 5)])
    #expect(split.zoomEditedPieces(0) == [range(3, 5)])
}

@Test func moverZoomNaoInvadeVizinhosEMarcaManual() {
    var edits = Edits(keep: [range(0, 20)], zoom: [zoom(0, 2), zoom(5, 7), zoom(10, 12)])
    edits.zoom[1].pans = [.init(t: 6, x: 0.2, y: 0.2)]
    edits.moveZoom(1, toStart: 6, duration: 20)
    #expect(edits.zoom[1].start == 6 && edits.zoom[1].end == 8)
    #expect(edits.zoom[1].pans[0].t == 7)
    #expect(edits.zoom[1].manual && !edits.zoom[0].manual)
    edits.moveZoom(1, toStart: 9.5, duration: 20)
    #expect(edits.zoom[1].start == 8 && edits.zoom[1].end == 10)
    edits.moveZoom(1, toStart: -3, duration: 20)
    #expect(edits.zoom[1].start == 2)
    edits.moveZoom(2, toStart: 30, duration: 20)
    #expect(edits.zoom[2].end == 20)
}

@Test func redimensionarZoomTemMinimoENaoSobrepoe() {
    var edits = Edits(keep: [range(0, 20)], zoom: [zoom(0, 2), zoom(5, 7), zoom(10, 12)])
    edits.resizeZoom(1, start: 1, duration: 20)
    #expect(edits.zoom[1].start == 2)
    edits.resizeZoom(1, end: 15, duration: 20)
    #expect(edits.zoom[1].end == 10)
    edits.resizeZoom(1, start: 9.9, duration: 20)
    #expect(edits.zoom[1].start == 10 - Edits.minZoom)
    edits.resizeZoom(1, end: 0, duration: 20)
    #expect(edits.zoom[1].end == 10)  // não fica menor que o mínimo
    #expect(edits.zoom[1].manual)
}

@Test func adicionarZoomUsaOMouseDaqueleInstanteECabeNoEspaco() {
    let events = [InputEvent(t: 1, x: 0.2, y: 0.3, kind: .move), InputEvent(t: 5, x: 0.9, y: 0.9, kind: .move),
                  InputEvent(t: 4, x: 7, y: 7, kind: .caret)]
    var edits = Edits(keep: [range(0, 20)], zoom: [zoom(0, 2), zoom(10, 12)])
    let insideZoom = edits.addZoom(at: 1, events: events, duration: 20)
    #expect(insideZoom == nil)
    let i = edits.addZoom(at: 4.5, events: events, duration: 20)
    #expect(i == 1)
    #expect(edits.zoom[1].start == 4.5 && edits.zoom[1].end == 4.5 + Edits.newZoomLength)
    #expect(edits.zoom[1].x == 0.2 && edits.zoom[1].y == 0.3 && edits.zoom[1].manual)
    // Perto do vizinho: encolhe para caber.
    let j = edits.addZoom(at: 9.8, events: [], duration: 20)
    #expect(j == 2)
    #expect(edits.zoom[2].end == 10 && edits.zoom[2].start == 9.5)
    #expect(edits.zoom[2].x == 0.5)
    let insideNew = edits.addZoom(at: 9.6, events: [], duration: 20)
    #expect(insideNew == nil)
    var tight = Edits(keep: [range(0, 20)], zoom: [zoom(0, 2), zoom(2.3, 4)])
    let noRoom = tight.addZoom(at: 2.1, events: [], duration: 20)  // sobra menos que o mínimo
    #expect(noRoom == nil && tight.zoom.count == 2)
}

@Test func gerarZoomDeNovoPreservaOsManuais() {
    let events = [InputEvent(t: 2, x: 0.5, y: 0.5, kind: .down), InputEvent(t: 20, x: 0.5, y: 0.5, kind: .down)]
    let auto = planZoom(events)
    #expect(auto.count == 2)
    var edits = Edits(keep: [range(0, 30)], zoom: [zoom(19, 21, manual: true)])  // sobrepõe o segundo automático
    edits.regenerateZoom(events: events)
    #expect(edits.zoom == [auto[0], zoom(19, 21, manual: true)])
}

@Test func arrastarZoomPorCimaDeUmCortePulaParaODepois() {
    let edits = Edits(keep: [range(0, 5), range(10, 20)], zoom: [zoom(3, 5)])
    #expect(edits.sourceStart(of: range(3, 5), movedTo: 5) == 10)
    #expect(edits.sourceStart(of: range(3, 5), movedTo: 3) == 3)
    #expect(edits.sourceStart(of: range(3, 5), movedTo: 20) == 18)  // para encostado no fim do vídeo, não dentro do corte
    // Começo dentro do corte: o pedaço visível começa em 5, então sem arrasto nada muda.
    let trimmed = Edits(keep: [range(0, 5), range(10, 20)], zoom: [])
    #expect(trimmed.sourceStart(of: range(7, 12), movedTo: 5) == 7)
    #expect(trimmed.sourceStart(of: range(7, 12), movedTo: 6) == 8)
}

@MainActor
@Test func botaoDeVelocidadePassaPorUmMeioEDoisEVoltaAUm() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    var seen: [Double] = []
    for _ in 0..<4 {
        model.cycleRate()
        seen.append(model.playbackRate)
    }
    #expect(seen == [1.5, 2, 1, 1.5])
    model.playbackRate = 0.5  // fora da lista: o próximo clique volta ao normal
    model.cycleRate()
    #expect(model.playbackRate == 1)
}

/// Desfazer registra fotos inteiras de `Edits`; um gesto inteiro vira um passo só.
@Test func noVerticalALegendaDestacaAPalavraFalada() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.startCaptions(spoken: "pt-BR", lines: [])
    #expect(edits.captions?.karaoke == false)  // horizontal: a frase inteira
    edits.setAspect(.vertical)
    #expect(edits.captions?.karaoke == true)
    edits.startCaptions(spoken: "pt-BR", lines: [])  // gerada de novo já no vertical
    #expect(edits.captions?.karaoke == true)
}

@Test func legendaGeradaSozinhaNasceDesligada() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.startCaptions(spoken: "pt-BR", lines: [], visible: false)
    #expect(edits.captions?.visible == false)
    edits.startCaptions(spoken: "pt-BR", lines: [])  // pedida pela pessoa: aparece
    #expect(edits.captions?.visible == true)
}

@Test func gerarLegendasMantemAFraseEscritaAMao() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 0, end: 2, text: "Título"), Caption(start: 5.5, end: 5.8, text: "colide")])
    edits.captions?.size = 1.5
    edits.startCaptions(spoken: "pt-BR", lines: [timed("três", [(3, 4)]), timed("cinco", [(5, 6)])])
    #expect(edits.captions?.tracks["pt-BR"]?.map(\.text) == ["Título", "três", "cinco"])  // "colide" pisa na fala e sai
    #expect(edits.captions?.size == 1.5)
}

@Test func legendaArrastadaGrudaNoMeioENasMargens() {
    let tolerance = 0.01
    #expect(Edits.captionSnap(0.505, size: 0.4, within: tolerance) == (0.5, 0.5))     // perto do meio: gruda nele
    let top = Edits.captionSnap(0.095, size: 0.1, within: tolerance)                   // perto do topo: encosta na margem
    #expect(abs(top.center - 0.1) < 1e-9 && top.guide == 0.05)
    let bottom = Edits.captionSnap(0.905, size: 0.1, within: tolerance)
    #expect(abs(bottom.center - 0.9) < 1e-9 && bottom.guide == 0.95)
    let free = Edits.captionSnap(0.3, size: 0.1, within: tolerance)                    // longe de tudo: fica onde está
    #expect(free.center == 0.3 && free.guide == nil)
}

@Test func vincularOEspacamentoPoeAMediaArredondadaNosQuatroLados() {
    var edits = Edits(keep: [], zoom: [])
    edits.frame.spacingLinked = false
    edits.frame.spacing = Sides(top: 0.3, bottom: 0.1, left: 0.2, right: 0.05)
    edits.linkSpacing(false)  // desvincular de novo não mexe nos valores
    #expect(edits.frame.spacing == Sides(top: 0.3, bottom: 0.1, left: 0.2, right: 0.05))
    edits.linkSpacing(true)   // média 0,1625 → 16%
    #expect(edits.frame.spacingLinked && edits.frame.spacing == Sides(all: 0.16))
    // Desvinculado, cada lado guarda o seu; vincular de novo não passa de 100%, o que um slider só alcança.
    edits.frame.spacing = Sides(top: 2.5, bottom: 2.5, left: 1, right: 1)
    edits.linkSpacing(true)
    #expect(edits.frame.spacing == Sides(all: 1))
}

@Test func semFundoNoVerticalQuePreencheFicaNoVertical() {
    var frame = FrameStyle()
    frame.aspect = .vertical
    frame.verticalLayout = .split
    frame.fillsScreen = true
    frame.spacing = Sides()
    #expect(!frame.hasBackground)                         // dividido sem margem
    frame.verticalLayout = .bubble
    #expect(!frame.hasBackground)
    frame.fillsScreen = false
    #expect(frame.hasBackground)                        // sem preencher o fundo sempre aparece
    frame.verticalLayout = .split
    #expect(frame.hasBackground)                        // nos dois modos de câmera
    var edits = Edits(keep: [], zoom: [])
    edits.setAspect(.vertical)
    edits.frame.fillsScreen = true
    #expect(edits.frame.hasBackground)
    edits.showBackground(false)
    #expect(edits.frame.aspect == .vertical && !edits.frame.hasBackground)  // não vai ao Original
    edits.showBackground(true)
    #expect(edits.frame.aspect == .vertical && edits.frame.spacing == FrameStyle().spacing)
}

@Test func removerFundoLigaGuardaEDevolve() {
    var edits = Edits(keep: [], zoom: [])
    edits.setAspect(.vertical)
    edits.frame.fillsScreen = false  // sem Preencher não existe sem fundo: ele volta ao Original
    edits.frame.spacing = Sides(top: 0.4, bottom: 0.1, left: 0.2, right: 0.3)
    edits.frame.spacingLinked = false
    let before = edits.frame
    #expect(edits.frame.hasBackground)
    edits.showBackground(false)
    #expect(!edits.frame.hasBackground && edits.frame.aspect == .auto && edits.frame.spacing.isZero)
    edits.showBackground(false)  // já desligado: nada muda, e o que foi guardado continua
    #expect(edits.frame.backgroundLayout == FrameStyle.BackgroundLayout(aspect: .vertical, spacing: before.spacing, linked: false))
    edits.showBackground(true)
    #expect(edits.frame == before)  // volta tudo, e a gravação guardada some
    // A tela nasce Original e sem espaçamento: já aparece ligada, e desligar dá o espaçamento padrão.
    var screen = Edits(keep: [], zoom: [])
    screen.frame.spacing = Sides()
    #expect(!screen.frame.hasBackground)
    screen.showBackground(true)
    #expect(screen.frame.hasBackground && screen.frame.spacing == FrameStyle().spacing)
    // O que foi guardado vai ao disco: reabrir o vídeo e desligar ainda devolve.
    edits.showBackground(false)
    #expect(try! JSONDecoder().decode(Edits.self, from: JSONEncoder().encode(edits)) == edits)
}

@MainActor
@Test func desfazerVoltaAoEstadoAnteriorEGestoViraUmPasso() {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.undoManager = undo
    model.edits = Edits(keep: [range(0, 10)], zoom: [zoom(1, 3)])
    let original = model.edits

    undo.beginUndoGrouping()
    model.change { $0.frame.radius = 0.2 }
    undo.endUndoGrouping()
    #expect(model.edits.frame.radius == 0.2)
    undo.undo()
    #expect(model.edits == original)
    undo.redo()
    #expect(model.edits.frame.radius == 0.2)

    undo.beginUndoGrouping()
    for x in [0.1, 0.5, 1.0] {
        model.drag { $0.moveZoom(0, toStart: $0.zoom[0].start + x, duration: 10) }
    }
    model.endGesture()
    undo.endUndoGrouping()
    #expect(model.edits.zoom[0].start == 2)  // calculado do começo do gesto, sem acumular
    undo.undo()
    #expect(model.edits.zoom[0].start == 1)
    #expect(model.edits.frame.radius == 0.2)
}

@MainActor
@Test func mudancaDepoisDoGestoViraOutroPasso() {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.undoManager = undo
    model.edits = Edits(keep: [range(0, 10)], zoom: [])

    undo.beginUndoGrouping()
    model.beginGesture()
    model.change(coalescing: \Edits.frame.radius) { $0.frame.radius = 0.2 }
    model.endGesture()
    undo.endUndoGrouping()
    undo.beginUndoGrouping()
    model.change(coalescing: \Edits.frame.radius) { $0.frame.radius = 0.3 }
    undo.endUndoGrouping()

    undo.undo()
    #expect(model.edits.frame.radius == 0.2)  // só a segunda mudança volta
}

@Test func proporcaoDecideOFormatoEMantemOsCortes() {
    var edits = Edits(keep: [TimeRange(start: 1, end: 4)],
                      zoom: [ZoomSegment(start: 0, end: 1, x: 0.5, y: 0.5, scale: 2.5),
                             ZoomSegment(start: 2, end: 3, x: 0.5, y: 0.5, scale: 1.5, manual: true)])
    edits.setAspect(.vertical)  // vertical: com a câmera, você no terço de cima
    #expect(edits.frame.aspect == .vertical)
    #expect(edits.zoom[0].scale == ZoomTuning.scale && edits.zoom[1].scale == 1.5)  // o que segue a faixa volta a ela
    edits.shown.remove(.screen)  // "só eu" no vídeo todo, de gravações de antes
    edits.setAspect(.auto)      // o Original é o horizontal: bolha
    #expect(edits.frame.aspect == .auto && !edits.shown.contains(.screen))  // a proporção não mexe nas fontes
    #expect(edits.keep == [TimeRange(start: 1, end: 4)])
}

@Test func zoomEscritoAMaoSemCamposOpcionaisAindaAbre() throws {
    let json = #"{"start": 1, "end": 3, "x": 0.2, "y": 0.4}"#
    let zoom = try JSONDecoder().decode(ZoomSegment.self, from: Data(json.utf8))
    #expect(zoom == ZoomSegment(start: 1, end: 3, x: 0.2, y: 0.4))
}

@Test func palavrasViramFrasesCurtasSemPalavraSozinha() {
    // Uma palavra a cada 0,3 s, sem pausa longa.
    let text = "Olá pessoal, hoje eu vou mostrar como gravar a tela no Mac. Primeiro abra o Foca na barra de menus, depois clique em gravar e espere a contagem."
    let words = text.split(separator: " ").enumerated().map { i, w in
        Word(text: String(w), start: Double(i) * 0.3, end: Double(i) * 0.3 + 0.25)
    }
    let lines = Transcriber.lines(from: words).map(\.text)
    #expect(lines.allSatisfy { $0.count <= 42 + 12 })
    #expect(lines.contains("gravar a tela no Mac."))                      // o ponto fecha a frase
    #expect(lines.contains("Primeiro abra o Foca na barra de menus,"))     // vírgula com metade do tamanho
    #expect(!lines.contains("contagem."))                                  // a última palavra não fica sozinha
    #expect(lines.joined(separator: " ") == text)                          // nenhuma palavra perdida

    // Pausa longa quebra, e cada frase fica até a próxima começar, sem buraco curto entre elas.
    let paused = [Word(text: "Oi", start: 0, end: 0.3), Word(text: "tudo", start: 0.4, end: 0.6),
                  Word(text: "bem?", start: 2, end: 2.3)]
    let split = Transcriber.lines(from: paused)
    #expect(split.map(\.text) == ["Oi tudo", "bem?"])
    #expect(split[0].end == 1.0 && split[1].start == 2)
}

@Test func silencioLongoECortadoComFolgaEOCurtoFica() {
    // 1 s de fala, 2 s de silêncio, 1 s de fala, 0,4 s de silêncio, 1 s de fala (janelas de 0,1 s).
    let busy = [Bool](repeating: true, count: 10) + [Bool](repeating: false, count: 20) + [Bool](repeating: true, count: 10)
        + [Bool](repeating: false, count: 4) + [Bool](repeating: true, count: 10)
    let cuts = SilenceCuts.ranges(busy: busy, minimum: 0.8)
    #expect(cuts.count == 1)
    #expect(abs(cuts[0].start - 1.2) < 1e-9 && abs(cuts[0].end - 2.8) < 1e-9)  // 0,2 s de folga de cada lado
    // No começo do vídeo não há folga antes do silêncio; antes da fala que vem depois, há.
    let edges = SilenceCuts.ranges(busy: [Bool](repeating: false, count: 10) + [true], minimum: 0.8)
    #expect(edges.count == 1 && edges[0].start == 0 && abs(edges[0].end - 0.8) < 1e-9)
    // E no fim, sem fala depois, sai até o fim.
    let tail = SilenceCuts.ranges(busy: [true] + [Bool](repeating: false, count: 10), minimum: 0.8)
    #expect(tail.count == 1 && abs(tail[0].start - 0.3) < 1e-9 && abs(tail[0].end - 1.1) < 1e-9)
}

@Test func silencioComCliqueOuTelaMudandoNaoEhCortado() {
    // A pessoa ficou quieta, mas clicou aos 2 s e a tela mudou entre 3 e 3,5 s.
    let events = [InputEvent(t: 2, x: 0.5, y: 0.5, kind: .down), InputEvent(t: 2.1, x: 0.5, y: 0.5, kind: .up)]
    let actions = SilenceCuts.activity(events, windows: 50)
    #expect(actions[20] && actions[16] && !actions[10])
    let screen = SilenceCuts.changes([0, 0, 0, 0, 0, 0, 0.05, 0, 0, 0], interval: 0.5, windows: 50)
    #expect(screen[31] && !screen[20])
    // Mexer o mouse um pouquinho (tremor) não conta; atravessar a tela conta.
    let jitter = (0..<10).map { InputEvent(t: Double($0) * 0.05, x: 0.5 + Double($0 % 2) * 0.001, y: 0.5, kind: .move) }
    #expect(!SilenceCuts.activity(jitter, windows: 10).contains(true))
    let sweep = (0..<10).map { InputEvent(t: Double($0) * 0.05, x: Double($0) * 0.05, y: 0.5, kind: .move) }
    #expect(SilenceCuts.activity(sweep, windows: 10).contains(true))
}

@Test func telaParadaViraTrechoComFolgaDeMeioSegundo() {
    // 30 s em janelas de 0,1 s: ação nos 2 primeiros, tela mudando nos 2 últimos, 26 s paradas no meio.
    let actions = [Bool](repeating: true, count: 20) + [Bool](repeating: false, count: 280)
    var screen = [Bool](repeating: false, count: 280) + [Bool](repeating: true, count: 20)
    let ranges = StillScreen.ranges(actions: actions, screen: screen)
    #expect(ranges.count == 1 && abs(ranges[0].start - 2.5) < 1e-9 && abs(ranges[0].end - 27.5) < 1e-9)
    // Parada por menos que o mínimo não conta; no começo do vídeo a câmera já entra sem folga.
    for k in 140..<160 { screen[k] = true }  // a tela mexeu 2 s a partir dos 14 s: sobram paradas de 12 s e 12 s
    #expect(StillScreen.ranges(actions: actions, screen: screen).isEmpty)
    #expect(StillScreen.ranges(actions: [Bool](repeating: false, count: 160), screen: [Bool](repeating: false, count: 160))
        == [TimeRange(start: 0, end: 16)])
}

@Test func triscadaNoMouseNaoTiraACameraMasCliqueTira() {
    // 40 s parados; aos 20 s o mouse anda meio segundo (o pé bateu na mesa).
    let windows = Int((40 / SilenceCuts.step).rounded(.up))
    let bump = (0..<6).map { InputEvent(t: 20 + Double($0) * 0.1, x: 0.3 + Double($0) * 0.02, y: 0.5, kind: .move) }
    let still = [Bool](repeating: false, count: windows)
    let ranges = { (events: [InputEvent]) in
        StillScreen.ranges(actions: StillScreen.actions(events, windows: windows), screen: still,
                           deliberate: StillScreen.deliberate(events, windows: windows))
    }
    #expect(ranges(bump) == [range(0, 40)])  // a câmera fica: nada de piscar a tela
    // A mesma mexida com um clique é a pessoa mostrando algo: a tela volta.
    #expect(ranges(bump + [InputEvent(t: 20.3, x: 0.4, y: 0.5, kind: .down)]).count == 2)
    // Mexer de verdade (mais de 1 s) também traz a tela.
    let sweep = (0..<20).map { InputEvent(t: 20 + Double($0) * 0.1, x: 0.1 + Double($0) * 0.03, y: 0.5, kind: .move) }
    #expect(ranges(sweep).count == 2)
}

@Test func somDaTelaContaComoTelaMexendoEOMicrofoneNao() {
    // 40 s parados de ação e de imagem; o som da tela toca de 16 a 21 s.
    let still = [Bool](repeating: false, count: 400)
    let sound = StillScreen.sound([Float](repeating: 0.001, count: 160) + [Float](repeating: 0.05, count: 50)
                                  + [Float](repeating: 0.001, count: 190))
    #expect(StillScreen.ranges(actions: still, screen: still) == [range(0, 40)])
    #expect(StillScreen.ranges(actions: still, screen: still, sound: sound) == [range(0, 15.5), range(21.5, 40)])
}

@Test func cameraAutomaticaMostraSoACameraNaTelaParadaEOTrechoGanha() {
    var edits = Edits(keep: [range(0, 80)], zoom: [])
    edits.autoCamera = true
    edits.setSource(.screen, true, in: range(0, 20), hasCamera: true)  // ligada à mão: a câmera automática não troca
    // A última (6 s) é curta demais; a de 14 s, o mínimo sem as folgas, entra.
    edits.markStill([range(0, 18), range(25, 45), range(50, 64), range(70, 76)])
    #expect(edits.offPieces(.screen, hasCamera: true) == [range(25, 45), range(50, 64)])
    #expect(!edits.isOn(.screen, atEdited: 30, hasCamera: true) && edits.isOn(.camera, atEdited: 30, hasCamera: true))
    #expect(edits.isOn(.screen, atEdited: 1, hasCamera: true))
    edits.autoCamera = false
    #expect(edits.offPieces(.screen, hasCamera: true).isEmpty)
}

@Test func cameraAutomaticaViraTrechosEDesligarUmDeixaOsOutros() {
    var edits = Edits(keep: [range(0, 30), range(32, 80)], zoom: [])  // um corte no meio da primeira tela parada
    edits.autoCamera = true
    let still = [range(10, 45), range(50, 70)]
    edits.markStill(still)
    #expect(edits.keep.map(\.start) == [0, 10, 32, 45, 50, 70] && edits.keep.map(\.still) == [false, true, true, false, true, false])
    #expect(Timeline(keep: edits.keep).duration == 78)  // dividir não muda o vídeo
    #expect(edits.offPieces(.screen, hasCamera: true) == [range(10, 43), range(48, 68)])
    // A chave Tela do trecho lê a regra, e ligá-la tira a câmera automática só dali.
    #expect(!edits.sourceOn(.screen, clip: 4, hasCamera: true) && edits.sourceOn(.camera, clip: 4, hasCamera: true))
    edits.setSource(.screen, true, clip: 4, hasCamera: true)
    #expect(edits.offPieces(.screen, hasCamera: true) == [range(10, 43)])
    // Marcar de novo não muda nada: valem os trechos, com a escolha que a pessoa fez.
    let once = edits
    edits.markStill(still)
    #expect(edits == once)
    edits.followTrack(clip: 4)  // "Seguir a faixa" devolve o ponto à regra
    #expect(edits.offPieces(.screen, hasCamera: true) == [range(10, 43), range(48, 68)])
    // Com a regra desligada os trechos ficam e mostram a tela.
    edits.autoCamera = false
    #expect(edits.offPieces(.screen, hasCamera: true).isEmpty && edits.keep.count == 6 && edits.sourceOn(.screen, clip: 4, hasCamera: true))
}

@Test func marcaDeTelaParadaSegueOsCortesESoNasceComARegraLigada() {
    var edits = Edits(keep: [range(0, 80)], zoom: [])
    edits.markStill([range(20, 60)])  // regra desligada: nada é cortado
    #expect(edits.keep == [range(0, 80)])
    edits.autoCamera = true
    edits.markStill([range(20, 60)])
    edits.cut([range(30, 35)])
    #expect(edits.keep.map(\.start) == [0, 20, 35, 60] && edits.keep.map(\.still) == [false, true, true, false])
    edits.setSource(.screen, false, hasCamera: true)  // tela desligada na faixa: a regra não age, quem tira a tela é a faixa
    #expect(!edits.autoCameraActs(on: edits.keep[1], hasCamera: true))
}

@Test func cameraAutomaticaIgnoraTrechoQueOsCortesDeixamCurto() {
    // Parada de 20 a 36 s com um corte de 24,7 a 26,8: no vídeo final sobram 13,9 s, menos que os 14 s (15 s menos as folgas).
    let edits = Edits(keep: [range(0, 24.7), range(26.8, 60)], zoom: [])
    let found = [range(2, 18), range(20, 36), range(25, 26), range(40, 56)]
    #expect(edits.longEnough(found) == [range(2, 18), range(40, 56)])
}

@Test func falaPeloVolumeAcompanhaORuidoDeFundo() {
    // Ruído de fundo 0,003, fala 0,1 com uma pausa de 0,2 s no meio.
    let rms: [Float] = [0.003, 0.003, 0.004, 0.003, 0.1, 0.12, 0.003, 0.003, 0.11, 0.1, 0.003, 0.003, 0.003, 0.003]
    let speech = SilenceCuts.speech(rms)
    #expect(Array(speech[4...9]) == [true, true, true, true, true, true])  // a pausa curta conta como fala
    #expect(!speech[0] && !speech[12])
}

@Test func cortarTiraOsTrechosEMantemOResto() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 5), TimeRange(start: 6, end: 10)], zoom: [])
    edits.cut([TimeRange(start: 1, end: 2), TimeRange(start: 4.95, end: 7)])
    #expect(edits.keep == [TimeRange(start: 0, end: 1), TimeRange(start: 2, end: 4.95), TimeRange(start: 7, end: 10)])
    edits.cut([TimeRange(start: 0, end: 100)])  // cortar tudo não deixa o vídeo vazio
    #expect(!edits.keep.isEmpty)
}

@Test func cortarDentroDeTrechoAceleradoMantemAVelocidade() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 10, speed: 2)], zoom: [])
    edits.sounds = [clip(4)]  // tempo editado 4 = segundo 8 da gravação
    edits.cut([TimeRange(start: 4, end: 6)])
    #expect(edits.keep == [TimeRange(start: 0, end: 4, speed: 2), TimeRange(start: 6, end: 10, speed: 2)])
    #expect(Timeline(keep: edits.keep).duration == 4)
    #expect(edits.sounds.map(\.start) == [3])  // o corte tira 2–3 do tempo editado (2 s da gravação a 2×), não 2
}

@Test func desligarFonteEmTrechoAceleradoCalaOTempoEditadoDele() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 4, speed: 2)], zoom: [])
    edits.setSource(.system, false, clip: 0, hasCamera: false)
    #expect(edits.keep[0].speed == 2 && edits.keep[0].sources == [.system: false])
    #expect(edits.offPieces(.system, hasCamera: false) == [range(0, 2)])
}

@Test func usarUmShortDeixaSoOTrechoComOsCortesDele() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 10), TimeRange(start: 12, end: 30)], zoom: [])
    edits.keepOnly([TimeRange(start: 8, end: 20)])
    #expect(edits.keep == [TimeRange(start: 8, end: 10), TimeRange(start: 12, end: 20)])  // o silêncio de 10 a 12 continua cortado
}

@Test func pedacosVisiveisDeUmIntervaloPulamOsCortes() {
    let edits = Edits(keep: [TimeRange(start: 0, end: 2), TimeRange(start: 5, end: 8)], zoom: [])
    #expect(edits.editedPieces(of: TimeRange(start: 1, end: 6)) == [TimeRange(start: 1, end: 3)])
    #expect(edits.editedPieces(of: TimeRange(start: 3, end: 4)).isEmpty)
    // Sem juntar, cada trecho da gravação fica no seu pedaço (a onda do som de cada um é outra).
    #expect(edits.editedPieces(of: TimeRange(start: 1, end: 6), joined: false)
            == [TimeRange(start: 1, end: 2), TimeRange(start: 2, end: 3)])
}

@Test func palavrasDeTrechoAceleradoDuramMenosNoVideoEditado() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 4, speed: 2)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 2, end: 3, text: "oi", words: [Word(text: "oi", start: 2, end: 3)])])
    #expect(edits.editedWords() == [Word(text: "oi", start: 1, end: 1.5)])
}

@Test func frasesDaLegendaMovemSemInvadirAsVizinhasEComAsTraducoes() {
    let pt = [Caption(start: 0, end: 2, text: "Olá"), Caption(start: 3, end: 5, text: "tudo bem"), Caption(start: 6, end: 8, text: "tchau")]
    var edits = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: pt)
    edits.captions?.tracks["en-US"] = pt.map { Caption(start: $0.start, end: $0.end, text: $0.text + " (en)") }

    edits.moveCaption(1, toStart: 0, duration: 10)          // para na vizinha de trás
    #expect(edits.captions?.tracks["pt-BR"]?[1] == Caption(start: 2, end: 4, text: "tudo bem"))
    #expect(edits.captions?.tracks["en-US"]?[1].start == 2)  // a tradução vai junto
    edits.resizeCaption(1, end: 7, duration: 10)              // e a da frente
    #expect(edits.captions?.tracks["pt-BR"]?[1].end == 6)
    edits.resizeCaption(1, start: 5.9, duration: 10)          // nunca menor que o mínimo
    #expect(abs((edits.captions?.tracks["pt-BR"]?[1].start ?? 0) - (6 - Edits.minCaption)) < 1e-9)

    edits.setCaptionText(0, "Oi")                             // texto: só o idioma mostrado
    #expect(edits.captions?.tracks["pt-BR"]?[0].text == "Oi" && edits.captions?.tracks["en-US"]?[0].text == "Olá (en)")
    edits.deleteCaption(2)
    #expect(edits.captions?.tracks["pt-BR"]?.count == 2 && edits.captions?.tracks["en-US"]?.count == 2)
}

@Test func audioImportadoCabeNoVideoEApararRespeitaOArquivo() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 30)], zoom: [])
    edits.addMedia(.audio, file: "musica.mp3", fileLength: 100, at: 10, videoDuration: 30)
    #expect(edits.sounds == [MediaClip(file: "musica.mp3", start: 10, length: 20)])  // para no fim do vídeo
    edits.resizeMedia(.audio, 0, start: 12, fileLength: 100, videoDuration: 30)       // apara o começo: o arquivo começa 2 s adiante
    #expect(edits.sounds[0].start == 12 && edits.sounds[0].offset == 2 && edits.sounds[0].length == 18)
    edits.resizeMedia(.audio, 0, start: 0, fileLength: 100, videoDuration: 30)        // não volta antes do começo do arquivo
    #expect(edits.sounds[0].start == 10 && edits.sounds[0].offset == 0)
    edits.resizeMedia(.audio, 0, end: 200, fileLength: 15, videoDuration: 30)   // não passa do fim do arquivo
    #expect(edits.sounds[0].length == 15)
    edits.resizeMedia(.audio, 0, end: 200, fileLength: 100, videoDuration: 30)  // nem do fim do vídeo (começa em 10)
    #expect(edits.sounds[0].length == 20)
    edits.moveMedia(.audio, 0, toStart: -5, videoDuration: 30)
    #expect(edits.sounds[0].start == 0)
}

@Test func contextoDoEditorDaAgulhaNoTempoDaGravacaoEOCaminhoDaSelecao() throws {
    let project = Project(folder: URL(filePath: "/tmp/teste.foca"))
    var edits = Edits(keep: [range(0, 4), range(10, 20)], zoom: [zoom(11, 13)])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 1, end: 2, text: "oi")])
    let context = EditorContext.describe(project, edits: edits, selection: .zoom(0), editedTime: 5, playing: false, focusedAt: .now)
    #expect(context["playhead"] as? Double == 11)
    let selection = try #require(context["selection"] as? [String: Any])
    #expect(selection["path"] as? String == "zoom[0]")
    #expect((selection["value"] as? [String: Any])?["start"] as? Double == 11)
    let caption = EditorContext.describe(project, edits: edits, selection: .caption(0), editedTime: 0, playing: false, focusedAt: .now)
    #expect((caption["selection"] as? [String: Any])?["path"] as? String == "captions.tracks[\"pt-BR\"][0]")
    let gone = EditorContext.describe(project, edits: edits, selection: .zoom(7), editedTime: 0, playing: false, focusedAt: .now)
    #expect(gone["selection"] == nil)
}

@Test func divisoriaDosPaineisMudaOTamanhoDentroDosLimites() {
    // Arrastar para cima (negativo) aumenta o painel de baixo; para baixo diminui; nunca sai dos limites.
    #expect(PanelDivider.resized(from: 240, drag: -60, range: 120...500) == 300)
    #expect(PanelDivider.resized(from: 240, drag: 200, range: 120...500) == 120)
    #expect(PanelDivider.resized(from: 240, drag: -400, range: 120...500) == 500)
}

@Test func fraseDoMicrofoneSobrepoeASomDaTelaMasNaoOutraDoMicrofone() {
    let lines = [Caption(start: 0, end: 2, text: "a", source: .microphone), Caption(start: 3, end: 5, text: "b", source: .system),
                 Caption(start: 4, end: 6, text: "c", source: .microphone), Caption(start: 8, end: 9, text: "d", source: .microphone)]
    var edits = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: lines)
    edits.resizeCaption(0, end: 3.8, duration: 10)           // por cima da do som da tela (3 a 5): pode, até a do microfone (4)
    #expect(edits.captions?.tracks["pt-BR"]?[0].end == 3.8)
    edits.resizeCaption(0, end: 5, duration: 10)             // por cima de outra do microfone: para na borda dela
    #expect(edits.captions?.tracks["pt-BR"]?[0].end == 4)
    edits.moveCaption(3, toStart: 3.5, duration: 10)          // a do microfone de trás é a "c" (acaba em 6), não a do som da tela
    #expect(edits.captions?.tracks["pt-BR"]?[3].start == 6)
    edits.moveCaption(1, toStart: 0, duration: 10)           // a do som da tela não tem vizinha da mesma fonte: vai até o começo
    #expect(edits.captions?.tracks["pt-BR"]?[1].start == 0)
    #expect(edits.addCaption(at: 4.5, duration: 10, language: "pt-BR") == nil)  // dentro de uma do microfone
    #expect(edits.addCaption(at: 0.5, duration: 10, language: "pt-BR") == nil)  // o espaço do som da tela (0 a 2) não conta: livre só do microfone
}

@Test func pontosDeEdicaoJuntamTrechosZoomsFrasesEAudios() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 4), TimeRange(start: 6, end: 10)],
                      zoom: [ZoomSegment(start: 1, end: 2, x: 0.5, y: 0.5)])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 7, end: 8, text: "oi")])
    edits.sounds = [MediaClip(file: "m.mp3", start: 3, length: 2)]
    // Trechos 0, 4 e 8; zoom 1–2; frase 7–8 da gravação = 5–6 editado; áudio 3–5 (editado).
    #expect(edits.editPoints() == [0, 1, 2, 3, 4, 5, 6, 8])
    #expect(!edits.editPoints(excluding: .zoom(0)).contains(1))  // arrastando o zoom, ele não gruda em si mesmo

    #expect(Edits.snap(2.9, to: [0, 3, 8], within: 0.2) == 3)
    #expect(Edits.snap(2.5, to: [0, 3, 8], within: 0.2) == 2.5)
    // Um bloco de 1,1 a 2,9: o fim está mais perto de um ponto (3) que o começo (1): move 0,1.
    #expect(abs(Edits.snapShift(start: 1.1, end: 2.9, to: [0, 3, 8], within: 0.2) - 0.1) < 1e-9)
}

@Test func gravacaoNovaComecaOriginalHorizontalTelaEEu() {
    let info = RecordingInfo(createdAt: .now, duration: 10, pixelWidth: 1600, pixelHeight: 1000, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: true, cursors: [])
    let edits = Edits.initial(info: info, events: [])
    #expect(edits.frame.aspect == .auto && edits.shown == Set(Edits.Source.allCases) && edits.autoCamera)  // você numa bolha, só na tela parada
    // Escolher a mesma proporção não muda nada: o padrão já é ela.
    var applied = edits
    applied.setAspect(.auto)
    #expect(applied == edits)
}

@Test func audioNovoVaiParaAPrimeiraFaixaLivre() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 30)], zoom: [])
    edits.addMedia(.audio, file: "a.mp3", fileLength: 10, at: 0, videoDuration: 30)
    edits.addMedia(.audio, file: "b.mp3", fileLength: 10, at: 5, videoDuration: 30)   // encosta no primeiro: faixa 1
    edits.addMedia(.audio, file: "c.mp3", fileLength: 5, at: 12, videoDuration: 30)   // depois do primeiro: faixa 0
    #expect(edits.sounds.map(\.lane) == [0, 1, 0])
    edits.addMedia(.audio, file: "d.mp3", fileLength: 1, at: 20, videoDuration: 30, lane: edits.newLane(.audio))
    #expect(edits.sounds[3].lane == 2)
}

@Test func vozDubladaDeOutraVersaoNaoApareceNemRecebeMusica() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 30)], zoom: [])
    edits.sounds = [MediaClip(file: "m.mp3", start: 0, length: 3),
                    MediaClip(file: "en.mp3", start: 0, length: 3, lane: 1, language: "en-US")]
    edits.audio.voice = "en-US"
    #expect(edits.soundLanes == [0])  // a voz dublada não vira faixa à vista, nem quando toca
    edits.addMedia(.audio, file: "n.mp3", fileLength: 3, at: 10, videoDuration: 30, lane: 1)
    #expect(edits.sounds[2].lane == 2)  // a música não cai na faixa da voz, mesmo sem encavalar
    #expect(edits.soundLanes == [0, 2] && edits.lane(.audio, from: 0, rows: 1) == (2, 1))  // nem o arrasto para baixo para nela
    #expect(edits.voiceLanguages == ["en-US"] && edits.plays(edits.sounds[1]) && edits.plays(edits.sounds[0]))
    edits.audio.voice = nil
    #expect(!edits.plays(edits.sounds[1]))
}

@Test func arrastarAudioParaOutraFaixaSoQuandoElaEstaLivre() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 30)], zoom: [])
    edits.sounds = [MediaClip(file: "musica.mp3", start: 0, length: 20),
                    MediaClip(file: "batida.mp3", start: 5, length: 2, lane: 3),
                    MediaClip(file: "meme.mp3", start: 12, length: 2, lane: 3)]
    // As faixas na tela são 0 e 3: um passo para baixo da 0 é a 3; passar da última abre uma nova; não sobe da primeira.
    #expect(edits.lane(.audio, from: 0, rows: 1) == (3, 1))
    #expect(edits.lane(.audio, from: 0, rows: 5) == (4, 2))
    #expect(edits.lane(.audio, from: 3, rows: -4) == (0, -1))
    let blocked = edits.moveMedia(.audio, 1, toLane: 0, start: 5, videoDuration: 30)
    #expect(!blocked)  // a música toca ali
    #expect(edits.sounds[1].lane == 3)
    let moved = edits.moveMedia(.audio, 1, toLane: 0, start: 22, videoDuration: 30)
    #expect(moved)  // depois dela, cabe
    #expect(edits.sounds[1].lane == 0 && edits.sounds[1].start == 22)
}

@Test func clipesDaMesmaFaixaNaoSeSobrepoem() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 30)], zoom: [])
    edits.sounds = [clip(0, 10), clip(15, 10)]
    edits.resizeMedia(.audio, 0, end: 20, fileLength: 100, videoDuration: 30)   // para no vizinho
    #expect(edits.sounds[0].length == 15)
    edits.moveMedia(.audio, 1, toStart: 5, videoDuration: 30)                   // não pula por cima
    #expect(edits.sounds[1].start == 15)
    edits.addMedia(.audio, file: "x.mp3", fileLength: 5, at: 2, videoDuration: 30, lane: 0)  // faixa pedida ocupada
    #expect(edits.sounds[2].lane == 1)
    edits.sounds = [clip(0, 10), clip(12, 8)]
    edits.cut([range(5, 8)])                                                    // o ripple encavala: o segundo muda de faixa
    #expect(edits.sounds[1].start == 9 && edits.sounds[1].lane == 1)
}

@Test func fraseNovaNaoInvadeAsOutras() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 30)], zoom: [])
    #expect(edits.addCaption(at: 4, duration: 30, language: "pt-BR") == 0)   // sem legendas: cria
    #expect(edits.captions?.tracks["pt-BR"]?[0] == Caption(start: 4, end: 6, text: ""))
    #expect(edits.addCaption(at: 5, duration: 30, language: "pt-BR") == nil) // dentro de outra frase
    #expect(edits.addCaption(at: 3, duration: 30, language: "pt-BR") == 0)   // antes: para na seguinte
    #expect(edits.captions?.tracks["pt-BR"]?[0].end == 4)
    #expect(edits.addCaption(at: 29.9, duration: 30, language: "pt-BR") == 2)    // no fim: recua para caber o mínimo
    #expect(edits.captions?.tracks["pt-BR"]?[2] == Caption(start: 30 - Edits.minCaption, end: 30, text: ""))
}

@Test func blocoNovoVaiDoCliqueAteOPadraoOuAteOProximo() {
    let occupied = [TimeRange(start: 0, end: 1), TimeRange(start: 1.8, end: 3)]  // um vão de 0,8 s entre 1 e 1,8
    func block(_ t: Double) -> TimeRange? {
        Edits.newBlock(at: t, occupied: occupied, length: 2.7, minimum: 0.5, limit: 10)
    }
    #expect(block(1.2) == TimeRange(start: 1.2, end: 1.8))   // o exemplo: clique a 0,2 do vão, preenche os 0,6 que sobram
    #expect(block(5) == TimeRange(start: 5, end: 7.7))       // com espaço, o tamanho padrão
    #expect(block(1.6) == TimeRange(start: 1.3, end: 1.8))   // sobra menos que o mínimo: recua só o que falta
    #expect(block(9) == TimeRange(start: 9, end: 10))        // o fim do vídeo também limita
    #expect(block(2) == nil)                                 // em cima de um bloco
    #expect(Edits.newBlock(at: 1.2, occupied: occupied, length: 2.7, minimum: 1, limit: 10) == nil)  // vão menor que o mínimo
}

@Test func cortarUmAudioDivideOFadeEntreAsPartes() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 30)], zoom: [])
    edits.addMedia(.audio, file: "m.mp3", fileLength: 20, at: 2, videoDuration: 30)
    edits.setFade(.audio, 0, in: 1, out: 3)
    #expect(edits.splitMedia(.audio, 0, at: 12) == 1)
    #expect(edits.sounds[0].start == 2 && edits.sounds[0].length == 10 && edits.sounds[0].fadeIn == 1 && edits.sounds[0].fadeOut == 0)
    // A segunda parte continua de onde a primeira parou no arquivo.
    #expect(edits.sounds[1].start == 12 && edits.sounds[1].offset == 10 && edits.sounds[1].length == 10 && edits.sounds[1].fadeOut == 3)
    #expect(edits.splitMedia(.audio, 0, at: 2.05) == nil)  // rente à ponta
    edits.setFade(.audio, 1, in: 50)                        // fades juntos não passam do clipe
    #expect(edits.sounds[1].fadeIn == 7)
    edits.setRecordingFade(out: -2)
    #expect(edits.audio.fadeOut == 0)
}

@MainActor
@Test func volumeDeUmClipeApagadoNaoFechaOApp() {
    let model = EditorModel(project: Project(folder: FileManager.default.temporaryDirectory.appending(path: "x.foca")))
    model.edits = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: [])
    model.edits.addMedia(.audio, file: "b.m4a", fileLength: 3, at: 1, videoDuration: 10)
    let volume = model.volume(.audio, 0)
    volume.wrappedValue = 0.4
    #expect(model.edits.sounds[0].volume == 0.4)
    model.edits.sounds = []           // apagado com a barrinha ainda na tela
    #expect(volume.wrappedValue == 0)  // antes: lia fora da lista e o app fechava
    volume.wrappedValue = 0.8          // e mexer nela não faz nada
    #expect(model.edits.sounds.isEmpty)
}

// MARK: S1 — trechos na ordem do vídeo, ripple, aparar, duplicar, mover

private func clip(_ start: Double, _ length: Double = 2) -> MediaClip { MediaClip(file: "m.mp3", start: start, length: length) }

@Test func apagarTrechoPuxaOsAudiosQueVemDepois() {
    var edits = Edits(keep: [range(0, 5), range(5, 10), range(10, 15)], zoom: [])
    edits.sounds = [clip(2), clip(12), clip(11, 0.5)]
    edits.delete([.clip(1)])                              // tira 5 s do meio
    #expect(edits.sounds.map(\.start) == [2, 7, 6])
}

@Test func midiaDentroDoTrechoApagadoVaiParaOPontoDoCorte() {
    var edits = Edits(keep: [range(0, 5), range(5, 10)], zoom: [])
    edits.sounds = [clip(7)]
    edits.delete([.clip(1)])
    #expect(edits.sounds[0].start == 5 - Edits.minClip)   // o fim do vídeo: um pouco antes, para continuar à vista
}

@Test func cortarSilenciosPuxaMidiaDepoisDeCadaCorte() {
    var edits = Edits(keep: [range(0, 20)], zoom: [])
    edits.sounds = [clip(1), clip(6), clip(15)]
    edits.cut([range(2, 4), range(10, 13)])               // tira 2 s e depois 3 s
    #expect(edits.keep == [range(0, 2), range(4, 10), range(13, 20)])
    #expect(edits.sounds.map(\.start) == [1, 4, 10])
    edits.keepOnly([range(4, 10)])                           // fica só o trecho do meio: o que estava antes vai para 0
    #expect(edits.keep == [range(4, 10)] && edits.sounds.map(\.start) == [0, 2, 6 - Edits.minClip])
}

@Test func medicaoDosSilenciosContaNaHoraComAPausaEAChave() {
    // 10 s em janelas de 0,1 s: fala no primeiro e no último segundo; no meio, a pessoa mexe na tela de 4 a 5 s.
    let windows = 100
    let speech = (0..<windows).map { $0 < 10 || $0 >= 90 }, activity = (0..<windows).map { (40..<50).contains($0) }
    let measure = SilenceCuts.Measure(speech: speech, activity: activity)
    // Sem a chave, o silêncio inteiro sai (com a folga de 0,2 s em cada ponta); com ela, os dois pedaços em volta da ação.
    #expect(measure.cuts(minimum: 0.8, keepActivity: false).map(\.duration).reduce(0, +).rounded() == 8)
    #expect(measure.cuts(minimum: 0.8, keepActivity: true).count == 2)
    #expect(measure.cuts(minimum: 5, keepActivity: true).isEmpty)   // a pausa mínima maior que cada pedaço: nada
    // Sem ter olhado a tela (gravação só da câmera), a chave não muda nada.
    let camera = SilenceCuts.Measure(speech: speech, activity: [])
    #expect(camera.cuts(minimum: 0.8, keepActivity: true) == camera.cuts(minimum: 0.8, keepActivity: false))

    // A prévia do painel: quantos cortes pegam no que está mantido e quanto o vídeo encurta; depois de cortar, nada.
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    let cuts = measure.cuts(minimum: 0.8, keepActivity: true)
    let preview = edits.silencePreview(cuts)
    #expect(preview.count == 2 && abs(preview.saved - cuts.map(\.duration).reduce(0, +)) < 0.001)
    edits.cut(cuts)
    #expect(edits.silencePreview(cuts).count == 0 && edits.silencePreview(cuts).saved == 0)
}

@Test func cortarSilenciosContaSoOQueTocaOsTrechosMantidos() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    let cuts = [range(2, 3), range(5, 6)]
    #expect(edits.cutsTouchingKeep(cuts) == 2)
    edits.cut(cuts)
    #expect(edits.cutsTouchingKeep(cuts) == 0)               // rodar de novo não acha nada
    #expect(edits.cutsTouchingKeep([range(9, 12)]) == 1)     // pega só o fim do último trecho
}

@Test func apagarVariosItensDeUmaVezSobraPeloMenosUmTrecho() {
    var edits = Edits(keep: [range(0, 2), range(2, 4), range(4, 6)], zoom: [zoom(0, 1), zoom(2, 3), zoom(4, 5)])
    edits.sounds = [clip(0), clip(5)]
    edits.delete([.clip(0), .clip(2), .zoom(0), .zoom(2), .media(.audio, 0)])
    #expect(edits.keep == [range(2, 4)] && edits.zoom == [zoom(2, 3)])
    #expect(edits.sounds.map(\.start) == [2 - Edits.minClip])  // o que estava em 5 foi para o fim do vídeo, ainda à vista
    edits.delete([.clip(0)])                                // o último trecho fica
    #expect(edits.keep == [range(2, 4)])
}

@Test func apagarUltimoTrechoDeixaAMusicaDoFimAVista() {
    var edits = Edits(keep: [range(0, 50), range(50, 60)], zoom: [])
    edits.sounds = [clip(55)]
    edits.delete([.clip(1)])
    #expect(edits.sounds[0].start == 50 - Edits.minClip)
    edits = Edits(keep: [range(0, 60)], zoom: [])
    edits.sounds = [clip(55)]
    edits.trimClip(0, end: 50, duration: 60)
    #expect(edits.sounds[0].start == 50 - Edits.minClip)
}

@Test func previaDeAparoRespeitaVelocidadeEmendaEPontas() {
    let e = Edits(keep: [range(8, 10), range(0, 6, speed: 2)], zoom: [])
    #expect(e.trimmedRange(atEdited: 3, keepAfter: true) == range(2, 3))
    #expect(e.trimmedRange(atEdited: 3, keepAfter: false) == range(3, 5))
    #expect(e.trimmedRange(atEdited: 2.01, keepAfter: true) == nil)
}

@MainActor
@Test func cancelarPontoFixoPreservaOZoomEConfirmarGeraUmPasso() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    let undo = UndoManager()
    undo.groupsByEvent = false
    model.undoManager = undo
    var z = zoom(1, 3)
    z.pans = [.init(t: 2, x: 0.8, y: 0.3)]
    model.edits = Edits(keep: [range(0, 5)], zoom: [z])
    model.selection = .zoom(0)
    model.setPinned(true, [0])
    #expect(model.pickingFocus)
    model.pickingFocus = false
    #expect(model.edits.zoom == [z] && !undo.canUndo)
    undo.beginUndoGrouping()
    model.setPinned(true, [0])
    model.setFocus(x: 0.1, y: 0.2)
    undo.endUndoGrouping()
    #expect(model.edits.zoom[0].pinned && model.edits.zoom[0].pans.isEmpty && !model.pickingFocus)
    model.undo()
    #expect(model.edits.zoom == [z] && !undo.canUndo)
}

@Test func apagarAntesDoCursorTiraSoOComecoDoTrechoDoCursor() {
    var edits = Edits(keep: [range(0, 10), range(20, 30)], zoom: [])
    edits.sounds = [clip(12)]
    let trimmed = edits.trimToPlayhead(atEdited: 4, keepAfter: true)
    #expect(trimmed && edits.keep == [range(4, 10), range(20, 30)] && edits.sounds.map(\.start) == [8])
    let nearEdge = edits.trimToPlayhead(atEdited: 0.05, keepAfter: true)  // rente à ponta
    #expect(!nearEdge)
    var other = Edits(keep: [range(0, 10)], zoom: [])
    let trimmedEnd = other.trimToPlayhead(atEdited: 2, keepAfter: false)
    #expect(trimmedEnd && other.keep == [range(0, 2)])
}

@MainActor
@Test func cliqueComCommandJuntaItensNaSelecao() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/tmp/nao-existe.foca")))
    model.click(.clip(0), at: 0, count: 1, shift: false, command: false)
    model.click(.zoom(1), at: 0, count: 1, shift: false, command: true)
    #expect(model.selected == [.clip(0), .zoom(1)] && model.selection == nil)
    model.click(.clip(0), at: 0, count: 1, shift: false, command: true)  // de novo com ⌘: sai
    #expect(model.selection == .zoom(1))
    model.click(.clip(2), at: 0, count: 1, shift: false, command: false)  // sem tecla: só ele
    #expect(model.selected == [.clip(2)])
}

@Test func dividirNaoPassaASelecaoParaOutroTrecho() {
    var edits = Edits(keep: [range(0, 2), range(2, 4), range(4, 6)], zoom: [])
    var old = edits
    edits.split(atEdited: 3)
    #expect(edits.following(.clip(2), from: old) == .clip(3))
    #expect(edits.following(.clip(1), from: old) == .clip(1))  // a metade da esquerda continua sendo o trecho
    edits.zoom = [zoom(0, 1), zoom(5, 6, manual: true)]
    old = edits
    edits.zoom.removeAll { !$0.manual }
    #expect(edits.following(.zoom(1), from: old) == .zoom(0))
    #expect(edits.following(.zoom(0), from: old) == nil)
    old = edits
    edits.updateZoom(0) { $0.scale = 2 }
    #expect(edits.following(.zoom(0), from: old) == .zoom(0))
}

@MainActor
@Test func cmdASelecionaTodosDoMesmoTipo() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/tmp/nao-existe.foca")))
    model.edits = Edits(keep: [range(0, 2), range(2, 4), range(4, 6)], zoom: [zoom(0, 1), zoom(3, 4)])
    model.selectAll()
    #expect(model.selected == [.clip(0), .clip(1), .clip(2)])  // sem seleção: todos os trechos
    model.click(.zoom(0), at: 0, count: 1, shift: false, command: false)
    model.selectAll()
    #expect(model.selected == [.zoom(0), .zoom(1)])
    model.click(.clip(1), at: 0, count: 1, shift: false, command: true)  // tipos misturados: volta para os trechos
    model.selectAll()
    #expect(model.selected == [.clip(0), .clip(1), .clip(2)])
}

// MARK: S3

@Test func frasesGuardamAsPalavrasDaTranscricao() {
    let words = [Word(text: "Oi", start: 0, end: 0.3), Word(text: "tudo", start: 0.4, end: 0.6), Word(text: "bem?", start: 2, end: 2.3)]
    let lines = Transcriber.lines(from: words)
    #expect(lines.map { $0.words ?? [] } == [Array(words[0...1]), [words[2]]])
    #expect(lines.allSatisfy { $0.words?.map(\.text).joined(separator: " ") == $0.text })
}

@Test func palavrasAcompanhamAFraseEACorrecaoDoTexto() {
    let line = Caption(start: 2, end: 4, text: "Oi gente",
                       words: [Word(text: "Oi", start: 2, end: 2.5), Word(text: "gente", start: 3, end: 3.6)])
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [line])
    edits.moveCaption(0, toStart: 5, duration: 10)              // mover: desloca
    #expect(edits.captions?.tracks["pt-BR"]?[0].words?.map(\.start) == [5, 6])
    edits.resizeCaption(0, end: 9, duration: 10)                // esticar: mesma posição relativa
    #expect(edits.captions?.tracks["pt-BR"]?[0].words?.map(\.end) == [6, 8.2])
    edits.setCaptionText(0, "Oi, gente")
    #expect(edits.captions?.tracks["pt-BR"]?[0].words == [Word(text: "Oi,", start: 5, end: 6), Word(text: "gente", start: 7, end: 8.2)])
    #expect(edits.addCaption(at: 0, duration: 10, language: "pt-BR") == 0)
    #expect(edits.captions?.tracks["pt-BR"]?[0].words == nil)
}

private func timed(_ text: String, _ times: [(Double, Double)]) -> Caption {
    let words = zip(text.split(separator: " "), times).map { Word(text: String($0), start: $1.0, end: $1.1) }
    return Caption(start: times.first!.0, end: times.last!.1, text: text, words: words)
}

@Test func corrigirGrafiaGuardaOTempoDasPalavras() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [timed("oi gente boa", [(1, 1.5), (2, 2.5), (3, 3.5)])])
    edits.setCaptionText(0, "Oi gente")  // trocou uma e apagou uma
    #expect(edits.captions?.tracks["pt-BR"]?[0].words == [Word(text: "Oi", start: 1, end: 1.5), Word(text: "gente", start: 2, end: 2.5)])
    #expect(edits.captions?.tracks["pt-BR"]?[0].text == "Oi gente")
    edits.setCaptionText(0, "")
    #expect(edits.captions?.tracks["pt-BR"]?[0].words == [])
}

@Test func juntarDuasPalavrasComecaNaPrimeira() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [timed("o Hyper Frame legal", [(0, 0.5), (1, 1.5), (2, 2.5), (3, 3.5)])])
    edits.setCaptionText(0, "o HyperFrames legal")
    #expect(edits.captions?.tracks["pt-BR"]?[0].words == [Word(text: "o", start: 0, end: 0.5), Word(text: "HyperFrames", start: 1, end: 2.5),
                                                          Word(text: "legal", start: 3, end: 3.5)])
}

@Test func palavraDigitadaApareceJuntoComAVizinhaMesmoComCorteNaPausa() {
    var edits = Edits(keep: [range(0, 1), range(2, 10)], zoom: [])  // a pausa 1–2 foi cortada
    edits.captions = Captions(spoken: "pt-BR", lines: [timed("casa azul", [(0.2, 0.9), (2, 2.5)])])
    edits.setCaptionText(0, "casa e azul")
    let line = edits.captions!.tracks["pt-BR"]![0]
    #expect(line.words?.map(\.start) == [0.2, 0.2, 2])
    #expect(line.kept(in: edits.keep).text == "casa e azul")  // o end de "casa" cairia no corte; o start não
}

@Test func fraseSemPalavrasContinuaSemPalavras() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 0, end: 2, text: "Título")])
    edits.setCaptionText(0, "Outro título")
    #expect(edits.captions?.tracks["pt-BR"]?[0].words == nil)
}

@Test func tirarARepeticaoDoTextoNaoSomeComAsPalavras() {
    var edits = Edits(keep: [range(2, 5)], zoom: [])  // o primeiro "dá pra" caiu no corte
    edits.captions = Captions(spoken: "pt-BR", lines: [timed("dá pra dá pra fazer", [(0, 0.5), (1, 1.5), (2, 2.5), (3, 3.5), (4, 4.5)])])
    edits.setCaptionText(0, "dá pra fazer")
    let line = edits.captions!.tracks["pt-BR"]![0]
    #expect(line.kept(in: edits.keep).text == "dá pra fazer")
    #expect(line.words?.map(\.start) == [2, 3, 4])
}

@Test func timelineEntregaFalaCliquesEZoomsNoTempoEditado() {
    // Mantém 0–2 e 5–8: o vídeo editado tem 5 s.
    var edits = Edits(keep: [range(0, 2), range(5, 8)], zoom: [zoom(1, 6)])
    edits.captions = Captions(spoken: "pt-BR", lines: [
        Caption(start: 0.5, end: 6.5, text: "Oi corte fim",
                words: [Word(text: "Oi", start: 0.5, end: 1), Word(text: "corte", start: 3, end: 4), Word(text: "fim", start: 6, end: 6.5)]),
        Caption(start: 7, end: 7.5, text: "frase"),                 // sem palavras: vai a frase
    ])
    #expect(edits.editedWords() == [Word(text: "Oi", start: 0.5, end: 1), Word(text: "fim", start: 3, end: 3.5),
                                    Word(text: "frase", start: 4, end: 4.5)])  // "corte" caiu no corte
    let events = [InputEvent(t: 1, x: 0.1, y: 0.2, kind: .down), InputEvent(t: 3, x: 0.5, y: 0.5, kind: .down),
                  InputEvent(t: 6, x: 0.3, y: 0.4, kind: .down), InputEvent(t: 6.5, x: 0.3, y: 0.4, kind: .key)]
    #expect(edits.editedClicks(events).map { [$0.t, $0.x, $0.y] } == [[1, 0.1, 0.2], [3, 0.3, 0.4]])
    #expect(edits.editedZooms().map { [$0.start, $0.end] } == [[1, 3]])  // o miolo cortado some, as pontas se juntam

    // Trecho duplicado: o clique e a palavra saem uma vez em cada cópia, em ordem de tempo.
    let doubled = Edits(keep: [range(0, 2), range(0, 2)], zoom: [])
    #expect(doubled.editedClicks(events).map(\.t) == [1, 3])
    var spoken = doubled
    spoken.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 0.5, end: 1, text: "Oi")])
    #expect(spoken.editedWords().map(\.start) == [0.5, 2.5])
}

@Test func timelineDeixaDeForaCliqueForaDaAreaGravada() {
    let edits = Edits(keep: [range(0, 10)], zoom: [])
    let events = [InputEvent(t: 1, x: -1.6, y: 0.5, kind: .down), InputEvent(t: 2, x: 0.5, y: 0.5, kind: .down)]
    #expect(edits.editedClicks(events).map(\.t) == [2])
}

@Test func fraseSemPalavrasComComecoCortadoApareceNoTimeline() {
    var edits = Edits(keep: [range(1, 10)], zoom: [])  // o começo da frase (0,5) caiu no corte
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 0.5, end: 4, text: "frase")])
    #expect(edits.editedWords() == [Word(text: "frase", start: 0, end: 3)])
}

@Test func cortarSilenciosNaoMudaAsLegendasSalvas() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [timed("um dois", [(1, 1.5), (4, 4.5)])])
    let saved = edits.captions
    edits.keepParts { _, r in [range(r.start, 3)] }  // o "dois" cai no corte
    #expect(edits.captions == saved)
    #expect(edits.captions?.kept(in: edits.keep).tracks["pt-BR"]?[0].text == "um")
    edits.trimClip(0, end: 10, duration: 10)  // devolve o trecho
    #expect(edits.captions?.kept(in: edits.keep).tracks["pt-BR"]?[0].text == "um dois")
}

// MARK: S2

@Test func atalhoDeUmaTeclaDesligaDigitandoECombinacaoNao() {
    #expect(EditorShortcut.selectAll.conflictsWithTyping)  // ⌘A no campo seleciona o texto
    #expect(EditorShortcut.playPause.conflictsWithTyping)
    #expect(EditorShortcut.snapping.conflictsWithTyping)
    #expect(EditorShortcut.fitTimeline.conflictsWithTyping)  // ⇧Z escreve um Z maiúsculo
    #expect(EditorShortcut.start.conflictsWithTyping)  // ⌘← vai ao começo da linha no campo
    #expect(EditorShortcut.deleteCommand.conflictsWithTyping)  // ⌘⌫ apaga a linha no campo
    #expect(!EditorShortcut.split.conflictsWithTyping)
    #expect(!EditorShortcut.export.conflictsWithTyping)
    #expect(!EditorShortcut.addZoom.conflictsWithTyping)
}

@Test func rotuloDoAtalhoMostraModificadoresNaOrdemDoMac() {
    #expect(EditorShortcut.redo.label == "⇧⌘Z")
    #expect(EditorShortcut.inspector.label == "⌃⌘I")
    #expect(EditorShortcut.playPause.label == "Espaço")
    #expect(EditorShortcut.back.label == "⇧←")
    #expect(EditorShortcut.duplicateClip.label == "⌘D")
    #expect(EditorShortcut.homeKey.label == "↖")
}

@Test func atalhosNaoSeRepetemNaLista() {
    let keys = EditorShortcut.allCases.map { "\(EditorShortcut.label($0.shortcut))" }
    #expect(Set(keys).count == keys.count)
}

@MainActor @Test func passarOMouseMostraOQuadroSemMoverAAgulha() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    let antes = model.skimming
    defer { model.skimming = antes }
    model.skimming = true
    model.edits = Edits(keep: [range(0, 10)], zoom: [])
    model.seek(to: 2)
    model.skim(to: 4)
    #expect(model.clock.skim == 4)
    #expect(model.clock.time == 2)
    model.skim(to: 30)
    #expect(model.clock.skim == 10)
    model.skim(to: nil)
    #expect(model.clock.skim == nil)
    #expect(model.clock.time == 2)
    model.skim(to: 5)
    model.seek(to: 3)
    #expect(model.clock.skim == nil)
    #expect(model.clock.time == 3)
    model.skim(to: 5)
    model.skimming = false
    #expect(model.clock.skim == nil)
    model.skim(to: 4)
    #expect(model.clock.skim == nil)
}

@Test func arrastarPertoDaBordaRolaMaisRapidoNaPonta() {
    let step = { EditorTimeline.edgeScrollStep(pointer: $0, width: 800) }
    #expect(step(0) == -15)
    #expect(step(50) == -7.5)
    #expect(step(-40) == -15)
    #expect(step(100) == 0)
    #expect(step(400) == 0)
    #expect(step(750) == 7.5)
    #expect(step(900) == 15)
}

@Test func zoomDaLinhaDoTempoMantemOTempoSobOMouseEParaNasPontas() {
    // Minuto 5 sob o mouse a 300 pt: em qualquer escala, rolar para o offset deixa os 300 s exatos em 300 pt.
    for pps in [2.0, 7.3, 40, 400] {
        let x = EditorTimeline.anchoredOffset(time: 300, screen: 300, pps: pps, content: 600 * pps, width: 800)
        #expect(abs((x + 300) / pps - 300) < 1e-9)
    }
    // Perto do começo ou do fim não dá para rolar além do conteúdo.
    #expect(EditorTimeline.anchoredOffset(time: 1, screen: 300, pps: 10, content: 6000, width: 800) == 0)
    #expect(EditorTimeline.anchoredOffset(time: 599, screen: 100, pps: 10, content: 6000, width: 800) == 5200)
}

@Test func tempoArredondaAntesDeSepararOsMinutos() {
    #expect(formatTime(59.96) == "1:00.0")
    #expect(formatTime(119.97) == "2:00.0")
    #expect(formatTime(65.3) == "1:05.3")
}

@Test func inspetorMostraOItemPedidoOuEscolhidoSenaoAAba() {
    let shown = { (requested: InspectorItem?, selected: Set<EditorSelection>, tab: Bool) in
        InspectorItem.shown(requested: requested, selected: selected, tabChosen: tab)
    }
    // Zoom, frase e áudio escolhidos sozinhos mostram o painel; o trecho, só pedido.
    #expect(shown(nil, [.zoom(0)], false) == .item(.zoom(0)))
    #expect(shown(nil, [.caption(2)], false) == .item(.caption(2)))
    #expect(shown(nil, [.media(.audio, 1)], false) == .item(.media(.audio, 1)))
    #expect(shown(nil, [.clip(1)], false) == nil)
    #expect(shown(.item(.clip(1)), [.clip(1)], false) == .item(.clip(1)))
    #expect(shown(.item(.clip(1)), [.clip(0), .clip(1)], false) == .item(.clip(1)))  // vários trechos: o painel muda todos
    #expect(shown(nil, [.zoom(1), .zoom(0)], false) == .item(.zoom(0)))  // vários zooms: o painel de todos, pelo menor índice
    #expect(shown(nil, [.clip(0), .clip(1)], false) == nil)  // trechos nunca abrem sozinhos, nem vários
    #expect(shown(nil, [.zoom(0), .caption(1)], false) == nil)  // tipos misturados sem pedido: a aba
    #expect(shown(.item(.zoom(0)), [.zoom(0), .caption(1)], false) == .item(.zoom(0)))  // pedido (Return): o painel curto
    // A pessoa foi para uma aba: o item segue escolhido, o painel sai.
    #expect(shown(.item(.clip(1)), [.clip(1)], true) == nil && shown(nil, [.zoom(0)], true) == nil)
    // A emenda só enquanto nada está escolhido; sem seleção e sem pedido, a aba.
    #expect(shown(.seam(2), [], false) == .seam(2) && shown(.seam(2), [.clip(0)], false) == nil)
    #expect(shown(nil, [], false) == nil)
    // Seleção mudou: o pedido do trecho acompanha outro trecho; o de outro tipo e a emenda saem.
    #expect(InspectorItem.following(.item(.clip(1)), selected: [.clip(3)]) == .item(.clip(3)))
    #expect(InspectorItem.following(.item(.clip(1)), selected: [.zoom(0)]) == nil)
    #expect(InspectorItem.following(.item(.zoom(1)), selected: [.zoom(0)]) == nil)
    #expect(InspectorItem.following(.seam(2), selected: [.clip(2)]) == nil)
}

@MainActor
@Test func cliqueSimplesNoTrechoNaoTrocaAAbaEOPedidoAbreOInspetor() {
    let key = EditorInspector.shownKey
    let saved = UserDefaults.standard.object(forKey: key)
    defer { UserDefaults.standard.set(saved, forKey: key) }
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.edits = Edits(keep: [range(0, 4), range(10, 14)], zoom: [zoom(1, 3)])
    model.edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 0, end: 2, text: "Oi")])
    UserDefaults.standard.set(false, forKey: key)  // inspetor recolhido
    model.showTab(.sound)
    model.click(.clip(0), at: 1, count: 1, shift: false, command: false)
    #expect(model.inspectorItem == nil && model.inspectorTab == .sound)  // o clique no trecho só leva a agulha
    model.click(.zoom(0), at: 2, count: 1, shift: false, command: false)
    #expect(model.inspectorItem == .item(.zoom(0)))
    #expect(UserDefaults.standard.bool(forKey: key) == false)  // o clique simples não abre o inspetor recolhido
    model.click(.clip(1), at: 5, count: 2, shift: false, command: false)  // duplo clique: o painel do trecho, inspetor aberto
    #expect(model.inspectorItem == .item(.clip(1)) && UserDefaults.standard.bool(forKey: key))
    model.click(.clip(0), at: 1, count: 1, shift: false, command: false)  // com o painel do trecho aberto, ele acompanha
    #expect(model.inspectorItem == .item(.clip(0)))
    model.showTab(.zoom)  // um ícone de aba: a aba, e o trecho segue escolhido
    #expect(model.inspectorItem == nil && model.inspectorTab == .zoom && model.selection == .clip(0))
    model.click(.clip(1), at: 5, count: 1, shift: false, command: false)
    #expect(model.inspectorItem == nil)  // na aba, o clique em outro trecho não traz o painel de volta
    model.click(.zoom(0), at: 2, count: 1, shift: false, command: false)
    model.showTab(.sound)
    model.click(.zoom(0), at: 2, count: 1, shift: false, command: false)
    #expect(model.inspectorItem == .item(.zoom(0)))  // clicar de novo no mesmo zoom traz o painel dele
    model.click(.clip(1), at: 5, count: 1, shift: false, command: false)
    model.openSelectedOptions()  // Return
    #expect(model.inspectorItem == .item(.clip(1)))
    model.deselect()  // Esc ou clique no vazio: volta à aba em que estava
    #expect(model.inspectorItem == nil && model.inspectorTab == .sound)
    model.openTransition(clip: 1)  // o botão da emenda
    #expect(model.inspectorItem == .seam(1) && model.selected.isEmpty)
    model.click(.zoom(0), at: 2, count: 1, shift: false, command: false)
    model.deselect()
    #expect(model.inspectorItem == nil)  // a emenda não volta depois de outro clique
    // A frase: duplo clique leva o cursor ao texto e ela fica escolhida (o ⌫ do campo apaga a letra: `typing`).
    model.click(.caption(0), at: 1, count: 2, shift: false, command: false)
    #expect(model.inspectorItem == .item(.caption(0)) && model.selection == .caption(0) && model.focusCaptionText)
    model.deleteSelection()
    #expect(model.inspectorItem == nil)
}

@Test func painelDoItemSegueOItemQuandoOsIndicesMudam() {
    let old = Edits(keep: [range(0, 4), range(10, 14), range(20, 24)], zoom: [])
    var new = old
    new.keep.remove(at: 0)
    #expect(InspectorItem.seam(2).following(new, from: old) == .seam(1))
    #expect(InspectorItem.item(.clip(0)).following(new, from: old) == nil)
    var dissolve = old
    dissolve.setTransition(1, .dissolve)  // mudar a transição no painel dela não o fecha
    #expect(InspectorItem.seam(1).following(dissolve, from: old) == .seam(1))
}

@MainActor
@Test func tituloDoEditorMostraADataSemTituloEOEscolhidoQuandoHa() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let created = Date(timeIntervalSince1970: 1_800_000_000)
    let project = try Project.create(in: library, date: created)
    try project.save(RecordingInfo(createdAt: created, duration: 5, pixelWidth: 1920, pixelHeight: 1080,
                                   pixelsPerPoint: 2, hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: []))
    #expect(EditorModel(project: project).title == created.formatted(date: .abbreviated, time: .shortened))
    try Library.rename(project, to: "Aula 1")
    #expect(EditorModel(project: project).title == "Aula 1")
}

@Test func grupoFechadoResumeOValorNumaLinha() {
    var edits = Edits(keep: [range(0, 10), range(20, 25)], zoom: [zoom(1, 3)])
    edits.frame.aspect = .vertical
    edits.frame.verticalLayout = .split
    edits.frame.fillsScreen = true
    edits.frame.spacing = Sides(all: 0.08)
    #expect(InspectorGroup.scene.summary(edits, hasCamera: false) == "Padrão · Margem 8%")
}

@Test func abasDoInspetorSeguemAGravacao() {
    // A Cena (fundo, espaçamento, sombra e raio) vale para toda gravação; a aba Moldura saiu.
    // Só a câmera: sem Zoom, Cursor e Teclas; sem som: sem a aba Som; Silêncios sempre, no fim.
    #expect(InspectorGroup.tabs(kind: .camera, presence: false, captions: false, sound: false) == [.scene, .silences])
    #expect(InspectorGroup.tabs(kind: .camera, presence: true, captions: true, sound: true) == [.scene, .camera, .sound, .captions, .silences])
    #expect(InspectorGroup.tabs(kind: .screen, presence: true, captions: true, sound: true)
            == [.scene, .camera, .cursor, .keystrokes, .sound, .zoom, .captions, .silences])
    #expect(InspectorGroup.tabs(kind: .window, presence: false, captions: false, sound: false) == [.scene, .cursor, .keystrokes, .zoom, .silences])
    #expect(InspectorGroup.tabs(kind: nil, presence: false, captions: false, sound: false).first == .scene)
    // O estilo, ajustado uma vez, vem antes da divisória; o que sai da gravação e se revisa a cada vídeo, depois.
    #expect([InspectorGroup.scene, .camera, .cursor, .keystrokes, .sound].allSatisfy { $0.isStyle })
    #expect([InspectorGroup.zoom, .captions, .silences].allSatisfy { !$0.isStyle })
    #expect(Set([InspectorGroup.scene, .zoom, .cursor, .keystrokes, .camera, .captions, .sound, .silences].map { $0.symbol }).count == 8)  // nenhum ícone repetido
    #expect(String(localized: InspectorGroup.scene.title) == "Cena")
}

@Test func resumoDeSilenciosNoInspetor() {
    #expect(InspectorGroup.silenceSummary(minimum: 0.8, running: true, last: nil) == "Procurando…")
    #expect(InspectorGroup.silenceSummary(minimum: 0.8, running: false, last: (0, 0)) == "Nenhum silêncio cortado")
    #expect(InspectorGroup.silenceSummary(minimum: 0.8, running: false, last: (3, 65)) == "3 cortados, 1:05.0 a menos")
    #expect(InspectorGroup.silenceSummary(minimum: 1.5, running: false, last: nil).hasPrefix("Corta a partir de"))
}

@Test func limparLegendasDeixaVazioSemVoltarAGerar() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.clearCaptions()
    #expect(edits.captions?.tracks == [Transcriber.defaultLanguage: []])  // existe vazia: não gera sozinha ao abrir
    edits.startCaptions(spoken: "pt-BR", lines: [Caption(start: 1, end: 2, text: "oi")])
    edits.captions?.tracks["en"] = [Caption(start: 1, end: 2, text: "hi")]
    edits.captions?.language = "en"
    edits.captions?.size = 1.4
    edits.clearCaptions()
    #expect(edits.captions?.tracks == ["pt-BR": []] && edits.captions?.language == "pt-BR" && edits.captions?.size == 1.4)
}

@Test func nomeNoDesfazerDizOQueMudou() {
    let old = Edits(keep: [range(0, 10)], zoom: [])
    var new = old
    new.zoom = [zoom(1, 2)]
    #expect(new.actionName(from: old) == "Zoom")
    new.frame.background = .color("#000000")
    #expect(new.actionName(from: old) == "Zoom e Fundo")
    new.cursor.size = 2
    #expect(new.actionName(from: old) == "Edições")

    var framed = old
    framed.frame.radius = 0.2
    #expect(framed.actionName(from: old) == "Cena")  // raio é da cena; só o fundo é "Fundo"
    var cut = old
    _ = cut.split(atEdited: 4)
    cut.delete([.clip(0)])
    #expect(cut.actionName(from: old) == "Trechos")
    #expect(old.actionName(from: old) == "Edições")
}

@Test func avisoSomeEmOitoSegundosEErroDeSalvarFica() {
    let now = Date(timeIntervalSince1970: 1000)
    var notices = EditorNotice.adding("Não foi possível montar o vídeo", sticky: false, to: [], at: now)
    notices = EditorNotice.adding("Não foi possível salvar as edições", sticky: true, to: notices, at: now)
    #expect(EditorNotice.current(notices, at: now + 7).count == 2)
    let later = EditorNotice.current(notices, at: now + 8)
    #expect(later.map(\.text) == ["Não foi possível salvar as edições"])
    #expect(EditorNotice.current(notices, at: now + 3600).count == 1)
}

@Test func avisosNaoRepetemENaoPassamDeTresSemTirarOErro() {
    let now = Date(timeIntervalSince1970: 1000)
    var notices = EditorNotice.adding("salvar", sticky: true, to: [], at: now)
    for text in ["a", "b", "a", "c", "d"] { notices = EditorNotice.adding(text, sticky: false, to: notices, at: now) }
    #expect(notices.map(\.text) == ["salvar", "c", "d"])
}

// MARK: Fontes por trecho

@Test func desligarEmIntervalosDivideOsTrechosEReligarSegueAFaixa() {
    var edits = Edits(keep: [range(0, 4), range(4, 8), range(8, 12)], zoom: [])
    edits.setSource(.camera, false, clip: 0, hasCamera: true)
    edits.setSource(.camera, false, clip: 1, hasCamera: true)
    #expect(edits.offPieces(.camera, hasCamera: true) == [range(0, 8)])  // encostados viram um só
    edits.setSource(.camera, true, in: range(2, 3), hasCamera: true)
    #expect(edits.offPieces(.camera, hasCamera: true) == [range(0, 2), range(3, 8)])
    edits.applyTrack(.camera)
    #expect(edits.offPieces(.camera, hasCamera: true).isEmpty)          // todos seguem a faixa de novo
}

@Test func telaECameraNuncaFicamAsDuasDesligadas() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.shown.remove(.camera)                                      // "Só a tela"
    edits.setSource(.screen, false, in: range(2, 4), hasCamera: true)
    #expect(edits.isOn(.camera, atEdited: 3, hasCamera: true) && !edits.isOn(.screen, atEdited: 3, hasCamera: true))
    #expect(!edits.isOn(.camera, atEdited: 6, hasCamera: true))      // fora do trecho, continua só a tela
    edits.setSource(.camera, false, in: range(2, 4), hasCamera: true)
    #expect(edits.isOn(.screen, atEdited: 3, hasCamera: true))       // desligar a câmera religa a tela
}

@Test func ligarTelaNumTrechoDoSoEuMostraTelaEEu() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.shown.remove(.screen)                                      // "Só eu"
    edits.setSource(.screen, true, in: range(5, 10), hasCamera: true)
    #expect(!edits.shown.contains(.screen) && edits.isOn(.camera, atEdited: 7, hasCamera: true))
    #expect(!edits.isOn(.screen, atEdited: 2, hasCamera: true) && edits.isOn(.screen, atEdited: 7, hasCamera: true))
}

@Test func semCameraATelaNaoDesligaEOSomSim() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.setSource(.screen, false, clip: 0, hasCamera: false)
    edits.setSource(.screen, false, hasCamera: false)
    #expect(edits.keep[0].sources.isEmpty && edits.shown == Set(Edits.Source.allCases))
    edits.setSource(.system, false, clip: 0, hasCamera: false)
    #expect(edits.offPieces(.system, hasCamera: false) == [range(0, 10)])
}

@Test func dividirTrechoComFonteDesligadaMantemEmCadaMetadeECortarSegue() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.setSource(.microphone, false, in: range(0, 3), hasCamera: false)
    edits.split(atEdited: 5)
    #expect(edits.keep.map { $0.sources[.microphone] } == [false, nil, nil])
    edits.cut([range(1, 2)])                                         // cortar dentro: o mudo continua no conteúdo
    #expect(edits.offPieces(.microphone, hasCamera: false) == [range(0, 2)])  // 0–1 e 2–3 da gravação, encostados
}

@Test func faixaDesligadaEExcecoesDosTrechos() {
    var edits = Edits(keep: [range(0, 4), range(4, 8)], zoom: [])
    #expect(edits.onInTrack(.system, hasCamera: true) && edits.exceptions(.system, hasCamera: true) == 0)
    edits.setSource(.system, false, clip: 1, hasCamera: true)
    #expect(edits.exceptions(.system, hasCamera: true) == 1)
    edits.setSource(.system, false, hasCamera: true)
    #expect(!edits.onInTrack(.system, hasCamera: true) && edits.exceptions(.system, hasCamera: true) == 0)
    edits.setSource(.system, true, hasCamera: true)
    #expect(edits.offPieces(.system, hasCamera: true) == [range(4, 8)])  // o trecho com escolha própria continua mudo
}

@Test func dividirTrechoComEscolhaContaAsDuasMetades() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.setSource(.microphone, false, in: range(0, 4), hasCamera: false)
    #expect(edits.exceptions(.microphone, hasCamera: false) == 1)
    edits.split(atEdited: 2)
    #expect(edits.keep.count == 3 && edits.exceptions(.microphone, hasCamera: false) == 2)
}

@Test func desligarTelaOuCameraNaFaixaNuncaDeixaAsDuasDesligadas() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.setSource(.screen, false, hasCamera: true)
    #expect(!edits.onInTrack(.screen, hasCamera: true) && edits.onInTrack(.camera, hasCamera: true))
    edits.setSource(.camera, false, hasCamera: true)
    #expect(!edits.onInTrack(.camera, hasCamera: true) && edits.onInTrack(.screen, hasCamera: true))
    edits.setSource(.camera, true, hasCamera: true)
    #expect(edits.shown == Set(Edits.Source.allCases))
}

private func writeTestMovie(to url: URL, width: Int, height: Int, halves: ((UInt8, UInt8, UInt8), (UInt8, UInt8, UInt8))) async throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
    ])
    writer.add(input)
    try #require(writer.startWriting(), "\(String(describing: writer.error))")
    writer.startSession(atSourceTime: .zero)
    for i in 0..<20 {  // 2 s a 10 fps
        while !input.isReadyForMoreMediaData {
            try #require(writer.status == .writing, "\(String(describing: writer.error))")
            try await Task.sleep(for: .milliseconds(2))
        }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, try #require(adaptor.pixelBufferPool, "\(String(describing: writer.error))"), &buffer)
        let pixels = try #require(buffer)
        CVPixelBufferLockBaseAddress(pixels, [])
        let (r, g, b) = i < 10 ? halves.0 : halves.1
        let base = CVPixelBufferGetBaseAddress(pixels)!.assumingMemoryBound(to: UInt8.self)
        let rowBytes = CVPixelBufferGetBytesPerRow(pixels)
        for y in 0..<height {
            for x in 0..<width {
                let p = y * rowBytes + x * 4
                base[p] = b; base[p + 1] = g; base[p + 2] = r; base[p + 3] = 255
            }
        }
        CVPixelBufferUnlockBaseAddress(pixels, [])
        adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 10))
    }
    input.markAsFinished()
    await writer.finishWriting()
    try #require(writer.status == .completed, "\(String(describing: writer.error))")
}

@MainActor
@Test func miniaturasCarregamDeQualquerVideoMantendoProporcaoECortes() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "foca-filmstrip-\(UUID().uuidString).foca")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let project = Project(folder: folder)
    try await writeTestMovie(to: project.screenURL, width: 320, height: 180, halves: ((0, 0, 255), (255, 0, 0)))
    try await writeTestMovie(to: project.cameraURL, width: 200, height: 200, halves: ((255, 0, 0), (0, 255, 0)))

    let screen = Filmstrip()
    await screen.load(project.screenURL, timeline: Timeline(keep: [range(0, 2)]), height: 44)
    #expect(screen.images.count == 4 && screen.step == 0.5)
    #expect(abs(screen.aspect - 16.0 / 9.0) < 0.05)

    // Câmera quadrada com a primeira metade cortada: proporção 1:1 e só os quadros verdes (1–2 s).
    let camera = Filmstrip()
    await camera.load(project.cameraURL, timeline: Timeline(keep: [range(1, 2)]), height: 28)
    #expect(camera.images.count == 2 && camera.step == 0.5)
    #expect(abs(camera.aspect - 1.0) < 0.02)
    let first = try #require(camera.images[0])
    var rgba = [UInt8](repeating: 0, count: 4)
    let ctx = CGContext(data: &rgba, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(first, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    #expect(rgba[1] > 180 && rgba[0] < 80)

    #expect(FilmstripRow.frameIndex(at: -0.5, step: 0.5, count: 4) == 0)
    #expect(FilmstripRow.frameIndex(at: 1.2, step: 0.5, count: 4) == 2)
    #expect(FilmstripRow.frameIndex(at: 9.0, step: 0.5, count: 4) == 3)
}

@Test func telaMudandoApareceSoNoInstanteDaTroca() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "foca-tela-\(UUID().uuidString).foca")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let project = Project(folder: folder)
    try await writeTestMovie(to: project.screenURL, width: 320, height: 180, halves: ((0, 0, 255), (255, 0, 0)))
    // Instantes 0, 0,25 … 1,75: de azul para vermelho entre 0,75 e 1.
    let differences = try await SilenceCuts.screenDifferences(project, duration: 2, interval: 0.25) { _ in }
    #expect(differences.count == 7)
    #expect(differences[3] > 0.05)
    #expect(differences.enumerated().allSatisfy { $0.offset == 3 || $0.element < 0.01 })
}

// MARK: Comando foca: o vídeo inteiro editado pelo agente

@Test func reordenarTrechosLevaAMidiaJuntoComOConteudo() {
    var edits = Edits(keep: [range(0, 5), range(10, 20)], zoom: [])
    edits.sounds = [clip(2), clip(8)]                       // em 2: no primeiro trecho; em 8: 3 s dentro do segundo
    let moved = edits.reorderClips([1, 0])
    #expect(moved)
    #expect(edits.keep == [range(10, 20), range(0, 5)])
    #expect(edits.sounds.map(\.start) == [12, 3])
    let invalid = edits.reorderClips([0, 0])
    #expect(!invalid)                     // não é uma ordem dos trechos: nada muda
    #expect(edits.keep == [range(10, 20), range(0, 5)])
}

@Test func manterVariosTrechosTocaNaOrdemDadaComOsCortesDeDentro() {
    var edits = Edits(keep: [range(0, 4), range(6, 30)], zoom: [])  // 4–6 já cortado
    edits.sounds = [clip(1), clip(12)]                      // 12 do editado = 14 da gravação
    edits.keepOnly([range(20, 25), range(0, 10)])           // o fim primeiro, depois o começo
    #expect(edits.keep == [range(20, 25), range(0, 4), range(6, 10)])
    // 1 vai junto com o começo, agora depois do fim; 14 foi cortado e vai com o que vinha depois do corte (20).
    #expect(edits.sounds.map(\.start) == [6, 0])
    edits.keepOnly([range(50, 60)])                         // nada sobraria: fica exatamente o pedido
    #expect(edits.keep == [range(50, 60)])
}

@Test func cortarIntervaloQueCaiEmDoisTrechos() {
    var edits = Edits(keep: [range(0, 10), range(20, 30)], zoom: [])
    edits.sounds = [clip(15)]                               // 5 s dentro do segundo trecho
    let cut = edits.cut([range(8, 22)])
    #expect(cut)                      // o fim do primeiro e o começo do segundo
    #expect(edits.keep == [range(0, 8), range(22, 30)])
    #expect(edits.sounds[0].start == 11)                    // perdeu os 2 s de cada lado da emenda
    let all = edits.cut([range(0, 100)])
    #expect(!all)                    // tudo: não corta
    #expect(edits.keep == [range(0, 8), range(22, 30)])
}

@Test func mudarAsDuasPontasDeUmaVezNaoTravaNaPontaAntiga() {
    var edits = Edits(keep: [range(0, 5), range(10, 20)], zoom: [zoom(2, 4)])
    edits.trimClip(0, start: 6, end: 8, duration: 30)       // o trecho anda para depois do fim antigo
    #expect(edits.keep[0] == range(6, 8))
    edits.resizeZoom(0, start: 10, end: 12, duration: 30)
    #expect(edits.zoom[0].start == 10 && edits.zoom[0].end == 12 && edits.zoom[0].manual)
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 0, end: 1, text: "Oi")])
    edits.resizeCaption(0, start: 3, end: 5, duration: 30)
    #expect(edits.captions?.tracks["pt-BR"]?[0].start == 3 && edits.captions?.tracks["pt-BR"]?[0].end == 5)
    var sound = clip(0, 10)
    sound.fadeOut = 8
    edits.sounds = [sound]
    edits.setFade(.audio, 0, in: 5, out: 1)                  // a saída antiga (8) não segura a entrada nova
    #expect(edits.sounds[0].fadeIn == 5 && edits.sounds[0].fadeOut == 1)
}

@Test func caminhoDoEditsViraOItemDoEditor() {
    var edits = Edits(keep: [range(0, 5), range(5, 10)], zoom: [zoom(1, 2)])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 0, end: 1, text: "Oi")])
    #expect(EditorContext.selection("keep[1]", in: edits) == .clip(1))
    #expect(EditorContext.selection("zoom[0]", in: edits) == .zoom(0))
    #expect(EditorContext.selection(#"captions.tracks["pt-BR"][0]"#, in: edits) == .caption(0))
    #expect(EditorContext.selection("audio.voice", in: edits) == nil)  // a voz não é um item selecionável
    #expect(EditorContext.selection("keep[2]", in: edits) == nil)                       // não existe
    #expect(EditorContext.selection(#"captions.tracks["en-US"][0]"#, in: edits) == nil)  // não é o idioma mostrado
    #expect(EditorContext.selection("sounds[0]", in: edits) == nil && EditorContext.selection("zoom", in: edits) == nil)
}

@Test func mesmaPastaComOuSemBarraNoFim() {
    #expect(EditorContext.same(URL(filePath: "/tmp/x.foca", directoryHint: .isDirectory), "/tmp/x.foca"))
    #expect(EditorContext.same(URL(filePath: "/tmp/x.foca"), "/tmp/x.foca/"))
    #expect(!EditorContext.same(URL(filePath: "/tmp/x.foca", directoryHint: .isDirectory), "/tmp/y.foca"))
}

@Test func audioTrocadoFicaNoMesmoLugar() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 20)], zoom: [])
    var whole = MediaClip(file: "musica.m4a", start: 2, length: 3, volume: 0.5, lane: 1)
    whole.fadeIn = 0.5
    edits.sounds = [whole, MediaClip(file: "efeito.m4a", start: 8, offset: 1, length: 2)]
    edits.replaceMedia(.audio, 0, file: "musica 2.m4a", fileLength: 4, oldFileLength: 3, videoDuration: 20)
    let clip = edits.sounds[0]
    #expect(clip.file == "musica 2.m4a" && clip.start == 2 && clip.length == 4 && clip.lane == 1)  // tocava inteiro: o novo inteiro
    #expect(clip.volume == 0.5 && clip.fadeIn == 0.5)
    edits.replaceMedia(.audio, 1, file: "efeito 2.m4a", fileLength: 2.5, oldFileLength: 10, videoDuration: 20)
    #expect(edits.sounds[1].offset == 1 && edits.sounds[1].length == 1.5)  // aparado: continua aparado, dentro do novo
}

@Test func rolagemDaBordaAceleraAteQuinzePontosEParaNoMeio() {
    #expect(EditorTimeline.edgeScrollStep(pointer: 0, width: 800) == -15)
    #expect(EditorTimeline.edgeScrollStep(pointer: 50, width: 800) == -7.5)
    #expect(EditorTimeline.edgeScrollStep(pointer: 400, width: 800) == 0)
    #expect(EditorTimeline.edgeScrollStep(pointer: 750, width: 800) == 7.5)
    #expect(EditorTimeline.edgeScrollStep(pointer: 800, width: 800) == 15)
    #expect(EditorTimeline.edgeScrollStep(pointer: 900, width: 800) == 15)  // além da borda
}

// MARK: Idioma da fala

@Test func candidatosSaoOsPreferidosSuportadosSemRepetirALinguaEAteTres() {
    #expect(Transcriber.candidates(from: ["pt-BR", nil, "en-US", "en-GB", "es-ES", "fr-FR"]) == ["pt-BR", "en-US", "es-ES"])
    #expect(Transcriber.candidates(from: [nil, nil]).isEmpty)
}

@Test func idiomaDaFalaEODeMaiorConfiancaEEmEmpateOPrimeiro() {
    #expect(Transcriber.best([("pt-BR", 0.4), ("en-US", 0.9), ("es-ES", 0.7)]) == "en-US")
    #expect(Transcriber.best([("pt-BR", 0), ("en-US", 0)]) == "pt-BR")
    #expect(Transcriber.best([]) == nil)
}

@Test func trechoMostraAEscolhaDeleOuAFaixa() {
    var edits = Edits(keep: [range(0, 5), range(5, 10)], zoom: [])
    #expect(edits.sourceOn(.screen, clip: 0, hasCamera: true) && edits.sourceOn(.camera, clip: 1, hasCamera: true))
    edits.setSource(.screen, false, hasCamera: true)  // a faixa sem tela
    edits.setSource(.screen, true, clip: 1, hasCamera: true)  // o trecho 2 escolhe a tela
    #expect(!edits.sourceOn(.screen, clip: 0, hasCamera: true))
    #expect(edits.sourceOn(.screen, clip: 1, hasCamera: true))
    #expect(!edits.sourceOn(.screen, clip: 9, hasCamera: true))  // trecho que não existe
}

@Test func teclasDeEscreverVaoParaOCampoDoPopover() {
    #expect(PopoverTyping.isTextKey(keyCode: 124, modifiers: [], character: nil))          // →
    #expect(PopoverTyping.isTextKey(keyCode: 123, modifiers: .command, character: nil))    // ⌘←
    #expect(PopoverTyping.isTextKey(keyCode: 49, modifiers: [], character: " "))           // espaço
    #expect(PopoverTyping.isTextKey(keyCode: 38, modifiers: .shift, character: "J"))
    #expect(PopoverTyping.isTextKey(keyCode: 0, modifiers: .command, character: "a"))      // ⌘A
    #expect(!PopoverTyping.isTextKey(keyCode: 36, modifiers: [], character: "\r"))         // Return
    #expect(!PopoverTyping.isTextKey(keyCode: 53, modifiers: [], character: nil))          // Esc
    #expect(!PopoverTyping.isTextKey(keyCode: 6, modifiers: .command, character: "z"))     // ⌘Z continua no menu
}

@MainActor
@Test func painelDoTrechoValeParaTodosOsSelecionadosSoSeEleEstaNaSelecao() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.edits = Edits(keep: [TimeRange(start: 0, end: 2), TimeRange(start: 2, end: 4), TimeRange(start: 4, end: 6),
                               TimeRange(start: 6, end: 8)], zoom: [])
    model.selected = [.clip(3), .clip(0), .clip(2), .zoom(0)]
    #expect(model.clipTargets(2) == [0, 2, 3])
    #expect(model.clipTargets(1) == [1])  // fora da seleção: só ele
}

@Test func agulhaNumSegundoCortadoVaiParaAEmenda() {
    let timeline = Timeline(keep: [TimeRange(start: 2, end: 5), TimeRange(start: 10, end: 12)])
    #expect(timeline.editedTimeOrSplice(3) == 1)
    #expect(timeline.editedTimeOrSplice(0.9) == 0)  // antes do primeiro trecho: o começo
    #expect(timeline.editedTimeOrSplice(7) == 3)  // entre os dois: a emenda
    #expect(timeline.editedTimeOrSplice(20) == 5)  // depois de tudo: o fim
}

@Test func arrastoDeUmZoomApagadoNaoLeForaDaLista() {
    let edits = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: [ZoomSegment(start: 1, end: 3, x: 0.5, y: 0.5)])
    #expect(edits.zoomEditedPieces(0).count == 1)
    #expect(edits.zoomEditedPieces(1).isEmpty)  // ⌘Z ou apagar no meio do arrasto: o passo seguinte não fecha o app
    #expect([1, 2][safe: 2] == nil && [1, 2][safe: 1] == 2)
}

@Test func travaDoEditsJsonNaoPerdeMudancaDeQuemGravaJunto() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "trava-\(UUID().uuidString).foca")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let project = Project(folder: folder)
    try project.save(Edits(keep: [], zoom: []))
    // Vários "comandos foca" ao mesmo tempo, cada um lê, soma um trecho e grava: com a trava, nenhum se perde.
    await withTaskGroup(of: Void.self) { group in
        for i in 0..<20 {
            group.addTask {
                try? project.lockingEdits {
                    var edits = try JSONDecoder().decode(Edits.self, from: Data(contentsOf: project.editsURL))
                    edits.keep.append(TimeRange(start: Double(i), end: Double(i) + 0.5))
                    try project.save(edits)
                }
            }
        }
    }
    let final = try JSONDecoder().decode(Edits.self, from: Data(contentsOf: project.editsURL))
    #expect(final.keep.count == 20)
}

@Test func mouseForaDaAreaGravadaContaComoTelaParada() {
    // 10 s mexendo o mouse: os 6 primeiros dentro da área gravada, os outros noutro monitor (x > 1).
    let events = (0..<100).map { (i: Int) -> InputEvent in
        let wiggle = Double(i % 2) * 0.05
        let x: Double = i < 60 ? 0.3 + wiggle : 1.4 + wiggle
        return InputEvent(t: Double(i) * 0.1, x: x, y: 0.5, kind: .move)
    }
    let windows = Int((10 / SilenceCuts.step).rounded(.up))
    let actions = StillScreen.actions(events, windows: windows)
    #expect(actions.prefix(Int(5.5 / SilenceCuts.step)).allSatisfy { $0 })  // dentro: mexendo
    #expect(actions.suffix(Int(3.5 / SilenceCuts.step)).allSatisfy { !$0 })  // fora: parado, como se não mexesse
    #expect(SilenceCuts.activity(events, windows: windows).allSatisfy { $0 })  // o corte de silêncio continua contando tudo
}

@Test func semCameraGravadaATelaNaoSeDesligaEOOrbeNaoMexeNasFontes() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 5), TimeRange(start: 5, end: 10)], zoom: [])
    edits.camera.look = .orb  // o orbe enfeita a tela; não é uma câmera que se liga e desliga
    #expect(!edits.isOn(.camera, atEdited: 2, hasCamera: false) && edits.isOn(.screen, atEdited: 2, hasCamera: false))
    edits.setSource(.screen, false, clip: 1, hasCamera: false)  // a tela é o vídeo: não sai
    edits.setSource(.camera, true, clip: 1, hasCamera: false)
    edits.setSource(.screen, false, hasCamera: false)
    #expect(edits.keep[1].sources.isEmpty && edits.shown == Set(Edits.Source.allCases))
    #expect(edits.onInTrack(.screen, hasCamera: false) && edits.isOn(.screen, atEdited: 7, hasCamera: false))
}

@Test func legendaDeUmIdiomaComVozPropriaMudaDeTempoSozinha() {
    var edits = Edits(keep: [range(0, 20)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 1, end: 3, text: "oi"), Caption(start: 4, end: 6, text: "tchau")])
    edits.captions?.tracks["en-US"] = [Caption(start: 1, end: 3, text: "hi"), Caption(start: 4, end: 6, text: "bye")]
    edits.captions?.tracks["es-ES"] = [Caption(start: 1, end: 3, text: "hola"), Caption(start: 4, end: 6, text: "adiós")]
    // Sem voz própria, as traduções seguem juntas.
    edits.captions?.language = "en-US"
    edits.resizeCaption(0, start: 1.5, duration: 20)
    #expect(edits.captions?.tracks["pt-BR"]?[0].start == 1.5 && edits.captions?.tracks["es-ES"]?[0].start == 1.5)
    // Com blocos de voz em inglês, a legenda em inglês tem o tempo da voz dela.
    edits.sounds = [MediaClip(file: "fala-00.m4a", start: 1, length: 2)]
    edits.sounds[0].language = "en-US"
    edits.resizeCaption(1, start: 4.4, duration: 20)
    #expect(edits.captions?.tracks["en-US"]?[1].start == 4.4)
    #expect(edits.captions?.tracks["pt-BR"]?[1].start == 4 && edits.captions?.tracks["es-ES"]?[1].start == 4)
    // E mexer no português não arrasta o inglês.
    edits.captions?.language = "pt-BR"
    edits.resizeCaption(1, start: 4.2, duration: 20)
    #expect(edits.captions?.tracks["es-ES"]?[1].start == 4.2 && edits.captions?.tracks["en-US"]?[1].start == 4.4)
}

@Test func fonteDaFraseVemDoIdiomaFaladoEPassaParaAsTraducoes() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 0, end: 1, text: "oi"), Caption(start: 1, end: 2, text: "tchau")])
    edits.captions?.tracks["en-US"] = [Caption(start: 0, end: 1, text: "hi"), Caption(start: 1, end: 2, text: "bye")]
    edits.captions?.tracks["ja-JP"] = [Caption(start: 0, end: 2, text: "dub")]  // outro número de frases: não alinha
    edits.applyCaptionSources([.microphone, .system])
    #expect(edits.captions?.tracks["en-US"]?.map(\.source) == [.microphone, .system])
    #expect(edits.captions?.tracks["ja-JP"]?.first?.source == nil)
    edits.captions?.language = "en-US"
    #expect(edits.captionSource(1) == .system && edits.captionSource(5) == nil)
    edits.captions?.language = "ja-JP"
    #expect(edits.captionSource(0) == nil)
    edits.applyCaptionSources([.system])  // número de frases mudou: nada muda
    #expect(edits.captions?.tracks["pt-BR"]?.map(\.source) == [.microphone, .system])
}

// MARK: Chat: as cenas com o agente falso
//
// Um `claude` e um `codex` de mentira (Tests/FocaTests/AgenteFalso) vão na frente do PATH: cada cena roda do começo ao
// fim sem gastar plano. O roteiro vai no texto do pedido ("roteiro:trava"); o cabeçalho do script lista todos.

@MainActor @Test func coresDasTeclasSaoOitoParesEOPadraoEOEscuro() {
    let style = KeystrokeStyle()
    #expect(KeystrokeOptions.colors.count == 8 && Set(KeystrokeOptions.colors.map(\.id)).count == 8)
    #expect(String(localized: KeystrokeOptions.current(style.bezelColor, style.textColor).name) == "Escuro")
    #expect(String(localized: KeystrokeOptions.current(KeystrokeStyle.light.bezel.lowercased(), KeystrokeStyle.light.text).name) == "Claro")
    #expect(String(localized: KeystrokeOptions.current("#123456FF", "#FFFFFFFF").name) == "Personalizada")  // fora da lista, aparece a mais
}

@Test func corHexadecimalEHsbVoltamIguaisEHexInvalidoNaoVale() throws {
    for hex in ["#000000", "#FFFFFF", "#FF0000", "#00FF00", "#0000FF", "#42825F", "#B4B4BA", "#0A84FF", "#FFCC0A", "#808080", "#010203"] {
        #expect(try #require(HSB(hex: hex)).hex == hex)
    }
    for step in stride(from: 0, through: 255, by: 15) {  // uma grade das cores, nos três canais
        let hex = String(format: "#%02X%02X%02X", step, 255 - step, (step * 7) % 256)
        #expect(HSB(hex: hex)?.hex == hex)
    }
    #expect(HSB(hex: "42825f")?.hex == "#42825F")  // sem o "#" e em minúsculas
    let blue = try #require(HSB(hex: "#0000FF"))
    #expect(abs(blue.hue - 2.0 / 3) < 1e-9 && blue.saturation == 1 && blue.brightness == 1)
    #expect(HSB(hex: "#12345") == nil && HSB(hex: "#1234567") == nil && HSB(hex: "#GGGGGG") == nil && HSB(hex: "+12345") == nil)
}

@Test func bordaQueSomeAcompanhaARolagemNasDuasPontas() {
    let content = CGSize(width: 300, height: 1000)
    func scrolled(_ y: CGFloat) -> ScrollEdgeFade.Scrolled {
        ScrollEdgeFade.scrolled(visible: CGRect(x: 0, y: y, width: 300, height: 400), content: content, axis: .vertical)
    }
    #expect(scrolled(0) == .init(start: 0, end: 28))      // no topo: nada em cima, a de baixo cheia
    #expect(scrolled(10) == .init(start: 10, end: 28))    // rolando: a de cima cresce com a rolagem
    #expect(scrolled(600) == .init(start: 28, end: 0))    // no fim: a de baixo some
    // Conteúdo que cabe: nenhuma das duas.
    #expect(ScrollEdgeFade.scrolled(visible: CGRect(x: 0, y: 0, width: 300, height: 400), content: CGSize(width: 300, height: 300),
                                  axis: .vertical) == .init(start: 0, end: 0))
}

@Test func sliderPadraoLeOQueSeDigitaNaUnidadeQueMostra() {
    #expect(ValueSlider.text(0.31, .percent) == "31%" && ValueSlider.editable(0.31, .percent) == "31")
    #expect(ValueSlider.parse("31", .percent) == 0.31 && ValueSlider.parse("31%", .percent) == 0.31)
    #expect(ValueSlider.parse("1,5", .times) == 1.5 && ValueSlider.parse("1.5×", .times) == 1.5)
    #expect(ValueSlider.parse("0,25 s", .seconds) == 0.25)
    #expect(ValueSlider.parse("1:05.5", .time) == 65.5 && ValueSlider.parse("90", .time) == 90)
    #expect(ValueSlider.parse("50", .relative(0.1)) == 0.05)
    #expect(ValueSlider.parse("135°", .degrees) == 135)
    #expect(ValueSlider.parse("abc", .percent) == nil && ValueSlider.parse("", .times) == nil)
    #expect(ValueSlider.unit(.percent, range: 0...1) == 0.01 && ValueSlider.unit(.degrees, range: 0...360) == 1)
    #expect(ValueSlider.snapped(0.123, step: 0.25, in: 0...8) == 0)
    // Décimos em segundos e em "×": 1,76 s vira 1,8; a ampliação que começa em 1,25 anda 1,3, 1,4…
    #expect(ValueSlider.grid(.seconds) == 0.1 && ValueSlider.grid(.times) == 0.1 && ValueSlider.grid(.percent) == nil)
    #expect(ValueSlider.snapped(1.76, step: 0.1, in: 0.4...3) == 1.8)
    #expect(ValueSlider.snapped(1.25, step: 0.1, in: 1.25...4) == 1.3 && ValueSlider.snapped(1.31, step: 0.1, in: 1.25...4) == 1.3)
    #expect(ValueSlider.snapped(4, step: 0.1, in: 1.25...4) == 4)
    // Digitando, só número: letras, a segunda vírgula e o sinal de menos (sem negativos na faixa) não entram.
    #expect(ValueSlider.typeable("3a1%", .percent, negative: false) == "31")
    #expect(ValueSlider.typeable("1,5,2×", .times, negative: false) == "1,52")
    #expect(ValueSlider.typeable("-5", .percent, negative: false) == "5" && ValueSlider.typeable("-5", .number(0), negative: true) == "-5")
    #expect(ValueSlider.typeable("1:05.5x", .time, negative: false) == "1:05.5" && ValueSlider.typeable("1:05", .seconds, negative: false) == "105")
}

@Test func animadosDoMacSeguemOCatalogoEOsDesconhecidosFicamNoFimComONomeDoArquivo() {
    let catalog = #"{"assets":[{"id":"B","accessibilityLabel":"Seals","preferredOrder":5},{"id":"A","accessibilityLabel":"Tahiti Waves","preferredOrder":4},{"id":"Z","accessibilityLabel":"Não baixado","preferredOrder":1}]}"#
    let files = ["B", "X", "A"].map { URL(filePath: "/v/\($0).mov") }
    let list = MacAerials.merge(files: files, catalog: Data(catalog.utf8))
    #expect(list.map(\.name) == ["Tahiti Waves", "Seals", "X"])
    #expect(list.map(\.url.lastPathComponent) == ["A.mov", "B.mov", "X.mov"])
}

@Test func animadosDoMacComCatalogoQuebradoOuAusenteDaListaVazia() {
    let files = [URL(filePath: "/v/A.mov")]
    #expect(MacAerials.merge(files: files, catalog: Data("{".utf8)).isEmpty)
    #expect(MacAerials.merge(files: files, catalog: Data(#"{"assets":[{"accessibilityLabel":"sem id"}]}"#.utf8)).isEmpty)
    #expect(MacAerials.merge(files: files, catalog: nil).isEmpty)
}

@MainActor
@Test func relogioArredondaParaDecimosComoOTexto() {
    let clock = PlayheadClock()
    clock.time = 0.04
    #expect(clock.tenths == 0)
    clock.time = 0.06
    #expect(clock.tenths == 1)
    clock.time = -2
    #expect(clock.tenths == 0)
    clock.time = 65.44
    #expect(formatTime(Double(clock.tenths) / 10) == formatTime(65.44))
}

@Test func papelDeParedeDinamicoGanhaUmaVersaoPorMomentoDoDia() {
    // As posições do sol do Big Sur do macOS: a mesma foto (4) vale de manhã alta e de tarde alta.
    let sun: [(a: Any, z: Double, i: Int)] = [(10, 100, 0), ("-25", 70, 1), ("-9", 80, 2), (0, 90, 3), (25, 110, 4), (25, 250, 4),
                                              (10, 260, 5), (0, 270, 6), ("-9", 280, 7), ("-25", 290, 1)]
    let solar = DayTime.frames(kind: "solar", plist: ["si": sun.map { ["a": $0.a, "z": $0.z, "i": $0.i] as [String: Any] }])
    #expect(solar == [.init(time: .dawn, index: 3), .init(time: .morning, index: 0), .init(time: .day, index: 4),
                      .init(time: .afternoon, index: 5), .init(time: .sunset, index: 6), .init(time: .night, index: 1)])
    #expect(DayTime.frames(kind: "apr", plist: ["l": 0, "d": 1]) == [.init(time: .day, index: 0), .init(time: .night, index: 1)])
    let hours = DayTime.frames(kind: "h24", plist: ["ti": [["t": 0.3, "i": 0], ["t": 0.5, "i": 1], ["t": 0.9, "i": 2]]])
    #expect(hours == [.init(time: .morning, index: 0), .init(time: .day, index: 1), .init(time: .night, index: 2)])
    #expect(DayTime.frames(kind: "outro", plist: [:]).isEmpty)
}

@Test func versaoDoDiaSeReconheceNoNomeDoArquivoENoDoAnimado() {
    let name = DayTime.variantName("Big Sur", .night)
    #expect(name == "Big Sur (Noite)")
    #expect(DayTime.split(variantName: name)?.base == "Big Sur" && DayTime.split(variantName: name)?.time == .night)
    #expect(DayTime.split(variantName: "Big Sur") == nil && DayTime.split(variantName: " (Noite)") == nil)
    #expect(DayTime.split(aerialName: "Tahoe Evening")?.scene == "Tahoe" && DayTime.split(aerialName: "Tahoe Evening")?.time == .afternoon)
    #expect(DayTime.split(aerialName: "Palau Coral") == nil && DayTime.split(aerialName: "Night") == nil)
}

@Test func animadosDaMesmaCenaViramUmCardNaOrdemDoDia() {
    func video(_ name: String) -> MacAerials.Video { .init(url: URL(filePath: "/a/\(name).mov"), name: name) }
    let scenes = MacAerials.scenes([video("Tahoe Night"), video("Palau Coral"), video("Tahoe Morning"), video("Seals"), video("Tahoe Day")])
    #expect(scenes.map { $0.map(\.name) } == [["Tahoe Morning", "Tahoe Day", "Tahoe Night"], ["Palau Coral"], ["Seals"]])
}

@Test func miniaturaDinamicaCobreOQuadroComUmaFaixaPorVersao() {
    let size = CGSize(width: 100, height: 75)
    let two = DayTime.bands(count: 2, size: size)  // claro e escuro: duas metades retas
    #expect(two.map { $0[0].x } == [0, 50] && two[1][1].x == 100 && two[0][3].x == 0)
    let six = DayTime.bands(count: 6, size: size)  // inclinadas: a primeira começa antes da borda embaixo e a última passa dela em cima
    #expect(six.count == 6 && six[0][0].x < 0 && six[0][3].x == 0 && abs(six[5][2].x - (size.width + 35)) < 0.001 && abs(six[5][1].x - 100) < 0.001)
    for (a, b) in zip(six, six.dropFirst()) { #expect(a[1] == b[0] && a[2] == b[3]) }  // encostadas, sem vão
    #expect(DayTime.bands(count: 0, size: size).isEmpty)
}

/// Um papel de parede quadrado com um desenho torto; espelhado, as mesmas cores ficam em outro lugar.
private func wallpaperImage(mirrored: Bool = false) -> CGImage {
    let side: CGFloat = 240
    let context = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    if mirrored { context.translateBy(x: side, y: 0); context.scaleBy(x: -1, y: 1) }
    for (color, rect) in [(CGColor(srgbRed: 0.1, green: 0.2, blue: 0.5, alpha: 1), CGRect(x: 0, y: 0, width: 1, height: 1)),
                          (CGColor(srgbRed: 0.9, green: 0.6, blue: 0.2, alpha: 1), CGRect(x: 0, y: 0.5, width: 0.4, height: 0.3)),
                          (CGColor(srgbRed: 0.3, green: 0.8, blue: 0.4, alpha: 1), CGRect(x: 0.55, y: 0.25, width: 0.3, height: 0.2))] {
        context.setFillColor(color)
        context.fill(CGRect(x: rect.minX * side, y: rect.minY * side, width: rect.width * side, height: rect.height * side))
    }
    return context.makeImage()!
}

/// A foto que a gravação tira da mesa: o papel de parede ampliado até preencher a tela (cortado no centro), noutro tamanho
/// e com metade do brilho, como saiu numa gravação real.
private func screenPhoto(of wallpaper: CGImage, aspect: Double) -> CGImage {
    let side = CGFloat(wallpaper.width), height = side / aspect
    let visible = wallpaper.cropping(to: CGRect(x: 0, y: (side - height) / 2, width: side, height: height))!
    let size = CGSize(width: 300, height: (300 / aspect).rounded())
    let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(gray: 0, alpha: 1))
    context.fill(CGRect(origin: .zero, size: size))
    context.setAlpha(0.5)
    context.draw(visible, in: CGRect(origin: .zero, size: size))
    return context.makeImage()!
}

@Test func fotoDaMesaBateComOPapelDeParedeEmQualquerProporcaoDeTela() async {
    let wallpaper = wallpaperImage(), mirrored = wallpaperImage(mirrored: true)
    for aspect in [16.0 / 10, 16.0 / 9, 2940.0 / 1912] {
        let photo = screenPhoto(of: wallpaper, aspect: aspect)
        let shot = WallpaperMatch.signature(photo, aspect: aspect)!
        #expect(WallpaperMatch.distance(shot, WallpaperMatch.signature(wallpaper, aspect: aspect)!) < WallpaperMatch.limit)
        #expect(WallpaperMatch.distance(shot, WallpaperMatch.signature(mirrored, aspect: aspect)!) > WallpaperMatch.limit)  // as mesmas cores noutro lugar
    }
    let photo = screenPhoto(of: wallpaper, aspect: 16 / 10)
    let other = WallpaperMatch.Found(url: URL(filePath: "/w/Outro.heic")), bigSur = WallpaperMatch.Found(url: URL(filePath: "/w/Big Sur.heic"), time: .sunset)
    #expect(await WallpaperMatch.find(photo, among: [(other, mirrored), (bigSur, wallpaper)]) == bigSur)
    #expect(await WallpaperMatch.find(photo, among: [(other, mirrored)]) == nil)
}

@Test func semCandidatoAbaixoDoLimiteNaoHaPapelDeParede() {
    let photo = [1.0, 1, 1, 0]
    #expect(WallpaperMatch.closest(to: photo, among: [("longe", [0, 0, 0, 1]), ("perto", [1, 1, 1, 0.1]), ("igual", photo)]) == "igual")
    #expect(WallpaperMatch.closest(to: photo, among: [("longe", [0, 0, 0, 1]), ("perto", [1, 1, 1, 0.1])]) == "perto")
    #expect(WallpaperMatch.closest(to: photo, among: [("longe", [0, 0, 0, 1])]) == nil)
    #expect(WallpaperMatch.closest(to: photo, among: [(String, [Double])]()) == nil)
}

@Test func papeisDeParedeComHorariosVemPrimeiroNaCena() {
    let urls = ["Mac Blue", "Big Sur", "iMac Pink", "Catalina"].map { URL(filePath: "/w/\($0).heic") }
    let ordered = SceneContents.timedFirst(urls) { ["Big Sur", "Catalina"].contains($0.deletingPathExtension().lastPathComponent) }
    // Os com versões do dia na frente; dentro de cada grupo, a ordem de antes.
    #expect(ordered.map { $0.deletingPathExtension().lastPathComponent } == ["Big Sur", "Catalina", "Mac Blue", "iMac Pink"])
}

@Test func pecaDaFotoDaMesaSoApareceDepoisDeComparar() {
    let photo = URL(filePath: "/p/desktop.heic"), bigSur = URL(filePath: "/w/Big Sur.heic")
    // Antes de comparar a foto fica de fora: apareceria e sumiria quando o papel de parede do Mac batesse.
    #expect(WallpaperMatch.isPending(nil, desktop: photo, wallpapers: [bigSur]))
    #expect(!WallpaperMatch.showsPhoto(nil, desktop: photo, wallpapers: [bigSur]))
    // Decidido: aparece só quando nenhum bateu, e não há mais o que comparar.
    #expect(WallpaperMatch.showsPhoto(.some(nil), desktop: photo, wallpapers: [bigSur]))
    #expect(!WallpaperMatch.showsPhoto(.some(.init(url: bigSur)), desktop: photo, wallpapers: [bigSur]))
    #expect(!WallpaperMatch.isPending(.some(nil), desktop: photo, wallpapers: [bigSur]))
    // Sem foto na gravação: a mesa de agora (um arquivo da lista) aparece sem comparar, e o degradê espera a lista carregar.
    #expect(WallpaperMatch.showsPhoto(nil, desktop: bigSur, wallpapers: [bigSur]))
    #expect(!WallpaperMatch.isPending(nil, desktop: bigSur, wallpapers: [bigSur]))
    #expect(WallpaperMatch.showsPhoto(nil, desktop: nil, wallpapers: [bigSur]))
    #expect(!WallpaperMatch.showsPhoto(nil, desktop: nil, wallpapers: []))
}

@Test func animadoComClaroEEscuroViraUmCardSemAVersaoEmPe() {
    let catalog = #"{"assets":[{"id":"L","accessibilityLabel":"macOS","variant":{"appearance":"light","orientation":"landscape"}},"#
        + #"{"id":"LP","accessibilityLabel":"macOS","variant":{"appearance":"light","orientation":"portrait"}},"#
        + #"{"id":"D","accessibilityLabel":"macOS","variant":{"appearance":"dark","orientation":"landscape"}},"#
        + #"{"id":"S","accessibilityLabel":"Seals","variant":"formato novo"}]}"#
    let files = ["L", "LP", "D", "S"].map { URL(filePath: "/v/\($0).mov") }
    let list = MacAerials.merge(files: files, catalog: Data(catalog.utf8))
    #expect(list.map(\.url.lastPathComponent) == ["L.mov", "D.mov", "S.mov"])  // a em pé sai; o variant estranho não derruba a lista
    #expect(MacAerials.scenes(list).map { $0.map(\.time) } == [[.day, .night], [nil]])
}

@Test func exportacaoTemTitulosCurtosParaResolucao() {
    #expect(ExportSettings.Resolution.allCases.map(\.title) == ["Original", "HD", "Full HD", "Quad HD", "4K"])
}

@Test func gifUsaOIntervaloEntreUmEVinteSegundos() {
    #expect(GIFWindow.initial(at: 0, duration: 40, range: range(2, 6)) == 2...6)
    #expect(GIFWindow.initial(at: 0, duration: 40, range: range(8, 36)) == 8...28)
    #expect(GIFWindow.initial(at: 0, duration: 40, range: range(39.8, 40)) == 39...40)
    #expect(GIFWindow.initial(at: 0, duration: 0.8, range: range(0.3, 0.6)) == 0...0.8)
}

@MainActor
@Test func cancelarGIFDevolveOIntervaloSeOsTemposContinuamIguais() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.edits = Edits(keep: [range(0, 10)], zoom: [])
    model.range = range(2, 6)
    model.startGIFWindow()
    #expect(model.gifWindow == 2...6 && model.range == nil)
    model.gifWindow = 3...7
    model.edits.split(atEdited: 5)
    model.gifWindow = nil
    #expect(model.range == range(2, 6))
    model.gifWindow = 2...6
    model.edits.trimToPlayhead(atEdited: 1, keepAfter: true)
    model.gifWindow = nil
    #expect(model.range == nil)
    model.player.pause()
}

@Test func legendaDoIntervaloComecaEmZeroEParaNoFimDaEscolha() {
    let e = edits([range(0, 4, speed: 2), range(0, 4)], [Caption(start: 1, end: 3, text: "oi")])
    #expect(e.srtCues(language: "pt-BR", range: range(1, 4)) == [
        SRT.Cue(start: 0, end: 0.5, text: "oi"), SRT.Cue(start: 2, end: 3, text: "oi")
    ])
    #expect(e.srtCues(language: "pt-BR", range: range(1.5, 3)).isEmpty)
}

@Test func janelaDoGIFComecaNaAgulhaEEncostaNoFim() {
    #expect(GIFWindow.initial(at: 12, duration: 60) == 12...22)
    #expect(GIFWindow.initial(at: 55, duration: 60) == 50...60)  // sem espaço depois da agulha, encosta no fim
    #expect(GIFWindow.initial(at: -3, duration: 60) == 0...10)
    #expect(GIFWindow.initial(at: 4, duration: 7) == 0...7)  // vídeo menor que 10 s: o vídeo todo
    #expect(GIFWindow.initial(at: 0, duration: 0.5) == 0...0.5)  // e menor que 1 s também
    #expect(GIFWindow.initial(at: 5, duration: 10) == 0...10)
}

@Test func janelaDoGIFAndaSemMudarOTamanhoENaoSaiDoVideo() {
    #expect(GIFWindow.moved(12...22, by: 3, duration: 60) == 15...25)
    #expect(GIFWindow.moved(12...22, by: -20, duration: 60) == 0...10)
    #expect(GIFWindow.moved(12...22, by: 80, duration: 60) == 50...60)
    #expect(GIFWindow.moved(0...7, by: 2, duration: 7) == 0...7)
}

@Test func janelaDoGIFEsticaUmaPontaEntreUmEVinteSegundos() {
    #expect(GIFWindow.resized(10...20, start: false, to: 25, duration: 60) == 10...25)
    #expect(GIFWindow.resized(10...20, start: false, to: 10.2, duration: 60) == 10...11)  // no mínimo, 1 s
    #expect(GIFWindow.resized(10...20, start: false, to: 90, duration: 60) == 10...30)  // no máximo, 20 s
    #expect(GIFWindow.resized(50...58, start: false, to: 70, duration: 60) == 50...60)  // e dentro do vídeo
    #expect(GIFWindow.resized(10...20, start: true, to: 4, duration: 60) == 4...20)
    #expect(GIFWindow.resized(10...20, start: true, to: 19.9, duration: 60) == 19...20)
    #expect(GIFWindow.resized(40...60, start: true, to: -5, duration: 60) == 40...60)
    #expect(GIFWindow.resized(2...10, start: true, to: -5, duration: 60) == 0...10)
    #expect(GIFWindow.resized(0...0.5, start: false, to: 0.2, duration: 0.5) == 0...0.5)  // vídeo menor que o mínimo: fica todo
}

@Test func tempoQueFaltaNaExportacaoSoVemDepoisDeAlgumAndamento() {
    #expect(ExportJob.remaining(progress: 0, elapsed: 0) == nil)
    #expect(ExportJob.remaining(progress: 0.02, elapsed: 5) == nil)  // quase nada feito: o ritmo é chute
    #expect(ExportJob.remaining(progress: 0.5, elapsed: 1) == nil)  // pouco tempo medido
    #expect(ExportJob.remaining(progress: 0.25, elapsed: 10) == 30)
    #expect(ExportJob.remaining(progress: 1, elapsed: 10) == 0)
}

@Test func arrastarORecorteDaCameraFicaDentroDaImagem() {
    let start = Sides(top: 0.1, bottom: 0.1, left: 0.1, right: 0.1)
    // Um canto mexe só nos dois lados dele; a borda, só no dela.
    #expect(start.dragged(.topLeft, dx: 0.1, dy: 0.05) == Sides(top: 0.15000000000000002, bottom: 0.1, left: 0.2, right: 0.1))
    #expect(start.dragged(.bottomRight, dx: -0.2, dy: 0.5) == Sides(top: 0.1, bottom: 0, left: 0.1, right: 0.30000000000000004))
    #expect(start.dragged(.topCenter, dx: 0.3, dy: -0.5) == Sides(top: 0, bottom: 0.1, left: 0.1, right: 0.1))
    // Nenhum lado passa do máximo: sobram sempre 10% da imagem.
    #expect(start.dragged(.topLeft, dx: 2, dy: 2) == Sides(top: CameraStyle.maxCrop, bottom: 0.1, left: CameraStyle.maxCrop, right: 0.1))
    // O meio move sem mudar o tamanho e para na borda.
    let moved = start.dragged(.middleCenter, dx: 0.5, dy: -0.05)
    #expect(moved.left == 0.2 && moved.right == 0 && abs(moved.top - 0.05) < 1e-9 && abs(moved.bottom - 0.15) < 1e-9)
    let small = Sides(top: 0.4, bottom: 0.4, left: 0.4, right: 0.4)
    #expect(small.dragged(.middleCenter, dx: -1, dy: 0).left == 0.35000000000000003)  // o outro lado não passa do máximo
    // Espelhada, a esquerda que aparece é a direita gravada.
    #expect(Sides(left: 0.2).mirrored == Sides(right: 0.2) && start.mirrored.mirrored == start)
}

@Test func contagemDasLegendasNoSingularENoPlural() {
    #expect(String(localized: Captions.countTitle(0)) == "Sem legendas")
    #expect(String(localized: Captions.countTitle(1)) == "1 legenda")
    #expect(String(localized: Captions.countTitle(12)) == "12 legendas")
}

@Test func gerarDeNovoGuardaOEstiloDaLegenda() {
    for aspect in [FrameStyle.Aspect.auto, .vertical] {
        for preset in Captions.Preset.allCases {
            var edits = Edits(keep: [range(0, 10)], zoom: [])
            edits.setAspect(aspect)
            edits.startCaptions(spoken: "pt-BR", lines: [Caption(start: 1, end: 2, text: "oi")])
            edits.captions?.apply(preset, inverted: true)
            edits.startCaptions(spoken: "pt-BR", lines: [Caption(start: 1, end: 2, text: "olá")])
            #expect(edits.captions?.preset == preset && edits.captions?.inverted == true, "\(aspect) \(preset)")
        }
    }
    // Um visual próprio passa inteiro.
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.startCaptions(spoken: "pt-BR", lines: [Caption(start: 1, end: 2, text: "oi")])
    var look = Captions.Look()
    (look.font, look.weight, look.uppercase, look.strokeColor, look.highlightBox) = ("Georgia", .heavy, true, "#FF0000", true)
    edits.captions?.look = look
    edits.startCaptions(spoken: "pt-BR", lines: [Caption(start: 1, end: 2, text: "olá")])
    #expect(edits.captions?.look == look)
}

@MainActor
@Test func apagarAsLegendasEDesfazerDevolveAsFrases() {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.undoManager = undo
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.startCaptions(spoken: "pt-BR", lines: [Caption(start: 1, end: 2, text: "oi"), Caption(start: 3, end: 4, text: "tudo bem")])
    model.edits = edits
    undo.beginUndoGrouping()
    model.change(named: "Limpar legendas") { $0.clearCaptions() }
    undo.endUndoGrouping()
    #expect(model.edits.captions?.lineCount == 0)
    undo.undo()
    #expect(model.edits.captions?.lineCount == 2 && model.edits == edits)
}

@Test func corLivreDoOrbeViraUmParComAMesmaMaisClara() throws {
    let pair = AuraPicker.colors(from: "#e2562b")
    let light = try #require(HSB(hex: pair[0])), deep = try #require(HSB(hex: pair[1]))
    #expect(pair[1] == "#E2562B" && light.brightness > deep.brightness && light.saturation < deep.saturation)
    #expect(abs(light.hue - deep.hue) < 0.02)
    #expect(AuraPicker.colors(from: "nada") == CameraStyle().auraColors)  // cor inválida não apaga o orbe
}

@Test func corLivreDasTeclasEscolheOTextoQueSeLe() {
    #expect(KeystrokeOptions.custom("#FFE066") == ("#FFE066E6", KeystrokeStyle.light.text))  // fundo claro, letra preta
    #expect(KeystrokeOptions.custom("#0A66D8") == ("#0A66D8E6", KeystrokeStyle.dark.text))  // fundo escuro, letra branca
}

@Test func pecasDeEscolhaTemQuatroPorLinhaNoInspetorPadrao() {
    // 283 pt: o conteúdo do inspetor padrão (348 menos a coluna de ícones, o fio e as margens).
    #expect(ChoiceShape.square.gridHeight(4, width: 283) == 56.0)
    #expect(ChoiceShape.square.gridHeight(5, width: 283) == 116.0)
    // Retangular: 4 colunas de 67,75 pt; a imagem 62,75 de largura dá 47,06 de altura, mais a folga.
    #expect(abs(ChoiceShape.wide.gridHeight(4, width: 283) - (62.75 * 3 / 4 + 5)) < 0.001)
    #expect(abs(ChoiceShape.wide.gridHeight(5, width: 283) - (2 * (62.75 * 3 / 4 + 5) + 4)) < 0.001)
    // Painel largo: a peça para na largura máxima (7 colunas de 80 não cabem em 539; 7 de 64 sim, esticadas a 73,6).
    #expect(abs(ChoiceShape.wide.gridHeight(1, width: 539) - ((539 - 24) / 7 - 5) * 3 / 4 - 5) < 0.001)
    #expect(ChoiceShape.wide.gridHeight(1, width: 260) == 61.25)  // 3 colunas de 86,7 travadas em 80
    #expect(ChoiceShape.square.gridHeight(3, width: 0) == 176.0)  // antes de medir, uma coluna
}

@Test func fileiraDeEstiloMostraOVisualForaDaListaEscolhidoESoOsDaPessoaQueNaoSaoFixos() {
    var captions = Captions(spoken: "pt-BR", lines: [])
    var georgia = Captions.Look(), caps = Captions.Look()
    georgia.font = "Georgia"
    caps.uppercase = true
    let gallery = [georgia, Captions.look(.box, inverted: true), caps]
    // Num fixo: nada solto, e da galeria saem os iguais a um fixo.
    var row = captions.styleRow(mine: gallery)
    #expect(row.loose == nil && row.mine == [georgia, caps] && captions.preset == .classic)
    // Num estilo da pessoa: é a peça dela a escolhida, sem fixo.
    captions.look = caps
    row = captions.styleRow(mine: gallery)
    #expect(row.loose == nil && captions.preset == nil && row.mine.filter { $0 == captions.look } == [caps])
    // Fora da lista (comando `foca`, edits.json antigo, removido da galeria): entra solto, escolhido.
    captions.look.weight = .heavy
    row = captions.styleRow(mine: gallery)
    #expect(row.loose == captions.look && row.mine == [georgia, caps])
    #expect(captions.styleRow(mine: []).loose == captions.look)
}

@Test func editorDeEstiloGuardaOVisualSemOCampoQueODesenhoIgnora() {
    let captions = Captions(spoken: "pt-BR", lines: [])
    // Ligou a caixa, trocou a cor e voltou para a borda: é a Clássica, não um estilo a mais.
    var look = captions.look
    look.boxColor = "#FF000080"
    #expect(captions.cleaned(look) == Captions.look(.classic, inverted: false))
    look.textColor = "#000000"
    #expect(captions.cleaned(look) == Captions.look(.classic, inverted: true))
    // Com caixa, a borda volta à automática.
    look = Captions.look(.box, inverted: false)
    look.strokeColor = "#00FF00"
    #expect(captions.cleaned(look) == Captions.look(.box, inverted: false))
    #expect(Captions.isFixed(captions.cleaned(look)) && !Captions.isFixed(Captions.Look(uppercase: true)))
}

@Test func corDaCaixaSeparaCorEOpacidadeIdaEVolta() {
    var look = Captions.Look()
    #expect(look.boxRGB == "#000000" && abs(look.boxOpacity - 0.8) < 0.01)  // "#000000CC"
    look.boxRGB = "#FF8800"
    #expect(look.boxColor == "#FF8800CC")  // a troca da cor guarda a opacidade
    look.boxOpacity = 0.5
    #expect(look.boxColor == "#FF880080")
    look.boxOpacity = 1
    #expect(look.boxColor == "#FF8800")  // opaca fica como a dos fixos
    look.boxRGB = "#FFFFFF"
    #expect(look.boxColor == "#FFFFFF" && look.boxOpacity == 1)
}

@Test func fonteDoEditorDeEstiloEscolheSistemaSerifaOuFamilia() {
    var look = Captions.Look()
    #expect(look.fontChoice == ".system")
    look.fontChoice = ".serif"
    #expect(look.font == nil && look.serif && look.fontChoice == ".serif")
    look.fontChoice = "Georgia"
    #expect(look.font == "Georgia" && !look.serif)  // a serifa só vale na do sistema
    look.fontChoice = ".system"
    #expect(look.font == nil && !look.serif)
}

// MARK: Clique e botão direito na linha do tempo

@Test func cliqueComShiftEscolheDoUltimoAteOClicadoSoDoMesmoTipo() {
    let clips = (0..<5).map(EditorSelection.clip)
    let shift = { (item: EditorSelection, selected: Set<EditorSelection>, anchor: EditorSelection?) in
        EditorSelection.clicked(item, shift: true, command: false, selected: selected, anchor: anchor, same: clips)
    }
    #expect(shift(.clip(3), [.clip(1)], .clip(1)) == [.clip(1), .clip(2), .clip(3)])
    #expect(shift(.clip(0), [.clip(2)], .clip(2)) == [.clip(0), .clip(1), .clip(2)])  // para trás também
    #expect(shift(.clip(3), [.zoom(0)], .zoom(0)) == [.clip(3)])  // âncora de outro tipo: só o clicado
    #expect(shift(.clip(3), [], .clip(1)) == [.clip(3)])  // nada escolhido (Esc): só o clicado
    // Só os do tipo que aparecem: a voz dublada escondida (índice 1) fica de fora do intervalo.
    let audio = EditorSelection.clicked(.media(.audio, 2), shift: true, command: false, selected: [.media(.audio, 0)],
                                        anchor: .media(.audio, 0), same: [.media(.audio, 0), .media(.audio, 2)])
    #expect(audio == [.media(.audio, 0), .media(.audio, 2)])
}

@Test func cliqueComCommandAlternaEOSimplesTrocaTudo() {
    let selected: Set<EditorSelection> = [.clip(0), .zoom(1)]
    let command = { (item: EditorSelection) in
        EditorSelection.clicked(item, shift: false, command: true, selected: selected, anchor: nil, same: [])
    }
    #expect(command(.clip(2)) == [.clip(0), .zoom(1), .clip(2)])
    #expect(command(.zoom(1)) == [.clip(0)])
    #expect(EditorSelection.clicked(.clip(2), shift: false, command: false, selected: selected, anchor: .clip(0), same: []) == [.clip(2)])
}

@MainActor
@Test func cliqueSimplesLevaAAgulhaAoPontoEDuploMostraAsOpcoes() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.edits = Edits(keep: [range(0, 4), range(4, 10)], zoom: [zoom(1, 3)])
    model.click(.zoom(0), at: 2.5, count: 1, shift: false, command: false)
    #expect(model.selected == [.zoom(0)] && model.clock.time == 2.5)  // o zoom também leva a agulha
    model.click(.clip(1), at: 6, count: 1, shift: false, command: false)
    #expect(model.clock.time == 6 && model.inspectorItem == nil)  // o clique simples no trecho não mostra as opções
    model.click(.clip(1), at: 6, count: 2, shift: false, command: false)
    #expect(model.inspectorItem == .item(.clip(1)))
    model.click(.clip(0), at: 1, count: 1, shift: false, command: true)  // ⌘ junta sem levar a agulha
    #expect(model.selected == [.clip(0), .clip(1)] && model.clock.time == 6)
    model.click(.clip(1), at: 8, count: 1, shift: false, command: false)
    model.click(.clip(0), at: 1, count: 1, shift: true, command: false)  // ⇧ estende a partir do último escolhido
    #expect(model.selected == [.clip(0), .clip(1)] && model.clock.time == 8)
    // A frase abre com o cursor no texto.
    model.edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 0, end: 2, text: "Oi")])
    model.click(.caption(0), at: 1, count: 2, shift: false, command: false)
    #expect(model.inspectorItem == .item(.caption(0)) && model.focusCaptionText)
}

@MainActor
@Test func shiftEstendeDoEscolhidoSemCliqueEPelaOrdemDoTempoNosAudios() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.edits = Edits(keep: [range(0, 2), range(2, 4), range(4, 6)], zoom: [])
    model.selection = .clip(0)  // escolhido por um arrasto ou pelo ⌘D, sem clique
    model.click(.clip(2), at: 5, count: 1, shift: true, command: false)
    #expect(model.selected == [.clip(0), .clip(1), .clip(2)])
    // Os áudios ficam na lista na ordem em que entraram: o ⇧ segue o tempo, não a lista.
    model.edits.sounds = [MediaClip(file: "c.mp3", start: 4, length: 1), MediaClip(file: "a.mp3", start: 0, length: 1),
                          MediaClip(file: "b.mp3", start: 2, length: 1)]
    model.click(.media(.audio, 1), at: 0, count: 1, shift: false, command: false)
    model.click(.media(.audio, 2), at: 0, count: 1, shift: true, command: false)
    #expect(model.selected == [.media(.audio, 1), .media(.audio, 2)])
}

@MainActor
@Test func menuDoTrechoDizSePoeOuTiraOMarcadorDaAgulha() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.edits = Edits(keep: [range(0, 10)], zoom: [])
    func titles() -> [String] { model.contextMenu(for: .clip(0))?.items.map(\.title) ?? [] }
    #expect(titles().contains("Adicionar marcador na agulha"))
    model.toggleMarker()
    #expect(titles().contains("Remover marcador da agulha") && !titles().contains("Adicionar marcador na agulha"))
}

@MainActor
@Test func botaoDireitoForaDaSelecaoTrocaEDentroMantem() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.edits = Edits(keep: [range(0, 4), range(4, 10)], zoom: [])
    model.selected = [.clip(0), .clip(1)]
    model.contextClick(.clip(1))
    #expect(model.selected == [.clip(0), .clip(1)])
    model.contextClick(.zoom(0))
    #expect(model.selected == [.zoom(0)])
}

@Test func menuDoTrechoMostraSoOQueDaParaFazer() {
    var edits = Edits(keep: [range(0, 4), range(10, 20), range(20, 30)], zoom: [])  // 0–4 | 10–20 é emenda; 10–20 | 20–30 encosta
    edits.setTransition(1, .dissolve)
    let all: [Edits.Source] = [.screen, .camera]
    func menu(_ i: Int, at playhead: Double, selected: Set<EditorSelection>? = nil) -> [ItemMenuEntry] {
        ItemMenuEntry.entries(for: .clip(i), edits: edits, selected: selected ?? [.clip(i)], playhead: playhead, sources: all, hasCamera: true)
    }
    let sources = ItemMenuEntry.sources([.screen: true, .camera: true])
    #expect(menu(1, at: 7) == [.options, .split, .trimStart, .trimEnd, .duplicate, .marker, .speed(1), sources,
                               .transition(before: .dissolve, after: nil), .delete(count: 1)])
    // Agulha fora do trecho, ou rente à ponta dele: sem Dividir.
    #expect(!menu(1, at: 2).contains(.split) && !menu(1, at: 4.01).contains(.split) && !menu(1, at: 4.01).contains(.trimStart))
    #expect(menu(0, at: 2).contains(.transition(before: nil, after: .dissolve)))
    #expect(!menu(2, at: 2).contains { if case .transition = $0 { true } else { false } })  // emenda sem pulo: sem transição
    // Numa seleção de vários: sem dividir e duplicar, e o Apagar leva todos.
    let many = menu(1, at: 7, selected: [.clip(1), .clip(2), .zoom(0)])
    #expect(!many.contains(.split) && !many.contains(.trimEnd) && !many.contains(.duplicate) && many.last == .delete(count: 3))
    #expect(many.contains(.marker) && menu(1, at: 2).contains(.marker))  // o marcador vai na agulha, esteja ela onde estiver
    // Seguir a faixa só com escolha própria; Apagar some com um trecho só; sem câmera, sem fontes.
    edits.keep[1].sources[.screen] = false
    #expect(menu(1, at: 7).contains(.followTrack) && menu(1, at: 7).contains(.sources([.screen: false, .camera: true])))
    let single = ItemMenuEntry.entries(for: .clip(0), edits: Edits(keep: [range(0, 4)], zoom: []), selected: [.clip(0)],
                                       playhead: 2, sources: [], hasCamera: false)
    #expect(single == [.options, .split, .trimStart, .trimEnd, .duplicate, .marker, .speed(1)])
}

@Test func menuDoZoomDaFraseEDoAudio() {
    var edits = Edits(keep: [range(0, 10)], zoom: [ZoomSegment(start: 1, end: 3, x: 0.5, y: 0.5, scale: 2)])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 0, end: 2, text: "Oi")])
    edits.sounds = [MediaClip(file: "m.mp3", start: 2, length: 4)]
    func menu(_ item: EditorSelection, at playhead: Double = 3) -> [ItemMenuEntry] {
        ItemMenuEntry.entries(for: item, edits: edits, selected: [item], playhead: playhead, sources: [], hasCamera: false)
    }
    #expect(menu(.zoom(0)) == [.options, .scale(2), .focus, .duplicate, .delete(count: 1)])
    #expect(menu(.caption(0), at: 1) == [.editText, .options, .splitCaption, .duplicate, .delete(count: 1)])  // sem a próxima: sem juntar
    #expect(menu(.caption(0)) == [.editText, .options, .duplicate, .delete(count: 1)])  // agulha fora da frase
    #expect(menu(.media(.audio, 0)) == [.options, .split, .duplicate, .delete(count: 1)])
    #expect(menu(.media(.audio, 0), at: 8) == [.options, .duplicate, .delete(count: 1)])  // agulha fora do áudio
    #expect(menu(.zoom(5)).isEmpty)  // o item sumiu (⌘Z, o agente): nada de menu
}

@Test func returnAbreAsOpcoesEApareceNaFolhaDeAtalhos() {
    #expect(EditorShortcut.itemOptions.label == "↩")
    #expect(EditorShortcut.itemOptions.conflictsWithTyping)  // num campo, o Return é dele
}

@Test func legendaDivideAAlturaSoOndeFontesDiferentesSeSobrepoem() {
    // Microfone em 0–2 e 3–5, som da tela em 4–6: só as duas que se cruzam ficam com meia altura.
    let half = CaptionTrack.overlapsOtherSource([(range(0, 2), false), (range(3, 5), false), (range(4, 6), true)])
    #expect(half == [false, true, true])
    // Encostadas não se sobrepõem; da mesma fonte também não dividem.
    #expect(CaptionTrack.overlapsOtherSource([(range(0, 2), false), (range(2, 4), true)]) == [false, false])
    #expect(CaptionTrack.overlapsOtherSource([(range(0, 3), false), (range(1, 4), false)]) == [false, false])
    // Uma frase do som da tela sozinha fica inteira, como as do microfone.
    #expect(CaptionTrack.overlapsOtherSource([(range(0, 2), true)]) == [false])
}

@MainActor @Test func rotuloDoZoomTiraNaOrdemAutomaticoLupaNumero() {
    let measure: (String) -> Double = { Double($0.count) * 6 }  // "1,8×" = 24; "Automático" = 60; "Auto…" = 30
    let scale = ZoomTrack.formatScale(1.8)
    // Largo: lupa, número e o automático com a palavra inteira.
    #expect(ZoomTrack.badge(scale: 1.8, automatic: true, width: 200, measure: measure) == .init(icon: true, scale: scale, autoWidth: 60))
    // A palavra encurta antes de sair: cabe "Auto…" mas não "Automático".
    let short = ZoomTrack.badge(scale: 1.8, automatic: true, width: 100, measure: measure)
    #expect(short.icon && short.scale == scale && (30...59).contains(short.autoWidth ?? 0))
    // Sem lugar nem para "Auto…": lupa e número.
    #expect(ZoomTrack.badge(scale: 1.8, automatic: true, width: 60, measure: measure) == .init(icon: true, scale: scale))
    // O feito à mão não tem marca de automático.
    #expect(ZoomTrack.badge(scale: 1.8, automatic: false, width: 200, measure: measure) == .init(icon: true, scale: scale))
    // Mais estreito: o número fica; depois só a lupa; depois nada.
    #expect(ZoomTrack.badge(scale: 1.8, automatic: true, width: 40, measure: measure) == .init(scale: scale))
    #expect(ZoomTrack.badge(scale: 1.8, automatic: true, width: 22, measure: measure) == .init(icon: true))
    #expect(ZoomTrack.badge(scale: 1.8, automatic: true, width: 12, measure: measure) == .init())
}

@MainActor @Test func seloDoTrechoSomeQuandoNaoCabe() {
    let measure: (String) -> Double = { Double($0.count) * 6 }
    #expect(ClipsTrack.badge(duration: 21.3, speed: 1, icon: false, width: 80, measure: measure) == "0:21.3")
    #expect(ClipsTrack.badge(duration: 21.3, speed: 2, icon: false, width: 80, measure: measure) == nil)  // "0:21.3 · 2×" não cabe
    #expect(ClipsTrack.badge(duration: 21.3, speed: 2, icon: false, width: 100, measure: measure) == "0:21.3 · 2×")
    #expect(ClipsTrack.badge(duration: 1.8, speed: 1, icon: true, width: 60, measure: measure) == nil)  // o ícone também conta
}

@MainActor @Test func aOndaComecaNaPrimeiraBarraAVista() {
    #expect(WaveformView.firstBar(origin: 10, step: 2) == 0)  // o bloco começa dentro do desenho
    #expect(WaveformView.firstBar(origin: -4, step: 2) == 4)  // a barra que cai em x = 0
    #expect(WaveformView.firstBar(origin: -5, step: 2) == 4)  // a que atravessa a borda (de −1 a 1) ainda aparece
    #expect(WaveformView.firstBar(origin: -3000, step: 2.5) == 3000)
}

@Test func soOsTrechosNaJanelaViramVista() {
    // Trechos de 0–10, 10–15, 15–30 e 30–40 s, a 10 pt/s.
    let starts = [0.0, 10, 15, 30]
    func shown(_ minX: Double, _ maxX: Double) -> Range<Int> {
        ClipsTrack.shown(starts: starts, total: 40, pps: 10, in: CGRect(x: minX, y: 0, width: maxX - minX, height: 1))
    }
    #expect(shown(0, 400) == 0..<4)
    #expect(shown(120, 160) == 1..<3)   // 12–16 s: o fim do segundo e o começo do terceiro
    #expect(shown(150, 290) == 2..<3)   // encostar na ponta não conta: 15 s é o fim do segundo
    #expect(shown(395, 500) == 3..<4)
    #expect(shown(410, 500).isEmpty)    // depois do fim
    #expect(ClipsTrack.shown(starts: starts, total: 40, pps: 10, in: .zero).isEmpty)  // janela ainda não medida
}

@Test func desenhoDasFaixasTemFolgaSemMontarTelasInteirasForaDaVista() {
    let rect = CGRect(x: 1000, y: 0, width: 800, height: 50)
    let window = EditorTimeline.drawingWindow(rect)
    #expect(window.contains(rect.offsetBy(dx: -200, dy: 0)))
    #expect(window.contains(rect.offsetBy(dx: 200, dy: 0)))
    #expect(window.width == 1200)
}

@Test func controlesFicamNosTrechosAtivosMesmoAoRolarParaLonge() {
    #expect(ClipsTrack.live(hovered: 5, chosen: 7, moving: 200, trimming: nil, count: 216) == [5, 7, 200])
    #expect(ClipsTrack.live(hovered: 8, chosen: 8, moving: nil, trimming: 8, count: 9) == [8])
    #expect(ClipsTrack.live(hovered: 8, chosen: nil, moving: nil, trimming: nil, count: 8).isEmpty)
}

@Test func itemEscolhidoEstreitoGanhaMarcaNaRegua() {
    // A 2 pt/s: 3 s dão 6 pt (marca de 12 pt centrada); 5 s dão 10 pt (o contorno basta).
    let marks = EditorTimeline.narrowMarks([range(10, 13), range(20, 25)], pps: 2)
    #expect(marks == [17...29])
}

@Test func intervaloDoItemNaLinhaDoTempo() {
    var edits = Edits(keep: [range(0, 4), range(6, 10)], zoom: [zoom(3, 7)])
    edits.sounds = [MediaClip(file: "m.mp3", start: 2, length: 4)]
    #expect(edits.editedSpans(of: .clip(1)) == [range(4, 8)])
    #expect(edits.editedSpans(of: .zoom(0)) == [range(3, 5)])  // o corte tirou o meio do zoom
    #expect(edits.editedSpans(of: .media(.audio, 0)) == [range(2, 6)])
    #expect(edits.editedSpans(of: .clip(5)).isEmpty)
}

@Test func tempoDoTrechoSoltoNoutraJuncao() {
    let edits = Edits(keep: [range(0, 4), range(10, 12), range(20, 23)], zoom: [])  // começos 0, 4, 6; fim 9
    #expect(edits.movedClipStart(0, to: 3) == 5)  // o primeiro para o fim: 9 − 4
    #expect(edits.movedClipStart(2, to: 0) == 0)
    #expect(edits.movedClipStart(2, to: 1) == 4)
    #expect(edits.movedClipStart(0, to: 2) == 2)  // depois do segundo, que passa a começar em 0
}

@Test func rotuloDaReguaSaiDeSobACabecaENaoPassaDaBorda() {
    // À direita do traço; sob a cabeça da agulha (16 pt centrados nela), some.
    #expect(Ruler.labelX(tick: 100, labelWidth: 24, viewWidth: 800, head: nil) == 104)
    #expect(Ruler.labelX(tick: 100, labelWidth: 24, viewWidth: 800, head: 115) == nil)
    #expect(Ruler.labelX(tick: 100, labelWidth: 24, viewWidth: 800, head: 90) == 104)  // a cabeça acaba em 98
    // O último, que passaria da borda, vai inteiro para a esquerda do traço.
    #expect(Ruler.labelX(tick: 790, labelWidth: 24, viewWidth: 800, head: nil) == 762)
}

// MARK: Rodada 1d: funções à vista, painéis de item e estado misto

@Test func velocidadesNovasEArquivoAntigoAbre() throws {
    #expect(TimeRange.speeds == [0.1, 0.25, 0.5, 1, 1.25, 1.5, 2, 4, 8, 20])
    var edits = Edits(keep: [range(0, 6), range(10, 16)], zoom: [])
    edits.setSpeed(0, 1.5)
    edits.setSpeed(1.25)
    #expect(edits.keep[0].speed == 1.5 && edits.keep[1].speed == 1.25 && Timeline(keep: edits.keep).duration == 4 + 4.8)
    // As velocidades de antes continuam iguais; uma escrita à mão vai para a mais perto, agora também 1,25.
    for old in [0.1, 0.25, 0.5, 1, 2, 4, 8, 20, 1.5] {
        let data = Data(#"{"start":0,"end":4,"speed":\#(old)}"#.utf8)
        #expect(try JSONDecoder().decode(TimeRange.self, from: data).speed == old)
    }
    #expect(TimeRange.nearestSpeed(1.3) == 1.25)
}

@Test func dividirFraseRepartePalavrasETempo() {
    var edits = Edits(keep: [range(0, 20)], zoom: [])
    let words = [Word(text: "um", start: 1, end: 1.5), Word(text: "dois", start: 1.6, end: 2.2), Word(text: "três", start: 2.5, end: 3)]
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 1, end: 3, text: "um dois três", words: words, source: .microphone)])
    edits.captions!.tracks["en-US"] = [Caption(start: 1, end: 3, text: "one two three")]  // tradução alinhada
    let nearEdge = edits.splitCaption(0, at: 1.1)
    #expect(!nearEdge)  // rente à ponta
    let split = edits.splitCaption(0, at: 2.4)
    #expect(split)
    let lines = edits.captions!.tracks["pt-BR"]!
    #expect(lines.map(\.text) == ["um dois", "três"] && lines[0].end == 2.4 && lines[1].start == 2.4)
    #expect(lines[1].words == [Word(text: "três", start: 2.5, end: 3)] && lines[1].source == .microphone)
    // A tradução, sem palavras, reparte o texto pelo tempo e continua com o mesmo número de frases.
    #expect(edits.captions!.tracks["en-US"]!.map(\.text) == ["one two", "three"])
    // Palavra que passa da agulha fica do lado em que começa, cortada no ponto.
    let again = edits.splitCaption(0, at: 1.8)
    #expect(again)
    #expect(edits.captions!.tracks["pt-BR"]![0].words == [Word(text: "um", start: 1, end: 1.5)])
    #expect(edits.captions!.tracks["pt-BR"]![1].words == [Word(text: "dois", start: 1.8, end: 2.2)])
}

@Test func juntarFraseComAProximaDaMesmaFonte() {
    var edits = Edits(keep: [range(0, 20)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [
        Caption(start: 0, end: 1, text: "olá", words: [Word(text: "olá", start: 0, end: 1)], source: .microphone),
        Caption(start: 0.5, end: 2, text: "tela", source: .system),
        Caption(start: 1.2, end: 2, text: "mundo", words: [Word(text: "mundo", start: 1.2, end: 2)], source: .microphone),
    ])
    #expect(edits.captionJoinTarget(0) == 2 && edits.captionJoinTarget(1) == nil)
    let joined = edits.joinCaption(0)
    #expect(joined)
    let lines = edits.captions!.tracks["pt-BR"]!
    #expect(lines.count == 2 && lines[0].text == "olá mundo" && lines[0].start == 0 && lines[0].end == 2)
    #expect(lines[0].words?.map(\.text) == ["olá", "mundo"])
    let lonely = edits.joinCaption(1)
    #expect(!lonely)  // a do som da tela não tem próxima
}

@Test func tituloDoItemContaSoOQueApareceNaOrdemDoVideo() {
    // O trecho 10–14 toca antes do 0–4; a frase em 6–7 caiu no corte.
    var edits = Edits(keep: [range(10, 14), range(0, 4)], zoom: [zoom(1, 2), zoom(11, 12)])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 1, end: 2, text: "a"), Caption(start: 6, end: 7, text: "b"),
                                                       Caption(start: 11, end: 12, text: "c")])
    let zooms = [EditorSelection.zoom(0), .zoom(1)]
    let first = ItemPosition.of(.zoom(1), among: zooms, in: edits)
    #expect(first?.number == 1 && first?.count == 2 && first?.span == range(1, 2))
    #expect(ItemPosition.of(.zoom(0), among: zooms, in: edits)?.span == range(5, 6))
    let lines = [EditorSelection.caption(0), .caption(1), .caption(2)]
    #expect(ItemPosition.of(.caption(0), among: lines, in: edits).map { ($0.number, $0.count) } ?? (0, 0) == (2, 2))
    #expect(ItemPosition.of(.caption(1), among: lines, in: edits) == nil)
    #expect(ItemPosition.neighbor(of: .caption(2), by: 1, among: lines, in: edits)?.item == .caption(0))
    #expect(ItemPosition.neighbor(of: .caption(0), by: 1, among: lines, in: edits) == nil)
    #expect(ItemPosition.of(.clip(1), among: [.clip(0), .clip(1)], in: edits)?.title.hasPrefix("Trecho 2 de 2") == true)
}

@Test func estadoMistoSoQuandoOsValoresDiferem() {
    #expect([2.0, 2.0].shared == 2 && [1.0, 2.0].shared == nil && [Double]().shared == nil && [true].shared == true)
}

@Test func excecoesDizemQuaisTrechosEOZoomVoltaASeguirTodos() {
    var edits = Edits(keep: [range(0, 2), range(3, 5), range(6, 8)], zoom: [zoom(0, 1), zoom(3, 4)])
    edits.setSpeed(1, 2)
    edits.setVolume(.microphone, 0.5, clip: 2)
    edits.setSource(.system, false, clip: 0, hasCamera: false)
    #expect(edits.speedExceptionClips == [1] && edits.volumeExceptionClips(.microphone) == [2])
    #expect(edits.exceptionClips(.system, hasCamera: false) == [0])
    edits.setZoomScale(3, zoom: 1)
    edits.followZoomScale(zoom: 1)
    #expect(edits.zoom[1].scale == edits.zoomScale && !edits.zoom[1].ownScale)
    edits.updateZoom(0) { $0.pin(x: 0.2, y: 0.3) }
    edits.followMouse(zoom: 0)
    #expect(!edits.zoom[0].pinned && edits.zoom[0].x == 0.2)
}

@MainActor
@Test func returnComVariosAbreOPainelDeTodos() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/tmp/nao-existe.foca")))
    model.edits = Edits(keep: [range(0, 5), range(6, 9)], zoom: [zoom(0, 1), zoom(3, 4)])
    model.selected = [.clip(1), .clip(0)]
    #expect(model.inspectorItem == nil)  // trechos escolhidos: a aba, com a faixa do trecho
    model.openSelectedOptions()
    #expect(model.inspectorItem == .item(.clip(0)) && model.targets(of: .clip(0)) == [.clip(0), .clip(1)])
    model.showChosen([.zoom(0), .zoom(1)])  // "Mostrar" na aba Zoom: escolhe, sem trocar a aba
    #expect(model.selected == [.zoom(0), .zoom(1)] && model.inspectorItem == nil)
}

// MARK: - Intervalo e forma de onda

// O intervalo marcado na linha do tempo (`RangeOperations.swift`). Vai para EditorTests.swift na junção.

private func range(_ a: Double, _ b: Double, speed: Double = 1) -> TimeRange { TimeRange(start: a, end: b, speed: speed) }

@Test func marcarComecoEFimPelaAgulhaGuardaAOutraPontaQuandoAindaVale() {
    #expect(TimeRange.markingStart(nil, at: 4, duration: 10) == range(4, 10))  // I sem intervalo: até o fim
    #expect(TimeRange.markingEnd(nil, at: 4, duration: 10) == range(0, 4))  // O sem intervalo: desde o começo
    #expect(TimeRange.markingEnd(range(4, 10), at: 7, duration: 10) == range(4, 7))
    #expect(TimeRange.markingStart(range(4, 7), at: 2, duration: 10) == range(2, 7))
    #expect(TimeRange.markingStart(range(4, 7), at: 8, duration: 10) == range(8, 10))  // I depois do fim: o fim vai ao do vídeo
    #expect(TimeRange.markingEnd(range(4, 7), at: 3, duration: 10) == range(0, 3))  // O antes do começo
    #expect(TimeRange.markingStart(nil, at: 10, duration: 10) == nil)  // no fim não sobra nada
    #expect(TimeRange.marked(from: 6, to: 2, duration: 10) == range(2, 6))  // arrasto para trás
    #expect(TimeRange.marked(from: -3, to: 12, duration: 10) == range(0, 10))
}

@Test func apagarIntervaloNoMeioDeUmTrechoFechaOBuracoEPuxaOsAudios() throws {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.sounds = [MediaClip(file: "a.m4a", start: 8, length: 1)]
    try edits.deleteEdited(range(4, 6))
    #expect(edits.keep == [range(0, 4), range(6, 10)])
    #expect(edits.sounds[0].start == 6)  // estava sobre o 8 da gravação, que agora toca em 6
}

/// Trechos fora de ordem e com velocidades diferentes: o intervalo é do vídeo editado, e cada trecho perde só o seu pedaço.
@Test func apagarIntervaloAtravessaTrechosForaDeOrdemComVelocidades() throws {
    // Toca 20–30 a 2× (5 s editados), depois 0–10 (10 s): o intervalo de 3 a 8 pega 2 s do primeiro e 3 s do segundo.
    var edits = Edits(keep: [range(20, 30, speed: 2), range(0, 10)], zoom: [])
    try edits.deleteEdited(range(3, 8))
    #expect(edits.keep == [range(20, 26, speed: 2), range(3, 10)])
    #expect(Timeline(keep: edits.keep).duration == 10)
}

@Test func apagarIntervaloSoTiraACopiaMarcadaDeUmTrechoDuplicado() throws {
    var edits = Edits(keep: [range(0, 4)], zoom: [])
    edits.duplicateClip(0)  // 0–4 | 0–4
    try edits.deleteEdited(range(5, 7))  // só na cópia
    #expect(edits.keep == [range(0, 4), range(0, 1), range(3, 4)])
}

@Test func apagarIntervaloDoVideoInteiroOuCurtoDemaisNaoMudaNada() {
    var edits = Edits(keep: [range(0, 5), range(8, 10)], zoom: [])
    let before = edits
    #expect(throws: FocaError.self) { try edits.deleteEdited(range(0, 7)) }
    #expect(throws: FocaError.self) { try edits.deleteEdited(range(2, 2.04)) }
    #expect(edits == before)
}

@Test func marcarOTrechoEApagarTiraSoEle() throws {
    var edits = Edits(keep: [range(0, 4), range(10, 14), range(20, 24)], zoom: [])
    let span = try #require(edits.editedSpans(of: .clip(1)).first)  // o X
    try edits.deleteEdited(span)
    #expect(edits.keep == [range(0, 4), range(20, 24)])
}

@Test func manterSoOIntervaloFicaComOPedacoDosTrechos() throws {
    let edits = Edits(keep: [range(20, 30, speed: 2), range(0, 10)], zoom: [])
    let kept = try edits.excerpt(fromEdited: 3, to: 8)
    #expect(kept.keep == [range(26, 30, speed: 2), range(0, 3)])
}

@Test func velocidadeNoIntervaloDivideNasPontasEDevolveODuracaoNova() throws {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    let span = try edits.setSpeed(2, inEdited: range(2, 6))
    #expect(edits.keep.map { [$0.start, $0.end, $0.speed] } == [[0, 2, 1], [2, 6, 2], [6, 10, 1]])
    #expect(span == range(2, 4))  // 4 s da gravação a 2× duram 2 s
    #expect(Timeline(keep: edits.keep).duration == 8)
    // A mesma velocidade: nada de dividir.
    var same = Edits(keep: [range(0, 10)], zoom: [])
    _ = try same.setSpeed(1, inEdited: range(2, 6))
    #expect(same.keep == [range(0, 10)])
}

@Test func zoomNoIntervaloSegueAGravacaoAteOPrimeiroSaltoEAparaOsVizinhos() throws {
    // 0–10 e 10–20 seguem direto na gravação; 40–50 é um salto.
    var edits = Edits(keep: [range(0, 10), range(10, 20), range(40, 50)], zoom: [])
    #expect(edits.zoomBlock(forEdited: range(5, 15)) == range(5, 15))
    #expect(edits.zoomBlock(forEdited: range(15, 25)) == range(15, 20))  // o salto para 40 encerra o zoom
    #expect(edits.zoomBlock(forEdited: range(5, 5.02)) == nil)
    edits.zoom = [ZoomSegment(start: 2, end: 7, x: 0.5, y: 0.5), ZoomSegment(start: 12, end: 12.3, x: 0.5, y: 0.5)]
    let i = edits.addZoom(covering: range(5, 15), events: [], duration: 50)
    #expect(i == 1)
    #expect(edits.zoom.map { [$0.start, $0.end] } == [[2, 5], [5, 15]])  // o de antes recua; o curto de dentro sai
    #expect(edits.zoom[1].manual)
}

@Test func alcasNaoInvademOIntervaloVizinho() {
    var spans = [range(1, 2), range(4, 5)]
    spans.moveEdge(1, start: true, to: 0, duration: 10)
    spans.moveEdge(0, start: false, to: 6, duration: 10)
    #expect(spans == [range(1, 2), range(2, 5)])
}

@Test func ondaMedeAFalaPeloUmPorCentoMaisAltoENaoPeloPico() {
    let rms = [Float](repeating: 0.04, count: 999) + [1]  // a fala inteira e uma batida no microfone
    let levels = Waveforms.normalized(rms)
    #expect(levels[0] == 1 && levels[999] == 1)  // a fala enche a banda; a batida não passa do topo
    #expect(Waveforms.normalized([0, 0]) == [0, 0])
}

@Test func intervaloSoSobreviveAEdicaoQueNaoMudaOTempo() {
    let edits = Edits(keep: [range(0, 10), range(20, 30)], zoom: [])
    var split = edits
    split.split(atEdited: 4)
    var styled = edits
    styled.zoom = [ZoomSegment(start: 1, end: 3, x: 0.5, y: 0.5)]
    #expect(split.keepsTiming(of: edits) && styled.keepsTiming(of: edits))
    var trimmed = edits
    trimmed.trimToPlayhead(atEdited: 4, keepAfter: true)
    var faster = edits
    faster.setSpeed(1, 2)
    #expect(!trimmed.keepsTiming(of: edits) && !faster.keepsTiming(of: edits))
}

// MARK: - Silêncios revisáveis e cortes restauráveis


// MARK: Silêncios revisados na linha do tempo

@Test func silencioMarcadoApareceOndeEleCaiNoVideoEditado() {
    // Dois trechos com um corte de 4 a 6: o silêncio de 7 a 8 aparece de 5 a 6 no vídeo editado; o de 4,5 a 5,5 já saiu.
    let edits = Edits(keep: [range(0, 4), range(6, 10)], zoom: [])
    let marks = edits.silenceMarks([range(1, 2), range(4.5, 5.5), range(7, 8)], spared: [])
    #expect(marks.map(\.cut) == [range(1, 2), range(7, 8)])
    #expect(marks.map(\.pieces) == [[range(1, 2)], [range(5, 6)]])
    #expect(marks.allSatisfy { !$0.spared })
}

@Test func pouparUmSilencioTiraDoCorteEDaContagem() {
    let edits = Edits(keep: [range(0, 10)], zoom: [])
    let cuts = [range(1, 2), range(4, 6), range(8, 9)]
    let spared = SilenceCuts.toggling(cuts[1], in: [])
    #expect(spared == [5])
    #expect(edits.silenceMarks(cuts, spared: spared).map(\.spared) == [false, true, false])
    let left = SilenceCuts.unspared(cuts, spared: spared)
    #expect(left == [range(1, 2), range(8, 9)])
    let preview = edits.silencePreview(left)
    #expect(preview.count == 2 && abs(preview.saved - 2) < 1e-9)
    // Clicar de novo devolve ao corte.
    #expect(SilenceCuts.toggling(cuts[1], in: spared).isEmpty)
}

@Test func silencioPoupadoContinuaPoupadoAoMudarAPausaMinima() {
    // 10 s: fala no primeiro e no último segundo, e um segundo de fala no meio (5 a 6).
    var speech = [Bool](repeating: false, count: 100)
    for i in Array(0..<10) + Array(50..<60) + Array(90..<100) { speech[i] = true }
    let measure = SilenceCuts.Measure(speech: speech, activity: [])
    let edits = Edits(keep: [range(0, 10)], zoom: [])
    let first = measure.cuts(minimum: 0.8, keepActivity: true)
    #expect(first.count == 2)
    let spared = SilenceCuts.toggling(first[0], in: [])
    // Uma pausa mínima maior que os dois silêncios some com as marcas; voltando, o poupado continua poupado.
    #expect(edits.silenceMarks(measure.cuts(minimum: 5, keepActivity: true), spared: spared).isEmpty)
    let again = edits.silenceMarks(measure.cuts(minimum: 0.4, keepActivity: true), spared: spared)
    #expect(again.map(\.spared) == [true, false])
}

@Test func cortarSoOsNaoPoupadosDeixaOPoupadoMarcadoComoFica() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    let cuts = [range(1, 2), range(4, 6)]
    let spared = SilenceCuts.toggling(cuts[0], in: [])
    edits.cut(SilenceCuts.unspared(cuts, spared: spared))
    #expect(edits.keep == [range(0, 4), range(6, 10)])
    // Depois do corte sobra só a marca que fica: o botão some (nada a cortar) e ela ainda pode voltar ao corte.
    let marks = edits.silenceMarks(cuts, spared: spared)
    #expect(marks.map(\.cut) == [range(1, 2)] && marks[0].spared)
    #expect(edits.silencePreview(SilenceCuts.unspared(cuts, spared: spared)).count == 0)
}

@Test func marcasDeUmaGravacaoLongaSaemRapido() {
    // 8 minutos em janelas de 0,1 s, com um silêncio de 1,5 s a cada 4 s: 120 marcas.
    let speech = (0..<4800).map { $0 % 40 < 25 }
    let measure = SilenceCuts.Measure(speech: speech, activity: [])
    let edits = Edits(keep: [range(0, 480)], zoom: [])
    let clock = ContinuousClock()
    let elapsed = clock.measure {
        for _ in 0..<10 { _ = edits.silenceMarks(measure.cuts(minimum: 0.8, keepActivity: true), spared: [100]) }
    }
    #expect(edits.silenceMarks(measure.cuts(minimum: 0.8, keepActivity: true), spared: []).count == 120)
    #expect(elapsed < .milliseconds(200))  // dez desenhos da faixa
}

// MARK: Restaurar um corte pela emenda

@Test func emendaMostraOPedacoCortadoSoQuandoOTrechoSeguinteVemDepois() {
    let edits = Edits(keep: [range(0, 4), range(6, 10), range(1, 2)], zoom: [])
    #expect(edits.cutAtSeam(1) == range(4, 6))
    #expect(edits.cutAtSeam(2) == nil)                       // volta na gravação: trecho fora de ordem
    #expect(edits.cutAtSeam(0) == nil)
    // O pedaço já aparece noutro trecho (reordenado para o fim): devolvê-lo o repetiria.
    #expect(Edits(keep: [range(0, 4), range(6, 10), range(4, 5)], zoom: []).cutAtSeam(1) == nil)
    #expect(Edits(keep: [range(0, 4), range(4, 10)], zoom: []).cutAtSeam(1) == nil)  // dividido, sem corte
}

@Test func restaurarJuntaOsTrechosEPuxaOsAudiosParaDepois() {
    var edits = Edits(keep: [range(0, 4), range(6, 10)], zoom: [])
    edits.sounds = [MediaClip(file: "m.mp3", start: 5, length: 2)]  // depois da emenda, que fica em 4
    let restored = edits.restoreCut(atSeam: 1)
    #expect(restored && edits.keep == [range(0, 10)])
    #expect(edits.sounds[0].start == 7)                      // o vídeo ganhou 2 s antes dele
    let again = edits.restoreCut(atSeam: 1)
    #expect(!again)
}

@Test func restaurarComEscolhasDiferentesSoEsticaOTrechoDeAntes() {
    var faster = range(6, 10)
    faster.speed = 2
    faster.ownSpeed = true
    var edits = Edits(keep: [range(0, 4), faster], zoom: [])
    edits.restoreCut(atSeam: 1)
    #expect(edits.keep.map(\.start) == [0, 6] && edits.keep.map(\.end) == [6, 10])
    #expect(!edits.startsAtSeam(1))
}

// MARK: - Cortar pelo texto


/// Uma frase com as palavras em (texto, começo, fim).
private func line(_ words: [(String, Double, Double)], source: Edits.Source? = nil) -> Caption {
    let w = words.map { Word(text: $0.0, start: $0.1, end: $0.2) }
    return Caption(start: w.first!.start, end: w.last!.end, text: w.map(\.text).joined(separator: " "), words: w, source: source)
}

private func edits(_ keep: [TimeRange], _ lines: [Caption]) -> Edits {
    var e = Edits(keep: keep, zoom: [])
    e.captions = Captions(spoken: "pt-BR", lines: lines)
    return e
}

/// Corta `chosen` e confere o que se pede: sobram exatamente as outras palavras, na mesma ordem.
private func cutLeavesTheOthers(_ e: Edits, _ chosen: ClosedRange<Int>) -> [String] {
    let before = e.transcript()
    var after = e
    let cut = after.cutTranscript(e.transcriptCuts(before, chosen: chosen))
    #expect(cut)
    let expected = before.indices.filter { !chosen.contains($0) }.compactMap { before[$0].text }
    let left = after.transcript().compactMap(\.text)
    #expect(left == expected)
    return left
}

@Test func textoSaiNaOrdemDoVideoEditadoSemOQueFoiCortado() {
    let e = edits([range(4, 10), range(0, 3)], [line([("um", 0.5, 0.9), ("dois", 1, 1.4)]),
                                                 line([("três", 5, 5.4), ("cortada", 3.2, 3.5)].sorted { $0.1 < $1.1 })])
    #expect(e.transcript().compactMap(\.text) == ["três", "um", "dois"])
    #expect(e.transcript().map(\.at) == [1, 6.5, 7])
}

@MainActor
@Test func cortarPeloTextoSoMudaACopiaEscolhidaEDesfazDeUmaVez() {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.undoManager = undo
    for speed in [1.0, 2.0] {
        var original = edits([range(0, 4), range(0, 4, speed: speed)],
                             [line([("eu", 1, 1.3), ("hum", 1.5, 1.8), ("acho", 2, 2.4)])])
        original.keep[1].volumes[.microphone] = 0.4
        original.split(atEdited: 4 + 1.75 / speed)
        model.edits = original
        undo.beginUndoGrouping()
        model.cutByText(original.transcript(), chosen: 4...4)
        undo.endUndoGrouping()
        #expect(model.edits.transcript().compactMap(\.text) == ["eu", "hum", "acho", "eu", "acho"])
        #expect(model.duration == 4 + 3.5 / speed)
        let cues = model.edits.srtCues(language: "pt-BR")
        #expect(cues.map(\.text) == ["eu hum acho", "eu acho"])
        #expect(cues.last?.start == 4 + 1 / speed)
        let info = RecordingInfo(createdAt: .now, duration: 4, pixelWidth: 320, pixelHeight: 200, pixelsPerPoint: 1,
                                 hasSystemAudio: false, hasMicrophone: true, hasCamera: false, cursors: [])
        let state = RenderState(info: info, events: [], edits: model.edits, sprites: [:])
        #expect(state.captions?.line(at: 4 + 1.6 / speed)?.text == "eu acho")
        #expect(state.captions?.line(at: 4 + 1.6 / speed)?.words?.last?.start == 4 + 1.5 / speed)
        #expect(model.edits.keep.dropFirst().allSatisfy { $0.volumes[.microphone] == 0.4 })
        model.undo()
        #expect(model.edits == original && !undo.canUndo)
    }
}

@Test func cortarPalavraDoMeioVaiAteOComecoDaSeguinte() {
    let e = edits([range(0, 10)], [line([("eu", 1, 1.3), ("hum", 1.5, 1.8), ("acho", 2, 2.4)])])
    #expect(e.transcriptCuts(e.transcript(), chosen: 1...1) == [0: [range(1.5, 2)]])
    #expect(cutLeavesTheOthers(e, 1...1) == ["eu", "acho"])
}

@Test func ultimaPalavraDaFraseVaiAteOFimDela() {
    let e = edits([range(0, 10)], [line([("eu", 1, 1.3), ("acho", 1.5, 1.9)]), line([("que", 2.3, 2.5)])])
    #expect(e.transcriptCuts(e.transcript(), chosen: 1...1) == [0: [range(1.5, 1.9)]])
    #expect(cutLeavesTheOthers(e, 1...1) == ["eu", "que"])
}

@Test func escolhaEmDuasFrasesLevaOVaoEntreElas() {
    let e = edits([range(0, 10)], [line([("eu", 1, 1.3), ("acho", 1.5, 1.9)]), line([("que", 2.3, 2.5), ("sim", 2.7, 3)])])
    #expect(e.transcriptCuts(e.transcript(), chosen: 1...2) == [0: [range(1.5, 2.3), range(2.3, 2.7)]])
    #expect(cutLeavesTheOthers(e, 1...2) == ["eu", "sim"])
}

@Test func frasesDeFontesDiferentesNaoComemAPalavraDaOutra() {
    // O microfone e o som da tela falam ao mesmo tempo: a palavra da outra fonte que começa antes do fim fica.
    let e = edits([range(0, 10)], [line([("oi", 1, 1.6), ("tudo", 2, 2.3)], source: .microphone),
                                   line([("bem", 1.4, 1.8)], source: .system)])
    #expect(e.transcript().compactMap(\.text) == ["oi", "bem", "tudo"])
    #expect(e.transcriptCuts(e.transcript(), chosen: 0...0) == [0: [range(1, 1.4)]])
    #expect(cutLeavesTheOthers(e, 0...0) == ["bem", "tudo"])
}

@Test func trechosForaDeOrdemCortamCadaUmNoSeu() {
    // O trecho 5–8 toca antes do 0–3: a escolha atravessa a emenda e não passa do fim de cada trecho.
    let e = edits([range(5, 8), range(0, 3)], [line([("um", 0.5, 0.9), ("dois", 1, 1.4)]),
                                               line([("cinco", 6, 6.5), ("seis", 7, 7.5)])])
    #expect(e.transcript().compactMap(\.text) == ["cinco", "seis", "um", "dois"])
    #expect(e.transcriptCuts(e.transcript(), chosen: 1...2) == [0: [range(7, 7.5)], 1: [range(0.5, 1)]])
    #expect(cutLeavesTheOthers(e, 1...2) == ["cinco", "dois"])
}

@Test func corteNaSegundaCopiaDaFraseManualMantemAPrimeira() {
    let e = edits([range(0, 2), range(0, 2)], [Caption(start: 0, end: 2, text: "teste")])
    #expect(e.editedSpans(of: .caption(0)) == [range(0, 2), range(2, 4)])
    #expect(cutLeavesTheOthers(e, 1...1) == ["teste"])
}

@Test func fraseSemTempoDasPalavrasEUmaUnidadeSo() {
    let e = edits([range(0, 10)], [line([("oi", 1, 1.4)]), Caption(start: 2, end: 4, text: "escrita à mão")])
    #expect(e.transcript().compactMap(\.text) == ["oi", "escrita à mão"])
    #expect(cutLeavesTheOthers(e, 1...1) == ["oi"])
}

@Test func pausaLongaApareceEApagadaDeixaUmRespiro() {
    let e = edits([range(0, 10)], [line([("antes", 1, 1.5), ("depois", 3.5, 4)])])
    let pieces = e.transcript()
    #expect(pieces.map(\.isPause) == [false, true, false])
    #expect(pieces[1].start == 1.5 && pieces[1].end == 3.5)
    #expect(e.transcriptCuts(pieces, chosen: 1...1) == [0: [range(1.7, 3.3)]])
    // Escolhida junto com a palavra seguinte, a pausa vai inteira só do lado dela.
    #expect(e.transcriptCuts(pieces, chosen: 1...2) == [0: [range(1.7, 3.5), range(3.5, 4)]])
}

// MARK: - Copiar, colar, duplicar e empurrar

// Copiar, colar, duplicar e empurrar itens da linha do tempo (`EditorClipboard.swift`).

private func zoomAt(_ a: Double, _ b: Double) -> ZoomSegment { ZoomSegment(start: a, end: b, x: 0.5, y: 0.5, manual: true) }

private func withCaptions(_ lines: [Caption]) -> Edits {
    var edits = Edits(keep: [TimeRange(start: 0, end: 20)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: lines)
    return edits
}

@Test func colarZoomsNaAgulhaMantemADistanciaEEncurtaNoVizinho() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 20)], zoom: [zoomAt(1, 2), zoomAt(4, 5), zoomAt(11.5, 14)])
    let copied = edits.copied([.zoom(0), .zoom(1)])!
    let pasted = edits.paste(copied, source: 8, edited: 8, recording: 20, video: 20)
    // O primeiro entra inteiro em 8–9; o segundo, a 3 s dele, encosta no vizinho de 11,5.
    #expect(edits.zoom.map(\.start) == [1, 4, 8, 11, 11.5])
    #expect(edits.zoom[3].end == 11.5)
    #expect(pasted == [.zoom(2), .zoom(3)])
}

@Test func colarZoomDentroDeOutroNaoCola() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 20)], zoom: [zoomAt(1, 2), zoomAt(5, 8)])
    let pasted = edits.paste(edits.copied([.zoom(0)])!, source: 6, edited: 6, recording: 20, video: 20)
    #expect(pasted.isEmpty)
    #expect(edits.zoom.count == 2)
}

@Test func copiarTrechoOuTiposMisturadosNaoCopia() {
    let edits = Edits(keep: [TimeRange(start: 0, end: 20)], zoom: [zoomAt(1, 2)])
    #expect(edits.copied([.clip(0)]) == nil)
    #expect(edits.copied([.clip(0), .zoom(0)]) == nil)
    #expect(edits.copied([]) == nil)
}

@Test func colarFraseLevaAsPalavrasJuntoSemPisarNaVizinha() {
    var edits = withCaptions([Caption(start: 1, end: 3, text: "oi tudo", words: [Word(text: "oi", start: 1, end: 2), Word(text: "tudo", start: 2, end: 3)]),
                              Caption(start: 10, end: 12, text: "fim")])
    let pasted = edits.paste(edits.copied([.caption(0)])!, source: 9, edited: 9, recording: 20, video: 20)
    let lines = edits.captions!.tracks["pt-BR"]!
    #expect(pasted == [.caption(1)])
    #expect(lines[1].start == 9 && lines[1].end == 10)  // encurtou até a frase das 10 s
    #expect(lines[1].words?.map(\.start) == [9, 9.5])  // as palavras encolhem junto
}

@Test func colarAudioVaiNaPrimeiraFaixaLivre() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 20)], zoom: [])
    edits.sounds = [MediaClip(file: "a.mp3", start: 0, length: 4), MediaClip(file: "b.mp3", start: 5, length: 2)]
    let pasted = edits.paste(edits.copied([.media(.audio, 0), .media(.audio, 1)])!, source: 0, edited: 2, recording: 20, video: 20)
    #expect(pasted == [.media(.audio, 2), .media(.audio, 3)])
    #expect(edits.sounds[2].start == 2 && edits.sounds[2].lane == 1)  // em 2 s a faixa 0 tem o a.mp3
    #expect(edits.sounds[3].start == 7 && edits.sounds[3].lane == 0)  // 5 s depois, a faixa 0 está livre
}

@Test func duplicarCadaTipoEntraNaPrimeiraVagaDepois() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 20)], zoom: [zoomAt(1, 2), zoomAt(2, 3)])
    let zoom = edits.copied([.zoom(0)])!
    #expect(edits.duplicateStart(zoom) == 3)  // pula o zoom encostado
    #expect(edits.paste(zoom, source: 3, edited: 3, recording: 20, video: 20) == [.zoom(2)])

    var captions = withCaptions([Caption(start: 1, end: 2, text: "a")])
    let line = captions.copied([.caption(0)])!
    #expect(captions.paste(line, source: captions.duplicateStart(line), edited: 0, recording: 20, video: 20) == [.caption(1)])
    #expect(captions.captions!.tracks["pt-BR"]![1].start == 2)

    var sounds = Edits(keep: [TimeRange(start: 0, end: 20)], zoom: [])
    sounds.sounds = [MediaClip(file: "a.mp3", start: 0, length: 3, lane: 2)]
    let clip = sounds.copied([.media(.audio, 0)])!
    let start = sounds.duplicateStart(clip)
    _ = sounds.paste(clip, source: start, edited: start, recording: 20, video: 20, lanes: true)
    #expect(sounds.sounds[1].start == 3 && sounds.sounds[1].lane == 2)  // logo depois, na mesma faixa
}

@Test func empurrarParaNoVizinhoENoComeco() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 20)], zoom: [zoomAt(0.02, 1), zoomAt(1.1, 2)])
    edits.nudge([.zoom(0)], by: -0.1, recording: 20, video: 20)
    #expect(edits.zoom[0].start == 0)
    edits.nudge([.zoom(0)], by: 0.5, recording: 20, video: 20)
    #expect(abs(edits.zoom[0].end - 1.1) < 1e-9)  // encosta no vizinho
    // Os dois escolhidos andam juntos: o da frente sai antes, e o de trás não trava nele.
    edits.nudge([.zoom(0), .zoom(1)], by: 0.5, recording: 20, video: 20)
    #expect(abs(edits.zoom[1].start - 1.6) < 1e-9 && abs(edits.zoom[0].start - 0.62) < 1e-9)
}

@MainActor
@Test func empurroesSeguidosSaoUmPassoDeDesfazer() {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.undoManager = undo
    model.edits = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: [zoomAt(1, 2)])
    model.selection = .zoom(0)
    undo.beginUndoGrouping()
    model.nudgeSelection(frames: 10)
    undo.endUndoGrouping()
    // No app o grupo do evento só abre quando algo registra o desfazer; os empurrões seguintes não registram.
    model.nudgeSelection(frames: 10)
    model.nudgeSelection(frames: 10)
    #expect(model.edits.zoom[0].start > 1)
    undo.undo()
    #expect(model.edits.zoom[0].start == 1)
}

@MainActor
@Test func tocarOIntervaloParaNoFimDele() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.edits = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: [])
    model.playRange()
    #expect(model.playsUntil == nil)  // sem intervalo, nada
    model.range = TimeRange(start: 2, end: 5)
    model.playRange()
    #expect(model.playsUntil == 5 && model.clock.time == 2)
}

// MARK: - A onda da voz e o retorno ao aparar

@Test func ondaDaVozDesenhaPausaRetaEFalaBaixaComCorpo() {
    // Ruído de fundo, fala baixa, fala alta e uma batida isolada no microfone.
    let rms = [Float](repeating: 0.002, count: 400) + [Float](repeating: 0.02, count: 300) + [Float](repeating: 0.1, count: 299) + [1]
    let floor = SilenceCuts.speechThreshold(rms)
    #expect(floor == 0.006)  // o mesmo limiar do corte de silêncios
    let levels = Waveforms.normalized(rms, floor: floor)
    #expect(levels[0] == 0)  // pausa: a linha de base
    #expect(levels[500] > 0.4)  // fala baixa (−14 dB) ainda tem corpo
    #expect(levels[800] == 1 && levels[999] == 1)  // a batida não achata a fala
    // Pouco acima do limiar: a altura mínima, que não se confunde com a pausa.
    #expect(Waveforms.normalized([0.002, 0.0061, 0.1], floor: 0.006)[1] == Waveforms.minimumBody)
}

@Test func ampliarAteASelecaoNaoDisparaDigitandoNumCampo() {
    #expect(EditorShortcut.zoomToSelection.conflictsWithTyping)  // ⌥⇧Z escreve "¸"
    #expect(!EditorShortcut.addZoom.conflictsWithTyping && !EditorShortcut.copyFrame.conflictsWithTyping)
}

@Test func aparoMostraADuracaoNovaEQuantoMudou() {
    #expect(ClipsTrack.trimLabel(duration: 4.2, before: 5.5) == "0:04.2 · −" + TranscriptCutter.seconds(1.3))
    #expect(ClipsTrack.trimLabel(duration: 6, before: 5.5) == "0:06.0 · +" + TranscriptCutter.seconds(0.5))
}

@Test func bordaFicaVermelhaSoNaPontaDaGravacao() {
    let clip = TimeRange(start: 0, end: 8)
    #expect(ClipsTrack.atRecordingEdge(clip, start: true, duration: 10))
    #expect(!ClipsTrack.atRecordingEdge(clip, start: false, duration: 10))
    #expect(ClipsTrack.atRecordingEdge(TimeRange(start: 2, end: 10), start: false, duration: 10))
}

@Test func ampliarAteASelecaoCentraOIntervaloComFolga() {
    // 100 s em 1000 pt; o intervalo de 10 s com 5% de folga de cada lado ocupa 11 s da vista.
    let focus = EditorTimeline.focus(on: TimeRange(start: 40, end: 50), duration: 100, width: 1000, maxZoom: 40)
    #expect(abs(focus.zoom - 100 / 11) < 1e-9)
    let pps = 10 * focus.zoom
    #expect(abs((focus.offset + 500) / pps - 45) < 1e-9)  // o meio do intervalo no meio da vista
    // Curto demais: para no zoom máximo; perto do começo, não rola antes do zero.
    let short = EditorTimeline.focus(on: TimeRange(start: 0, end: 0.1), duration: 100, width: 1000, maxZoom: 40)
    #expect(short.zoom == 40 && short.offset == 0)
    // Maior que o vídeo: ajustar à janela.
    #expect(EditorTimeline.focus(on: TimeRange(start: 0, end: 100), duration: 100, width: 1000, maxZoom: 40) == (1, 0))
}

// MARK: - A barra, os menus e o clique no intervalo

// A barra de controles, os menus e o intervalo do editor (a juntar em EditorTests.swift).


@Test func cliqueDentroDoIntervaloSoLevaAAgulha() {
    let marked = range(2, 5)
    #expect(EditorSelection.clickKeepsRange(marked, at: 3, shift: false, command: false))
    #expect(!EditorSelection.clickKeepsRange(marked, at: 6, shift: false, command: false))  // fora: escolhe o item
    #expect(!EditorSelection.clickKeepsRange(marked, at: 3, shift: true, command: false))  // com tecla: muda a seleção
    #expect(!EditorSelection.clickKeepsRange(nil, at: 3, shift: false, command: false))
}

@MainActor
@Test func cliqueNoIntervaloNaoOApagaEForaApaga() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/tmp/nao-existe.foca")))
    model.edits = Edits(keep: [range(0, 10)], zoom: [])
    model.range = range(2, 5)
    model.click(.clip(0), at: 3, count: 1, shift: false, command: false)
    #expect(model.range == range(2, 5) && model.selected.isEmpty)
    model.click(.clip(0), at: 7, count: 1, shift: false, command: false)
    #expect(model.range == nil && model.selected == [.clip(0)])
}

@Test func tesouraSegueOQueEstaEscolhido() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 2, end: 6, text: "uma frase longa")])
    #expect(SplitTarget.of(selection: .caption(0), range: nil, edits: edits, at: 4) == .caption(0))
    #expect(SplitTarget.of(selection: .caption(0), range: nil, edits: edits, at: 8) == .video)  // agulha fora da frase
    #expect(SplitTarget.of(selection: .media(.audio, 1), range: nil, edits: edits, at: 4) == .media(.audio, 1))
    #expect(SplitTarget.of(selection: .zoom(0), range: nil, edits: edits, at: 4) == .video)
    #expect(SplitTarget.of(selection: nil, range: range(1, 3), edits: edits, at: 4) == .range(range(1, 3)))
}

@MainActor
@Test func tesouraComIntervaloCortaNasDuasPontas() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/tmp/nao-existe.foca")))
    model.edits = Edits(keep: [range(0, 10)], zoom: [])
    model.range = range(2, 5)
    model.splitAtPlayhead()
    #expect(model.edits.keep == [range(0, 2), range(2, 5), range(5, 10)])
    #expect(model.range == range(2, 5))  // dividir não muda o tempo: o intervalo fica
}

@Test func menusMostramOsAtalhos() {
    #expect(ItemMenuEntry.trimStart.shortcut?.menuKey.key == "q" && ItemMenuEntry.trimStart.shortcut?.menuKey.modifiers == [])
    #expect(ItemMenuEntry.trimEnd.shortcut?.menuKey.key == "w")
    #expect(ItemMenuEntry.split.shortcut?.menuKey.key == "b" && ItemMenuEntry.split.shortcut?.menuKey.modifiers == .command)
    #expect(ItemMenuEntry.splitCaption.shortcut == .split)
    #expect(ItemMenuEntry.duplicate.shortcut?.menuKey.modifiers == .command)
    #expect(ItemMenuEntry.delete(count: 2).shortcut?.menuKey.key == "\u{8}")  // ⌫, e não ⌦
    #expect(ItemMenuEntry.options.shortcut?.menuKey.key == "\r")
    #expect(ItemMenuEntry.marker.shortcut?.menuKey.key == "m" && ItemMenuEntry.marker.shortcut?.menuKey.modifiers == [])
    #expect(ItemMenuEntry.focus.shortcut == nil)
}

@Test func voltarDoPainelLevaAAbaDoTipo() {
    let all: [InspectorGroup] = [.scene, .zoom, .cursor, .keystrokes, .camera, .captions, .sound, .silences]
    #expect(InspectorGroup.home(of: .item(.zoom(3)), current: .sound, tabs: all) == .zoom)
    #expect(InspectorGroup.home(of: .item(.caption(0)), current: .zoom, tabs: all) == .captions)
    #expect(InspectorGroup.home(of: .item(.media(.audio, 0)), current: .zoom, tabs: all) == .sound)
    #expect(InspectorGroup.home(of: .item(.clip(1)), current: .cursor, tabs: all) == .cursor)  // o trecho: onde estava
    #expect(InspectorGroup.home(of: .seam(1), current: .scene, tabs: all) == .scene)
    #expect(InspectorGroup.home(of: .item(.media(.audio, 0)), current: .zoom, tabs: [.scene, .zoom]) == .zoom)  // sem aba Som
}

@Test func intervaloAVistaQuandoAlgumPedacoApareceNaLinhaDoTempo() {
    let visible = range(10, 20)
    #expect(EditorModel.isShown(range(5, 12), in: visible))  // uma ponta já basta
    #expect(EditorModel.isShown(range(2, 30), in: visible))  // maior que a vista
    #expect(!EditorModel.isShown(range(2, 10), in: visible))  // encostado na borda não aparece
    #expect(!EditorModel.isShown(range(25, 30), in: visible))
    #expect(EditorModel.isShown(range(25, 30), in: nil))  // linha do tempo ainda sem medida
}

@Test func zoomNoIntervaloCurtoDemaisNaoMexeNosVizinhos() {
    var edits = Edits(keep: [range(0, 20)], zoom: [zoom(0, 2.1), zoom(2.2, 5)])
    let before = edits.zoom
    #expect(edits.addZoom(covering: range(2, 2.3), events: [], duration: 20) == nil)  // 0,3 s entre dois zooms
    #expect(edits.zoom == before)
}

@Test func empurrarDezQuadrosUsaOptionQueNaoMudaATecla() {
    #expect(EditorShortcut.nudgeBackMore.label == "⌥," && EditorShortcut.nudgeForwardMore.label == "⌥.")
    #expect(EditorShortcut.nudgeBackMore.conflictsWithTyping && EditorShortcut.nudgeForwardMore.conflictsWithTyping)  // ⌥, escreve "≤"
    for item in [EditorShortcut.nudgeBackMore, .nudgeForwardMore] {
        #expect(EditorShortcut.allCases.filter { $0.shortcut == item.shortcut } == [item])
    }
}

@Test func duracaoDoIntervaloSaiEmSegundosAbaixoDeUmMinuto() {
    // "0:58.5" na barrinha se lia como um ponto do vídeo: abaixo de um minuto, a duração vai em segundos.
    #expect(TimeRange.durationLabel(1.0 / 60) == ValueSlider.text(0.02, .seconds))
    #expect(TimeRange.durationLabel(58.5) == SeamTransitionOptions.seconds(58.5))
    #expect(TimeRange.durationLabel(83.4) == formatTime(83.4))
}

@Test func umTrechoSoSeChamaVideoInteiro() {
    let whole = ItemPosition(item: .clip(0), number: 1, count: 1, span: range(0, 10))
    #expect(whole.title == String(localized: "Vídeo inteiro · \(formatTime(0)) a \(formatTime(10))"))
    #expect(ItemPosition(item: .clip(0), number: 1, count: 2, span: range(0, 10)).title != whole.title)  // com mais de um, o número
}


@Test func iconeDaTransicaoParaEmCadaCenaEPassaNasBeiradas() {
    #expect(TransitionIcon.mix(0.1) == 0)
    #expect(TransitionIcon.mix(0.6) == 1)
    #expect(abs(TransitionIcon.mix(0.425) - 0.5) < 1e-9)
    #expect(abs(TransitionIcon.mix(0.925) - 0.5) < 1e-9)
}

@Test func efeitoDaEmendaAndaDeZeroAUmEMisturaSoOsQuePrecisamDoOutroTrecho() {
    #expect(SeamEffect.progress(offset: -0.25, half: 0.25) == 0)
    #expect(SeamEffect.progress(offset: 0, half: 0.25) == 0.5)
    #expect(SeamEffect.progress(offset: 0.25, half: 0.25) == 1)
    #expect(SeamEffect.progress(offset: 9, half: 0.25) == 1)  // fora da emenda, no limite
    #expect(TimeRange.Transition.allCases.filter(\.blends) == [.dissolve, .slide, .wipe, .zoom, .blur])
    #expect([0.3, 0.5].contains(TimeRange.nearestTransitionDuration(0.4)))  // a padrão antiga
    #expect(TimeRange.nearestTransitionDuration(0.8) == 1.0)
}

@Test func areaDeCursorDeCimaRecortaADeBaixo() {
    let track = NSRect(x: 0, y: 0, width: 100, height: 20), clip = NSRect(x: 40, y: 0, width: 20, height: 20)
    let areas = CursorAreas.visible([(track, .pointingHand), (clip, .openHand)])
    // O item inteiro com a mão aberta; da faixa, só o que sobra dos dois lados.
    #expect(areas.filter { $0.1 == .openHand }.map(\.0) == [clip])
    let rest = areas.filter { $0.1 == .pointingHand }.map(\.0)
    #expect(rest.contains(NSRect(x: 0, y: 0, width: 40, height: 20)))
    #expect(rest.contains(NSRect(x: 60, y: 0, width: 40, height: 20)))
    #expect(rest.allSatisfy { $0.intersection(clip).isEmpty })
}

@Test func fraseComTodasAsPalavrasCortadasNaoOcupaLugarParaUmaNova() {
    // "olá mundo" fala de 2 a 4, mas os cortes tiraram as duas palavras: a frase some da faixa e do vídeo.
    let words = [Word(text: "olá", start: 2.2, end: 2.8), Word(text: "mundo", start: 3.1, end: 3.8)]
    let line = Caption(start: 2, end: 4, text: "olá mundo", words: words, source: .microphone)
    var edits = Edits(keep: [TimeRange(start: 0, end: 2.1), TimeRange(start: 3.9, end: 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [line])
    #expect(edits.addCaption(at: 2, duration: 10, language: "pt-BR") != nil)
}

@MainActor @Test func marcarIntervaloAtravessaEmendasSemMoverTrechosNemAgulha() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    let edits = Edits(keep: [range(0, 2), range(4, 6), range(8, 12)], zoom: [])
    model.edits = edits
    model.clock.time = 3
    model.selection = .clip(1)
    model.markRange(from: 5, to: 1, addingTo: [])
    #expect(!model.hasRange && model.selection == .clip(1) && model.rangeFrame == nil)

    model.chooseTool(range: true)
    model.beginRangeDrag()
    model.markRange(from: 5, to: 1, addingTo: [])
    #expect(model.ranges == [range(1, 5)])
    #expect(model.rangeFrame == 1 && model.selected.isEmpty && model.rangeTool)
    model.endGesture()

    let previous = model.ranges
    model.beginRangeDrag()
    model.markRange(from: 6, to: 7, addingTo: previous)
    #expect(model.ranges == [range(1, 5), range(6, 7)])
    #expect(abs((model.rangeFrame ?? 0) - (7 - model.frameDuration)) < 1e-9)
    #expect(abs(model.edgeTime(of: range(6, 7.001), start: false) - 7) < 1e-9)
    #expect(model.edgeTime(of: range(6.999, 7), start: false) == 6.999)
    model.markRange(from: 6, to: 4, addingTo: previous)
    #expect(model.ranges == [range(1, 6)])
    model.markRange(from: 6, to: 6, addingTo: previous)
    #expect(model.ranges == previous && model.rangeFrame == nil)
    model.endGesture()
    #expect(model.clock.time == 3 && model.edits == edits && model.history.isEmpty)
}

@MainActor @Test func marcarPeloTecladoUsaOQuadroSobOMouseOuAAgulha() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.edits = Edits(keep: [range(0, 2), range(4, 9)], zoom: [])
    model.clock.time = 1
    model.clock.skim = 2.5
    model.markRangeStart()
    model.clock.skim = 4
    model.markRangeEnd()
    #expect(model.range == range(2.5, 4))
    model.markClipRange()
    #expect(model.range == range(2, 7))
    model.clock.skim = nil
    model.markClipRange()
    #expect(model.range == range(0, 2))
}

@Test func intervaloDepoisDosSilenciosApagaSoOQueFoiMarcado() throws {
    var e = Edits(keep: [range(0, 12)], zoom: [])
    let cut = e.cutSilences([range(2, 4), range(6, 8)])
    #expect(cut)
    let original = e
    let selection = [range(1, 5), range(6, 7)]
    try e.retainSelection(selection, keeping: false)
    #expect(e.keep == [range(0, 1), range(9, 10), range(11, 12)])
    var kept = original
    try kept.retainSelection(selection, keeping: true)
    #expect(kept.keep == [range(1, 2), range(4, 6), range(8, 9), range(10, 11)])
    #expect(e.restorableSilences.isEmpty)
    #expect(CutPreview.windows(selection, duration: 8) == [range(0, 3), range(0, 3)])
}

@Test func ocultarAtravessaEmendasSemAtingirACopiaNemMudarODuracao() throws {
    var e = Edits(keep: [range(0, 4), range(0, 4, speed: 2), range(8, 12)], zoom: [])
    let before = e, spans = [range(4.02, 6.02), range(8, 9)]
    e.setSource(.camera, on: false, inEdited: spans, hasCamera: true)
    e.setSource(.microphone, on: false, inEdited: spans, hasCamera: true)
    #expect(e.keepsTiming(of: before))
    for t in [4.03, 5.99, 6.01, 8.5] {
        #expect(!e.isOn(.camera, atEdited: t, hasCamera: true))
        #expect(!e.isOn(.microphone, atEdited: t, hasCamera: true))
        #expect(e.isOn(.screen, atEdited: t, hasCamera: true))
        #expect(e.isOn(.system, atEdited: t, hasCamera: true))
    }
    for t in [1.0, 4.01, 6.03, 7, 9.01] { #expect(e.isOn(.camera, atEdited: t, hasCamera: true)) }
    let area = Sides(top: 0.1, bottom: 0.2, left: 0.3, right: 0.1)
    e.blur(area, inEdited: spans)
    let restored = try JSONDecoder().decode(Edits.self, from: JSONEncoder().encode(e))
    #expect(restored == e)
    #expect(restored.keep.filter { !$0.blurAreas.isEmpty }.count == 3)
    e.blur(nil, inEdited: spans)
    #expect(e.keep.allSatisfy { $0.blurAreas.isEmpty })
}

@Test func areaDeCliqueDosMarcadoresDivideOEspacoEntreVizinhos() {
    let visible = CGRect(x: 100, y: 0, width: 200, height: 20)
    let marks = Ruler.markerTargets([0, 1, 1.1, 2, 3, 4], pps: 100, visible: visible)
    #expect(marks.map(\.time) == [1, 1.1, 2, 3])
    #expect(marks[0].hit.contains(4) && !marks[0].hit.contains(6))
    #expect(marks[1].hit.contains(6) && !marks[1].hit.contains(4))
    #expect(marks[2].hit == 88..<112)
    #expect(marks[3].hit.contains(199))
}

@MainActor @Test func imaEncaixaNoMarcadorDepoisDeCortarSilencio() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    let original = model.snapping
    defer { model.snapping = original }
    model.edits = Edits(keep: [range(0, 2), range(4, 10)], zoom: [])
    model.edits.markers = [6]
    model.snapping = true
    #expect(model.snapped(4.07, pps: 100) == 4)
    #expect(model.snapped(4.09, pps: 100) == 4.09)
    #expect(model.snapped(4.07, pps: 200) == 4.07)
    #expect(!model.edits.editPoints().contains(4))
    model.snapping = false
    #expect(model.snapped(4.07, pps: 100) == 4.07)
}

@Test func marcadorSegueOCorteEARepeticao() throws {
    var e = Edits(keep: [range(0, 10)], zoom: [])
    e.toggleMarker(atEdited: 6, tolerance: 0.01)
    try e.deleteEdited(range(2, 4))
    e.duplicateClip(1)
    #expect(e.editedMarkers == [4, 10])
    let notes = [RecordingMark(t: 6, text: "Resultado")]
    e.keep[1].speed = 2
    let positions = e.markerPositions(notes)
    #expect(positions.map(\.t) == [3, 7])
    #expect(positions.map(\.original) == [6, 6])
    #expect(positions.compactMap(\.text) == ["Resultado", "Resultado"])
    e.keep[1].speed = 1
    e.toggleMarker(atEdited: 10, tolerance: 0.01)
    #expect(e.markers.isEmpty)
}

@Test func restaurarUmaPausaPreservaAsOutrasEOCorteManual() throws {
    var e = Edits(keep: [range(0, 10)], zoom: [])
    let cut = e.cutSilences([range(0, 1), range(3, 4), range(6, 7), range(9, 10)])
    #expect(cut)
    e = try JSONDecoder().decode(Edits.self, from: JSONEncoder().encode(e))
    #expect(e.restorableSilences.map(\.time) == [0, 2, 4, 6])
    let at = e.restoreSilence(range(3, 4))
    #expect(at == 2)
    #expect(e.restorableSilences.map(\.time) == [0, 5, 7])
    try e.deleteEdited(range(1, 1.5))
    #expect(e.restorableSilences.map(\.pause) == [range(0, 1), range(6, 7), range(9, 10)])
}

@Test func previaMostraDoisSegundosDeCadaLadoSemPassarDasPontas() {
    #expect(CutPreview.windows([range(4, 6), range(10, 11)], duration: 15) == [range(2, 6), range(6, 10)])
    #expect(CutPreview.windows([range(0, 1)], duration: 10) == [range(0, 2)])
    #expect(CutPreview.windows([range(8, 10)], duration: 10) == [range(6, 8)])
    #expect(TimelineOverview.offset(fraction: 0.5, width: 100, total: 500) == 200)
    #expect(TimelineOverview.offset(fraction: 1, width: 100, total: 500) == 400)
    #expect(BlurPicker.rectangle(from: CGPoint(x: 80, y: 90), to: CGPoint(x: -4, y: 10),
                                 size: CGSize(width: 100, height: 100)) == CGRect(x: 0, y: 0.1, width: 0.8, height: 0.8))
}

@MainActor @Test func escRespeitaPreviaEDesfoqueEVoltaAoPonteiro() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.chooseTool(range: true)
    #expect(model.canExitRange)
    model.ranges = [range(1, 2), range(3, 4)]
    model.previewingCut = true
    #expect(!model.canExitRange)
    model.previewingCut = false
    model.pickingBlur = true
    #expect(!model.canExitRange)
    model.pickingBlur = false
    #expect(model.canExitRange)
    model.chooseTool(range: false)
    #expect(!model.hasRange && !model.rangeTool && !model.canExitRange)
}

@MainActor @Test func removerVariosIntervalosGeraUmPassoNoHistorico() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    let undo = UndoManager()
    undo.groupsByEvent = false
    model.undoManager = undo
    model.edits = Edits(keep: [range(0, 10)], zoom: [])
    model.chooseTool(range: true)
    model.ranges = [range(1, 2), range(5, 7)]
    #expect(model.focusSpan == range(1, 7))
    undo.beginUndoGrouping()
    model.deleteSelection()
    undo.endUndoGrouping()
    #expect(model.duration == 7 && model.history.count == 1 && !model.hasRange)
    model.undo()
    #expect(model.duration == 10 && !model.canUndo)
    model.redo()
    #expect(model.duration == 7 && model.history.count == 1)
}

@Test func apresentadorAcompanhaCortesAntesDeleEMarcaMudancaInterna() throws {
    var e = Edits(keep: [range(0, 12)], zoom: [])
    let file = PresenterImport(file: "voz.mp4", length: 4, hasAudio: true)
    try e.addPresenter(file, at: 4, audio: nil, hasCamera: false)
    #expect(!e.needsSync(0) && e.sounds[0].presenter?.usesAudio == true && !e.camera.mirror)
    #expect(throws: FocaError.self) { try e.addPresenter(file, at: 5, audio: nil, hasCamera: false) }
    #expect(throws: FocaError.self) { try e.addPresenter(file, at: 9, audio: nil, hasCamera: false) }
    try e.deleteEdited(range(1, 2))
    #expect(e.sounds[0].start == 3 && !e.needsSync(0))
    try e.deleteEdited(range(4, 5))
    #expect(e.needsSync(0))
    e.alignPresenter(0)
    #expect(!e.needsSync(0))
    #expect(try JSONDecoder().decode(Edits.self, from: JSONEncoder().encode(e)) == e)
    e.moveMedia(.audio, 0, toStart: 0, videoDuration: 10)
    #expect(e.needsSync(0))
}

@Test func trechoExportadoRecortaApresentadorNaPosicaoDoArquivo() throws {
    var e = Edits(keep: [range(0, 10)], zoom: [])
    let file = PresenterImport(file: "vídeo.mov", length: 5, hasAudio: false)
    try e.addPresenter(file, at: 2, audio: nil, hasCamera: false)
    let excerpt = try e.excerpt(fromEdited: 3, to: 5)
    let clip = try #require(excerpt.sounds.first)
    #expect(clip.start == 0 && clip.length == 2 && clip.offset == 1 && !excerpt.needsSync(0))
    #expect(try e.excerpt(fromEdited: 8, to: 9).sounds.isEmpty)
    #expect(e.splitMedia(.audio, 0, at: 4) == 1)
    #expect(!e.needsSync(0) && !e.needsSync(1))
    #expect(e.sounds[1].offset == 2 && e.sounds[1].presenter?.usesAudio == false)
}

@Test func apresentadorDuplicadoMantemReferenciaESinalizaMudancaDeVelocidade() throws {
    var e = Edits(keep: [range(0, 4), range(0, 4)], zoom: [])
    try e.addPresenter(PresenterImport(file: "cena.mp4", length: 2, hasAudio: true), at: 5, audio: false, hasCamera: true)
    #expect(!e.needsSync(0) && e.sounds[0].presenter?.usesAudio == false)
    e.setSpeed(0, 2)
    #expect(e.sounds[0].start == 3 && !e.needsSync(0))
    e.setSpeed(1, 2)
    #expect(e.needsSync(0))
}

@Test func importarApresentadorPreservaACameraOcultaESeparaAsFaixas() throws {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    edits.camera.look = .hidden
    edits.shown.remove(.camera)
    let media = PresenterImport(file: "animado.mov", length: 2, hasAudio: false)
    try edits.addPresenter(media, at: 1, audio: nil, hasCamera: true)
    edits.addMedia(.audio, file: "aviso.wav", fileLength: 1, at: 4, videoDuration: 10)
    try edits.addPresenter(media, at: 6, audio: nil, hasCamera: true)
    #expect(edits.camera.look == .hidden && !edits.shown.contains(.camera))
    #expect(edits.sounds.map(\.lane) == [0, 1, 0])
    let moved = edits.moveMedia(.audio, 1, toLane: 0, start: 4, videoDuration: 10)
    #expect(!moved)
}

@Test func marcadoresVisiveisSaemDaBuscaBinariaIgualAoFiltro() {
    let times = (0..<500).map { Double($0) * 0.37 }
    for (minX, width) in [(0.0, 50.0), (13.7, 200), (400, 80), (-30, 40), (5000, 100)] {
        let visible = CGRect(x: minX, y: 0, width: width, height: 20)
        let expected = times.indices.filter { visible.minX...visible.maxX ~= times[$0] * 10 }
        let range = Ruler.markerRange(times, pps: 10, visible: visible)
        #expect(Array(range) == expected)
    }
    #expect(Ruler.markerRange([], pps: 10, visible: CGRect(x: 0, y: 0, width: 50, height: 20)).isEmpty)
}

@Test func areaDeCliqueDoMarcadorUsaOsVizinhosForaDaVista() {
    // O de 3 s está na borda da vista, mas o vizinho de 3,1 s (fora) já aperta a área dele.
    let visible = CGRect(x: 0, y: 0, width: 300, height: 20)
    let targets = Ruler.markerTargets([2, 3, 3.1], pps: 100, visible: visible)
    #expect(targets.map(\.time) == [2, 3])
    #expect(targets[1].hit.upperBound < 305.1 && targets[1].hit.upperBound > 304.9)
    let times = [0.0, 0.01, 0.02, 5]
    #expect(Ruler.markerSlot(times, 1, pps: 100).hit == 0.5..<1.5)  // apertado: até o meio do caminho para cada vizinho
    let alone = Ruler.markerSlot(times, 3, pps: 100)
    #expect(alone.hit == 488..<512)
}

@Test func itemEstreitoSobOPonteiro() {
    let items = [ThinItem(id: 7, x: 10, width: 4), ThinItem(id: 3, x: 0, width: 6), ThinItem(id: 9, x: 14, width: 2)]
    #expect(ThinItem.at(0, in: items) == 3)
    #expect(ThinItem.at(5.9, in: items) == 3)
    #expect(ThinItem.at(6, in: items) == nil)  // o vão entre dois
    #expect(ThinItem.at(13.9, in: items) == 7)
    #expect(ThinItem.at(14, in: items) == 9)   // o fim de um é o começo do vizinho
    #expect(ThinItem.at(16, in: items) == nil)
    #expect(ThinItem.at(3, in: []) == nil)
}

@Test func legendaEstreitaSobrepostaPegaSoNaMetadeDela() {
    let mic = CaptionTrack.thinItem(id: 1, x: 10, width: 6, half: true, system: false, trackHeight: 36)
    let system = CaptionTrack.thinItem(id: 2, x: 12, width: 6, half: true, system: true, trackHeight: 36)
    let items = [mic, system, CaptionTrack.thinItem(id: 3, x: 30, width: 6, half: false, system: true, trackHeight: 36)]
    #expect(ThinItem.at(13, y: 2, in: items) == 1)     // em cima, o microfone
    #expect(ThinItem.at(13, y: 34, in: items) == 2)    // embaixo, o som da tela, mesmo com o microfone antes na lista
    #expect(ThinItem.at(13, y: 18, in: items) == nil)  // o vão entre as metades
    #expect(ThinItem.at(31, y: 18, in: items) == 3)    // a inteira pega em toda a altura
}

@Test func trechoEstreitoContinuaVisivel() {
    let clip = TimeRange(start: 0, end: 2)
    #expect(ClipsTrack.width(clip, pps: 10) == 18)  // 1 pt de vão de cada lado
    #expect(ClipsTrack.width(clip, pps: 0.1) == 2)  // nunca some
}

@Test func trechoSobOPonteiroPelaPosicao() {
    let starts = [0.0, 2, 2.5, 10]
    #expect(ClipsTrack.clip(at: 0, starts: starts, total: 12) == 0)
    #expect(ClipsTrack.clip(at: 1.99, starts: starts, total: 12) == 0)
    #expect(ClipsTrack.clip(at: 2, starts: starts, total: 12) == 1)   // na emenda, o que começa ali
    #expect(ClipsTrack.clip(at: 9.9, starts: starts, total: 12) == 2)
    #expect(ClipsTrack.clip(at: 11.9, starts: starts, total: 12) == 3)
    #expect(ClipsTrack.clip(at: 12, starts: starts, total: 12) == nil)  // depois do fim
    #expect(ClipsTrack.clip(at: -0.1, starts: starts, total: 12) == nil)
    #expect(ClipsTrack.clip(at: 1, starts: [], total: 0) == nil)
}

@MainActor @Test func linhaDoTempoNaoEsticaAlemDasFaixas() {
    // Gravação, zoom e legendas: 8 + 20 da régua, 2 + 56 + 2 × 42 + 8 das faixas, 20 da rolagem para o lado.
    #expect(EditorTimeline.contentHeight(lanes: 2) == 198)
    #expect(EditorContent.timelineRange(inner: 1000, lanes: 2) == 160...237)   // janela alta: o teto são as faixas
    #expect(EditorContent.timelineRange(inner: 1000, lanes: 4).upperBound == 321)  // mais faixas, mais altura
    #expect(EditorContent.timelineRange(inner: 400, lanes: 4).upperBound < 237)    // janela baixa: o vídeo mantém o mínimo
    #expect(EditorContent.timelineRange(inner: 100, lanes: 2) == 160...160)        // nunca abaixo do mínimo dela
}

@MainActor @Test func faixaQueEntraOuSaiLevaAAlturaDoPainel() {
    #expect(EditorContent.timelineHeight(237, lanes: 2, to: 5) == 363)  // três faixas a mais: 3 × 42
    #expect(EditorContent.timelineHeight(363, lanes: 5, to: 2) == 237)  // e de volta ao tirar
    #expect(EditorContent.timelineHeight(200, lanes: 2, to: 3) == 242)  // painel menor que as faixas cresce o mesmo tanto
    #expect(EditorContent.timelineHeight(900, lanes: 2, to: 3) == 279)  // altura salva acima do teto parte do teto
    #expect(EditorContent.timelineHeight(200, lanes: 2, to: 2) == 200)  // ao abrir, nada muda
    let minimum = EditorContent.timelineHeight(160, lanes: 3, to: 2)
    #expect(minimum == 160)
    #expect(EditorContent.timelineHeight(minimum, lanes: 2, to: 3) == 202)
    #expect(EditorContent.timelineHeight(118, lanes: 2, to: 3) == 202)  // altura antiga salva abaixo do mínimo
}

@Test func nomeDoMarcadorGanhaDaGravacaoESaiComEle() throws {
    var e = Edits(keep: [range(0, 20)], zoom: [])
    e.markers = [5, 12]
    let marks = [RecordingMark(t: 5, text: "Abertura")]
    #expect(e.markerPositions(marks).map(\.text) == ["Abertura", nil])
    e.nameMarker(atEdited: 12, "  Instalar  ", marks: marks)
    e.nameMarker(atEdited: 5, "Começo", marks: marks)
    #expect(e.markerPositions(marks).map(\.text) == ["Começo", "Instalar"])
    // Arquivo salvo e lido de volta guarda os nomes; um edits.json antigo, sem a chave, continua abrindo.
    let saved = try JSONDecoder().decode(Edits.self, from: JSONEncoder().encode(e))
    #expect(saved.markerNames == e.markerNames)
    e.nameMarker(atEdited: 5, "", marks: marks)          // vazio tira até o texto da gravação
    #expect(e.markerPositions(marks).map(\.text) == [nil, "Instalar"])
    e.nameMarker(atEdited: 5, "Abertura", marks: marks)  // igual ao da gravação: nada a guardar
    #expect(e.markerNames.map(\.t) == [12])
    e.nameMarker(atEdited: 8, "Sem marcador aqui", marks: marks)
    #expect(e.markerNames.map(\.t) == [12])
    e.toggleMarker(atEdited: 12, tolerance: 0.01)        // o marcador sai e leva o nome
    #expect(e.markerNames.isEmpty && e.markers == [5])
}

@Test func pularEntreMarcadoresNoVideoEditado() {
    var e = Edits(keep: [range(10, 20), range(0, 10)], zoom: [])
    e.markers = [2, 15]  // editado: 15 vira 5 e 2 vira 12
    #expect(e.editedMarker(from: 0, forward: true) == 5)
    #expect(e.editedMarker(from: 5, forward: true) == 12)   // parado num marcador, vai ao seguinte
    #expect(e.editedMarker(from: 12, forward: true) == nil)
    #expect(e.editedMarker(from: 12, forward: false) == 5)
    #expect(e.editedMarker(from: 3, forward: false) == nil)
}

@MainActor @Test func marcadoresVizinhosNoTrechoAceleradoEscolhemOExato() {
    let model = EditorModel(project: Project(folder: URL(filePath: "/nao/existe.foca")))
    model.edits = Edits(keep: [TimeRange(start: 0, end: 40, speed: 20)], zoom: [])
    model.edits.markers = [20, 20.08]  // a 20×: 1 e 1,004 no vídeo editado, menos de um quadro um do outro
    let second = model.edits.editedMarkers[1]
    #expect(model.edits.editedMarker(from: 1, forward: true) == second)    // os saltos não pulam o vizinho
    #expect(model.edits.editedMarker(from: second, forward: false) == 1)
    model.seek(to: second)
    model.nameMarkerAtPlayhead()                                           // ⇧M abre o da agulha, não o primeiro
    #expect(model.namingMarker == second)
    model.nameMarker(at: second, "Fim")
    #expect(model.edits.markerNames.map(\.t) == [20.08])
    model.toggleMarker()                                                   // M tira o da agulha
    #expect(model.edits.markers == [20] && model.edits.markerNames.isEmpty)
    var e = model.edits
    e.toggleMarker(atEdited: -1, tolerance: 0.1)                           // fora do vídeo ou não finito: nada muda
    e.toggleMarker(atEdited: 3, tolerance: 0.1)
    e.toggleMarker(atEdited: .nan, tolerance: 0.1)
    #expect(e.markers == [20] && e.editedMarker(near: .infinity, tolerance: .infinity) == nil)
    e.toggleMarker(atEdited: 2, tolerance: 0)                              // no fim ainda põe, dentro do vídeo
    #expect(e.markers.count == 2 && e.editedMarkers.last! <= 2)
}

/// Espera a condição por até 10 s, sem depender de quanto a máquina demora.
@MainActor private func eventually(_ condition: () -> Bool) async throws -> Bool {
    for _ in 0..<500 {
        if condition() { return true }
        try await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}

@MainActor @Test func arquivoDeEdicoesIlegivelAvisaEApagadoVoltaASalvar() async throws {
    let (project, _) = try await syntheticProject(seconds: 1)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let model = EditorModel(project: project)
    await model.load()
    model.change { $0.cursor.visible = false }
    model.saveNow()
    #expect(try await eventually { project.editsDate() != nil })

    try Data("{ quebrado".utf8).write(to: project.editsURL)
    model.change { $0.frame.shadowStrength = 0.123 }
    model.saveNow()
    #expect(try await eventually { model.problem != nil })
    #expect(try Data(contentsOf: project.editsURL) == Data("{ quebrado".utf8))  // o que a pessoa ou o agente escreveu fica
    #expect(model.edits.frame.shadowStrength == 0.123)

    try FileManager.default.removeItem(at: project.editsURL)
    model.change { $0.frame.shadowStrength = 0.456 }
    model.saveNow()
    #expect(try await eventually {
        (try? JSONDecoder().decode(Edits.self, from: Data(contentsOf: project.editsURL)))?.frame.shadowStrength == 0.456
    })
}

@MainActor @Test func audioQueChegaNoMeioDoArrastoContinuaNoVideo() async throws {
    let (project, _) = try await syntheticProject(seconds: 1, microphone: true)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let model = EditorModel(project: project)
    await model.load()
    model.drag { $0.frame.shadowStrength = 0.2 }
    model.importMedia(project.microphoneURL, at: 0)
    #expect(try await eventually { !model.edits.sounds.isEmpty })
    model.drag { $0.frame.shadowStrength = 0.3 }  // o mouse ainda não soltou
    #expect(model.edits.sounds.count == 1)
    #expect(model.edits.frame.shadowStrength == 0.2)
    model.endGesture()
    model.drag { $0.frame.shadowStrength = 0.4 }  // o próximo arrasto vale
    model.endGesture()
    #expect(model.edits.frame.shadowStrength == 0.4 && model.edits.sounds.count == 1)
}

@Test func fonteLigadaPelosTemposDoComandoPegaOTrechoInteiro() {
    // O `foca timeline` responde 1.24 e 5.67 para um trecho de 1.234 a 5.678.
    var edits = Edits(keep: [range(0, 1), range(1.234, 5.678), range(7, 9)], zoom: [])
    edits.setSource(.microphone, false, in: range(1.24, 5.67), hasCamera: true)
    #expect(edits.keep.count == 3 && edits.keep.map { $0.sources[.microphone] } == [nil, false, nil])
    // Longe das bordas, continua dividindo onde a pessoa pediu.
    edits.setSource(.microphone, false, in: range(7.5, 8), hasCamera: true)
    #expect(edits.keep.map(\.start) == [0, 1.234, 7, 7.5, 8] && edits.keep[3].sources[.microphone] == false)
}

@MainActor @Test func passoEntreFaixasDeAudioEODaLinhaDoTempo() {
    // Uma faixa a mais aumenta a linha do tempo nesse tanto: é o que o bloco arrastado anda para cair na de baixo.
    #expect(MediaTrack.rowPitch == EditorTimeline.contentHeight(lanes: 2) - EditorTimeline.contentHeight(lanes: 1))
}

@Test func pausaRestauradaVoltaNaVelocidadeDosVizinhos() {
    var edits = Edits(keep: [range(0, 10)], zoom: [])
    let cut = edits.cutSilences([range(3, 5)])
    #expect(cut)
    edits.setSpeed(2)  // a faixa inteira, depois do corte
    let at = edits.restoreSilence(range(3, 5))
    #expect(at == 1.5 && edits.keep.map(\.speed) == [2, 2, 2])
    #expect(Timeline(keep: edits.keep).duration == 5)
    // Com um vizinho ainda na velocidade dela, a pausa fica como era.
    var mixed = Edits(keep: [range(0, 10)], zoom: [])
    mixed.cutSilences([range(3, 5)])
    mixed.setSpeed(0, 4)
    _ = mixed.restoreSilence(range(3, 5))
    #expect(mixed.keep.map(\.speed) == [4, 1, 1])
}

@Test func empurrarAudiosEncostadosNaoOsSepara() {
    // Guardados fora de ordem: o que toca depois entrou primeiro.
    var edits = Edits(keep: [range(0, 20)], zoom: [])
    edits.sounds = [MediaClip(file: "b.mp3", start: 3, length: 2), MediaClip(file: "a.mp3", start: 1, length: 2)]
    let both: Set<EditorSelection> = [.media(.audio, 0), .media(.audio, 1)]
    edits.nudge(both, by: 0.5, recording: 20, video: 20)
    #expect(edits.sounds.map(\.start) == [3.5, 1.5])
    edits.nudge(both, by: -0.5, recording: 20, video: 20)
    #expect(edits.sounds.map(\.start) == [3, 1])
}

@Test func textoESilenciosDeDuasHorasRespondemNaHora() {
    // 2 h em 1.000 trechos, uma frase de 8 palavras a cada 2 s e 1.000 pausas.
    let keep = (0..<1000).map { range(Double($0) * 7.2, Double($0) * 7.2 + 7) }
    let lines = (0..<3600).map { n -> Caption in
        let words = (0..<8).map { Word(text: "palavra\($0)", start: Double(n * 2) + Double($0) * 0.2, end: Double(n * 2) + Double($0) * 0.2 + 0.15) }
        return Caption(start: words[0].start, end: words[7].end, text: words.map(\.text).joined(separator: " "), words: words)
    }
    var edits = Edits(keep: keep, zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: lines)
    let clock = ContinuousClock()
    var pieces: [TranscriptPiece] = []
    let reading = clock.measure { pieces = edits.transcript() }
    // Refazia o texto de cada frase a cada um dos 1.000 trechos; metade disso já é o dobro do caminho de hoje.
    var same = 0
    let rejoining = clock.measure { for _ in 0..<500 { same += lines.count { $0.words?.map(\.text).joined(separator: " ") == $0.text } } }
    #expect(same == 500 * lines.count && reading < rejoining, "\(reading) contra \(rejoining)")
    #expect(pieces.count { !$0.isPause } == lines.flatMap { $0.words ?? [] }.count { w in keep.contains { $0.contains(w.start) } })
    let cuts = (0..<1000).map { range(Double($0) * 7.2 + 3, Double($0) * 7.2 + 4) }
    let cutting = clock.measure { edits.cut(cuts) }
    // O jeito antigo: cada trecho passava por todos os cortes.
    var slow: [TimeRange] = []
    let passing = clock.measure {
        for clip in keep {
            var parts = [clip]
            for cut in cuts {
                parts = parts.flatMap { part -> [TimeRange] in
                    guard cut.start < part.end, part.start < cut.end else { return [part] }
                    return [range(part.start, cut.start), range(cut.end, part.end)]
                }
            }
            slow += parts
        }
    }
    #expect(edits.keep == slow && cutting * 2 < passing, "\(cutting) contra \(passing)")
    #expect(edits.keep.count == 2000 && abs(Timeline(keep: edits.keep).duration - 6000) < 1e-6)
}

@Test func silencioComSomDaTelaFica() async throws {
    let project = Project(folder: FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).foca"))
    try FileManager.default.createDirectory(at: project.folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    /// Um tom nos segundos `heard` e silêncio no resto.
    func write(_ url: URL, heard: [ClosedRange<Double>]) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
        let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1])
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 480_000)!
        buffer.frameLength = 480_000
        for i in 0..<480_000 {
            let t = Double(i) / 48_000
            buffer.floatChannelData![0][i] = heard.contains { $0.contains(t) } ? 0.2 * sin(Float(t) * 2 * .pi * 440) : 0
        }
        try file.write(from: buffer)
    }
    // A pessoa fala no começo e no fim; no meio, um áudio toca na tela com a imagem parada. O `screen.mov` só com som basta.
    try write(project.microphoneURL, heard: [0...1, 9...10])
    let sound = project.folder.appending(path: "som.m4a")
    try write(sound, heard: [4...6])
    try FileManager.default.moveItem(at: sound, to: project.screenURL)
    var info = RecordingInfo(createdAt: .now, duration: 10, pixelWidth: 320, pixelHeight: 200, pixelsPerPoint: 2,
                             hasSystemAudio: true, hasMicrophone: true, hasCamera: false, cursors: [])
    // Com e sem eventos de mouse: sem eles a tela não é olhada, mas o som dela conta.
    for events in [[InputEvent(t: 0.5, x: 0.5, y: 0.5, kind: .move)], []] {
        let measure = try await SilenceCuts.measure(project, info: info, events: events)
        let kept = measure.cuts(minimum: 0.8, keepActivity: true)
        #expect(kept.count == 2 && !kept.contains { $0.start < 6 && 4 < $0.end }, "\(kept)")
        #expect(measure.cuts(minimum: 0.8, keepActivity: false).count == 1)  // a chave desligada corta a pausa inteira
    }
    info.hasSystemAudio = false
    let silent = try await SilenceCuts.measure(project, info: info, events: [])
    #expect(silent.activity.isEmpty && silent.cuts(minimum: 0.8, keepActivity: true).count == 1)
}
