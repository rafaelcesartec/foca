import Foundation
import os
import Testing
@testable import Foca

private func range(_ a: Double, _ b: Double) -> TimeRange { TimeRange(start: a, end: b) }

@Test func linhaDoTempoSemCortesEhIdentidade() {
    let timeline = Timeline(keep: [range(0, 10)])
    #expect(timeline.duration == 10)
    #expect(timeline.sourceTime(4) == 4)
    #expect(timeline.editedTime(4) == 4)
}

@Test func cortePulaOTrechoRemovido() {
    let timeline = Timeline(keep: [range(0, 3), range(5, 10)])
    #expect(timeline.duration == 8)
    #expect(timeline.sourceTime(2) == 2)
    #expect(timeline.sourceTime(3) == 5)   // logo depois do corte
    #expect(timeline.sourceTime(4) == 6)
    #expect(timeline.editedTime(4) == nil) // cortado
    #expect(timeline.editedTime(6) == 4)
}

@Test func cortarInicioEFimViraAparar() {
    let timeline = Timeline(keep: [range(1, 9)])
    #expect(timeline.sourceTime(0) == 1)
    #expect(timeline.sourceTime(100) == 9)  // além do fim: o último instante
}

@Test func trechosTocamNaOrdemDaListaESoEncostadosSeJuntam() {
    let timeline = Timeline(keep: [range(5, 8), range(8, 9), range(0, 3), range(2, 4), range(6, 6)])
    #expect(timeline.keep == [range(5, 9), range(0, 3), range(2, 4)])  // vazio sai; sobreposto fica (repete)
    #expect(timeline.duration == 9)
    #expect(timeline.sourceTime(4.5) == 0.5)  // depois dos 4 s de 5…9 vem o começo da gravação
}

@Test func pontaFinalNaEmendaFicaNoTrechoDeAntes() {
    let timeline = Timeline(keep: [range(0, 2), range(5, 8)])
    #expect(timeline.sourceTime(2) == 5)
    #expect(abs(timeline.sourceEnd(2) - 2) < 1e-9)
    #expect(abs(timeline.sourceEnd(3) - 6) < 1e-5)  // fora de emenda é o tempo comum
}

@Test func trechoRepetidoApareceDuasVezes() {
    let timeline = Timeline(keep: [range(0, 2), range(0, 2)])
    #expect(timeline.duration == 4)
    #expect(timeline.editedTimes(1) == [1, 3])
    #expect(timeline.editedTime(1) == 1)
    #expect(timeline.editedTimes(3).isEmpty)
}

@Test func trechoAceleradoDuraMenosEMapeiaOTempoDaGravacao() {
    let timeline = Timeline(keep: [TimeRange(start: 0, end: 4, speed: 2), range(10, 12)])
    #expect(timeline.duration == 4)
    #expect(timeline.sourceTime(1) == 2)
    #expect(timeline.sourceTime(2) == 10)
    #expect(timeline.editedTime(3) == 1.5)
    #expect(timeline.editedTime(11) == 3)
    #expect(timeline.speed(atEdited: 1) == 2 && timeline.speed(atEdited: 3) == 1)
    #expect(Timeline(keep: [TimeRange(start: 0, end: 1, speed: 0.5)]).duration == 2)
}

@Test func velocidadeDiferenteNaoJuntaTrechosEncostados() {
    let timeline = Timeline(keep: [range(0, 2), TimeRange(start: 2, end: 4, speed: 2)])
    #expect(timeline.keep.count == 2)
    #expect(timeline.duration == 3)
}

@Test func edicoesSobrevivemAoJSON() throws {
    var edits = Edits(keep: [range(0, 3), range(5, 10)], zoom: [ZoomSegment(start: 1, end: 2, x: 0.3, y: 0.4)])
    edits.frame.background = .color("#112233")
    edits.camera.position = .topLeft
    let decoded = try JSONDecoder().decode(Edits.self, from: JSONEncoder.foca.encode(edits))
    #expect(decoded == edits)
}

@Test func projetoGravaELeSeusArquivos() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    let project = try Project.create(in: library, date: date)
    let again = try Project.create(in: library, date: date)
    #expect(project != again)  // mesmo horário não sobrescreve

    let info = RecordingInfo(createdAt: date, duration: 12, pixelWidth: 2560, pixelHeight: 1600, pixelsPerPoint: 2,
                             hasSystemAudio: true, hasMicrophone: false, hasCamera: false, cursors: [])
    let events = [InputEvent(t: 1, x: 0.5, y: 0.5, kind: .down)]
    try project.save(info)
    try project.save(events)
    #expect(try project.loadInfo() == info)
    #expect(try project.loadEvents() == events)

    let initial = try project.loadEdits(info: info, events: events)
    #expect(initial.keep == [range(0, 12)])
    #expect(initial.zoom.count == 1)  // o clique virou zoom automático
    #expect(Library.projects(in: library) == [project])  // só os que têm recording.json
}

@Test func gravacaoSemPapelDeParedeMarcaOInfoEAntigaContinuaOpaca() throws {
    let old = try JSONDecoder().decode(RecordingInfo.self, from: Data(#"""
        {"createdAt":0,"duration":3,"pixelWidth":100,"pixelHeight":100,"pixelsPerPoint":2,
         "hasSystemAudio":false,"hasMicrophone":false,"hasCamera":false,"cursors":[]}
        """#.utf8))
    #expect(old.hasDesktop && old.kind == nil && old.marks.isEmpty && !old.maximumQuality)
    var screen = old
    screen.kind = .screen
    #expect(Edits.initial(info: screen, events: []).frame.spacing.isZero)  // a tela nasce inteira
    var window = old
    window.kind = .window
    // Toda gravação nova nasce com o "Fundo" desligado; ligar traz a janela sobre o fundo, a 25%.
    var windowEdits = Edits.initial(info: window, events: [])
    #expect(!windowEdits.frame.hasBackground)
    windowEdits.showBackground(true)
    #expect(windowEdits.frame.spacing == Sides(all: 0.25))
    #expect(try JSONDecoder().decode(RecordingInfo.self, from: JSONEncoder().encode(window)).kind == .window)
    var info = old
    info.hasDesktop = false
    #expect(try JSONDecoder().decode(RecordingInfo.self, from: JSONEncoder().encode(info)).hasDesktop == false)
}

@Test func duplicarCriaOutraEdicaoAoLadoSemMexerNaOriginal() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let project = try Project.create(in: library, date: Date(timeIntervalSince1970: 1_800_000_000))
    try Data("tela".utf8).write(to: project.screenURL)
    try Data("{}".utf8).write(to: project.infoURL)
    try Library.rename(project, to: "Lançamento")
    try Library.markExported(project)
    // Um fundo escolhido pela pessoa mora em media/ e é salvo com o caminho inteiro.
    let picture = library.appending(path: "fundo.png")
    try Data("imagem".utf8).write(to: picture)
    var edits = Edits(keep: [], zoom: [])
    edits.frame.background = .image(try project.adopt(picture))
    try project.save(edits)
    let info = RecordingInfo(createdAt: .now, duration: 5, pixelWidth: 1920, pixelHeight: 1080, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    try FileManager.default.removeItem(at: picture)

    let copy = try Library.duplicate(project)
    // A cópia usa o fundo da pasta dela: mandar a original para o Lixo não tira o fundo da cópia.
    #expect(try copy.loadEdits(info: info, events: []).frame.background == .image(copy.mediaFolder.appending(path: "fundo.png")))
    #expect(try project.loadEdits(info: info, events: []).frame.background == .image(project.mediaFolder.appending(path: "fundo.png")))
    #expect(copy.name == project.name + " 2")
    #expect(try Data(contentsOf: copy.screenURL) == Data("tela".utf8))
    #expect(try Data(contentsOf: copy.editsURL) == Data(contentsOf: project.editsURL))
    #expect(copy.loadEntry() == LibraryEntry(title: "Lançamento cópia", exportedAt: nil))  // a cópia ainda não foi exportada
    #expect(project.loadEntry().title == "Lançamento" && project.loadEntry().exportedAt != nil)
    // A segunda cópia não cai em cima da primeira, e nada fica para trás além das três pastas.
    #expect(try Library.duplicate(project).name == project.name + " 3")
    #expect(try FileManager.default.contentsOfDirectory(atPath: library.path).count == 3)
    // Ficam juntas na biblioteca, que ordena pelo nome da pasta.
    #expect(Library.projects(in: library).map(\.name) == [project.name + " 3", project.name + " 2", project.name])
}

@Test func gravacaoNovaUsaOPapelDeParedeDoMacEOEstiloEscolhidoGanha() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let project = try Project.create(in: library, date: Date(timeIntervalSince1970: 1_800_000_000))
    let info = RecordingInfo(createdAt: .now, duration: 5, pixelWidth: 1920, pixelHeight: 1080, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    let wallpaper = Background.image(URL(filePath: "/System/Library/Desktop Pictures/Sonoma.heic"))
    #expect(try project.loadEdits(info: info, events: [], style: nil, background: wallpaper).frame.background == wallpaper)
    #expect(try project.loadEdits(info: info, events: [], style: nil).frame.background == FrameStyle().background)  // sem papel cheio
    var style = Style(name: "Azul", from: Edits(keep: [], zoom: []))
    style.frame.background = .color("#0000FF")
    #expect(try project.loadEdits(info: info, events: [], style: style, background: wallpaper).frame.background == .color("#0000FF"))
}

@Test func padraoDoFocaEstaEmUsoNumaGravacaoNova() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let project = try Project.create(in: library, date: Date(timeIntervalSince1970: 1_800_000_000))
    var info = RecordingInfo(createdAt: .now, duration: 5, pixelWidth: 1920, pixelHeight: 1080, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    let wallpaper = Background.image(URL(filePath: "/System/Library/Desktop Pictures/Sonoma.heic"))
    info.kind = .screen
    let edits = try project.loadEdits(info: info, events: [], style: nil, lastExport: nil, background: wallpaper)
    #expect(Style.foca(for: info, background: wallpaper).isApplied(to: edits, hasCamera: false))
}

@Test func qualidadeDaCapturaValeAteEscolherAQualidadeDoProjeto() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let project = try Project.create(in: library)
    var recording = info(camera: false, microphone: false, kind: .screen)
    var last = ExportSettings()
    last.maximumQuality = true
    #expect(try !project.loadEdits(info: recording, events: [], style: nil, lastExport: last).export.maximumQuality)
    recording.maximumQuality = true
    var edits = try project.loadEdits(info: recording, events: [], style: nil, lastExport: ExportSettings())
    #expect(edits.export.maximumQuality)
    edits.export.maximumQuality = false
    try project.save(edits)
    #expect(try !project.loadEdits(info: recording, events: [], style: nil, lastExport: last).export.maximumQuality)
}

@Test func gravacaoNovaAbreComAUltimaExportacaoEscolhida() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let project = try Project.create(in: library, date: Date(timeIntervalSince1970: 1_800_000_000))
    var info = RecordingInfo(createdAt: .now, duration: 5, pixelWidth: 2940, pixelHeight: 1912, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    var last = ExportSettings()
    (last.resolution, last.fps, last.codec) = (.p1440, 30, .h264)
    var style = Style(name: "Azul", from: Edits(keep: [], zoom: []))
    style.export.fps = 24
    // A última escolha ganha do estilo dos vídeos novos: é a mais recente.
    #expect(try project.loadEdits(info: info, events: [], style: style, lastExport: last).export == last)
    #expect(try project.loadEdits(info: info, events: [], style: style, lastExport: nil).export.fps == 24)
    // Numa gravação menor que a resolução escolhida, o Original: nunca aumenta sozinho.
    (info.pixelWidth, info.pixelHeight) = (1280, 800)
    #expect(try project.loadEdits(info: info, events: [], style: nil, lastExport: last).export.resolution == .original)
    // styles.json de antes, sem `lastExport`, abre.
    #expect(try JSONDecoder().decode(StyleBook.self, from: Data(#"{"styles":[]}"#.utf8)).lastExport == nil)
}

@Test func corDoDestaqueDaLegendaComecaAmarelaEFicaSalva() throws {
    let old = try JSONDecoder().decode(Captions.self, from: Data(#"{"spoken":"pt-BR","tracks":{}}"#.utf8))
    #expect(old.highlight == "#FFD133")  // legenda de antes da cor: o amarelo de sempre
    #expect(old.position == nil)          // e no lugar padrão
    var captions = old
    captions.highlight = "#00FF88"
    captions.position = Captions.Position(x: 0.3, y: 0.2)
    let decoded = try JSONDecoder().decode(Captions.self, from: JSONEncoder().encode(captions))
    #expect(decoded.highlight == "#00FF88" && decoded.position == captions.position)
}

@Test func edicoesIlegiveisDaoErroEmVezDeVoltarAsIniciais() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let project = try Project.create(in: library, date: Date(timeIntervalSince1970: 1_800_000_000))
    let info = RecordingInfo(createdAt: .now, duration: 12, pixelWidth: 2560, pixelHeight: 1600, pixelsPerPoint: 2,
                             hasSystemAudio: true, hasMicrophone: false, hasCamera: false, cursors: [])
    try Data("{quebrado".utf8).write(to: project.editsURL)
    #expect(throws: FocaError.self) { try project.loadEdits(info: info, events: [], style: nil) }
    #expect(try String(contentsOf: project.editsURL, encoding: .utf8) == "{quebrado")  // o arquivo fica como estava
}

@Test func legendaEscritaAMaoSemCamposOpcionaisAbre() throws {
    let json = #"{"keep":[{"start":0,"end":5}],"captions":{"tracks":{"pt-BR":[{"start":1,"end":2,"text":"oi"}]}}}"#
    let captions = try #require(try JSONDecoder().decode(Edits.self, from: Data(json.utf8)).captions)
    #expect(captions.visible && captions.size == 1)
    #expect(captions.spoken == "pt-BR" && captions.line(at: 1.5)?.text == "oi")
}

@Test func edicoesAntigasSemEstiloDoCursorContinuamAbrindo() throws {
    // edits.json de antes do estilo do cursor: tem que abrir com tudo que a pessoa fez, e o estilo padrão.
    var edits = Edits(keep: [TimeRange(start: 1, end: 9)], zoom: [])
    edits.cursor.size = 2.5
    edits.cursor.clickEffect = false
    var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(edits)) as? [String: Any])
    var cursor = try #require(json["cursor"] as? [String: Any])
    cursor.removeValue(forKey: "shape")
    json["cursor"] = cursor
    let decoded = try JSONDecoder().decode(Edits.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(decoded.keep == edits.keep)
    #expect(decoded.cursor.size == 2.5 && !decoded.cursor.clickEffect)
    #expect(decoded.cursor.shape == .system)
    // Sem estilo do cursor nenhum: abre como era antes da seta moderna.
    json.removeValue(forKey: "cursor")
    #expect(try JSONDecoder().decode(Edits.self, from: JSONSerialization.data(withJSONObject: json)).cursor == .legacy)
}

@Test func cursorNovoNasceComASetaModernaFaiscasEInclinado() throws {
    let cursor = Edits(keep: [], zoom: []).cursor
    #expect(cursor.visible && cursor.shape == .modern && cursor.size == 1.5 && cursor.smoothing == 0.6)
    #expect(cursor.hideWhenIdle && cursor.hideWhileTyping && cursor.tilts)
    #expect(cursor.clickEffect && cursor.clickStyle == .burst && cursor.clickSize == 1 && cursor.clickColor == CursorStyle.gray)
    // Um arquivo de antes desses campos abre como era: sem efeito, sem sumir parado e reto.
    let old = try JSONDecoder().decode(Edits.self, from: Data(#"{"keep":[{"start":0,"end":5}],"cursor":{"shape":"modern"}}"#.utf8)).cursor
    #expect(!old.clickEffect && old.clickStyle == .ripple && !old.hideWhenIdle && !old.tilts)
    #expect(!CursorStyle.legacy.tilts)
}

@Test func efeitosDeCliqueAntigosViramOEfeitoNovoNaCorDeAntes() throws {
    func cursor(_ json: String) throws -> CursorStyle {
        try JSONDecoder().decode(Edits.self, from: Data(#"{"keep":[{"start":0,"end":5}],"cursor":\#(json)}"#.utf8)).cursor
    }
    let disk = try cursor(#"{"clickEffect":true}"#)
    #expect(disk.clickEffect && disk.clickStyle == .dot && disk.clickColor == CursorStyle.gray)
    let ring = try cursor(#"{"clickRing":true}"#)
    #expect(ring.clickEffect && ring.clickStyle == .ripple && ring.clickColor == CursorStyle.yellow)
    let both = try cursor(#"{"clickEffect":true,"clickRing":true}"#)
    #expect(both.clickEffect && both.clickStyle == .ripple && both.clickColor == CursorStyle.yellow)
    // O alvo saiu do app: quem o usava abre com a onda, na mesma cor.
    let target = try cursor(##"{"clickEffect":true,"clickStyle":"target","clickColor":"#FFCC0A"}"##)
    #expect(target.clickStyle == .ripple && target.clickColor == CursorStyle.yellow)
    #expect(try !cursor(#"{"clickEffect":false,"clickRing":false}"#).clickEffect && !cursor("{}").clickEffect)
    #expect(CursorStyle.legacy.clickStyle == .dot && CursorStyle.legacy.clickColor == CursorStyle.gray)
    // O que o Foca grava agora vale como está, e um tipo que saiu do app cai no padrão sem derrubar o arquivo.
    var edits = Edits(keep: [range(0, 3)], zoom: [])
    (edits.cursor.clickEffect, edits.cursor.clickStyle, edits.cursor.clickColor) = (true, .burst, "#42825F")
    #expect(try JSONDecoder().decode(Edits.self, from: JSONEncoder.foca.encode(edits)) == edits)
    let unknown = try cursor(##"{"clickEffect":true,"clickStyle":"confete","clickColor":"#FF0000"}"##)
    #expect(unknown.clickEffect && unknown.clickStyle == .ripple && unknown.clickColor == "#FF0000")
    #expect(try cursor("{}").clickStyle == .ripple && cursor("{}").clickColor == CursorStyle.gray)  // o padrão: desligado, ondas cinza
}

@Test func edicaoAntigaSemEsconderAoDigitarLeFalse() throws {
    let json = #"{"keep":[{"start":0,"end":5}],"cursor":{"size":2,"shape":"modern"}}"#
    let cursor = try JSONDecoder().decode(Edits.self, from: Data(json.utf8)).cursor
    #expect(!cursor.hideWhileTyping && cursor.size == 2)
    #expect(try JSONDecoder().decode(Edits.self, from: JSONEncoder().encode(Edits(keep: [], zoom: []))).cursor.hideWhileTyping)  // o que o Foca grava agora vale como está
}

@Test func proporcaoQueSaiuAbreNoAutomaticoEAsOutrasContinuam() throws {
    let edits = Edits(keep: [TimeRange(start: 0, end: 5)], zoom: [])
    func aspect(_ raw: Any) throws -> FrameStyle.Aspect {
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(edits)) as? [String: Any])
        var frame = try #require(json["frame"] as? [String: Any])
        frame["aspect"] = raw
        frame["radius"] = 0.2
        json["frame"] = frame
        let frameDecoded = try JSONDecoder().decode(Edits.self, from: JSONSerialization.data(withJSONObject: json)).frame
        #expect(frameDecoded.radius == 0.2)  // o resto do frame sobrevive a um aspect que saiu
        return frameDecoded.aspect
    }
    for old: Any in ["classic", "21:9", 7] { #expect(try aspect(old) == .auto) }
    // Os valores em disco de cada proporção não mudam: wide e square já foram gravados assim, antes de saírem e voltarem.
    for (raw, expected) in [("auto", FrameStyle.Aspect.auto), ("wide", .wide), ("square", .square), ("portrait", .portrait), ("vertical", .vertical)] {
        #expect(try aspect(raw) == expected && expected.rawValue == raw)
    }
    // Os estilos salvos guardam o mesmo FrameStyle.
    let style = try JSONDecoder().decode(Style.self, from: Data(#"{"name":"A","frame":{"aspect":"classic"}}"#.utf8))
    #expect(style.frame.aspect == .auto)
    // O comando `foca` aceita a proporção escrita (16:9), o nome em disco e `original`; o resto não vale.
    #expect(FrameStyle.Aspect(argument: "original") == .auto && FrameStyle.Aspect(argument: "classic") == nil)
    for (argument, expected) in [("16:9", FrameStyle.Aspect.wide), ("1:1", .square), ("4:5", .portrait), ("9:16", .vertical), ("auto", .auto), ("wide", .wide)] {
        #expect(FrameStyle.Aspect(argument: argument) == expected)
    }
    // O Automático é a proporção da gravação; sem tamanho, 16:9.
    let screen = CGSize(width: 2940, height: 1912)
    #expect(FrameStyle.Aspect.auto.ratio(original: screen) == 2940.0 / 1912 && FrameStyle.Aspect.auto.ratio(original: .zero) == 16.0 / 9)
    let ratios: [Double] = FrameStyle.Aspect.allCases.dropFirst().map { $0.ratio(original: screen) }
    let expected: [Double] = [16.0 / 9.0, 1.0, 0.8, 0.5625]
    #expect(ratios == expected)
}

@Test func edicaoSemOsCamposDoLayoutVerticalAbreComoDivididoComACameraEmCima() throws {
    var edits = Edits(keep: [TimeRange(start: 0, end: 5)], zoom: [])
    edits.frame.verticalLayout = .bubble
    edits.frame.fillsScreen = false
    edits.frame.cameraOnTop = false
    edits.frame.cameraShare = 0.4
    var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(edits)) as? [String: Any])
    var frame = try #require(json["frame"] as? [String: Any])
    #expect(try JSONDecoder().decode(Edits.self, from: JSONEncoder().encode(edits)).frame == edits.frame)  // grava e lê de volta
    for key in ["verticalLayout", "fillsScreen", "cameraOnTop", "cameraShare"] { frame.removeValue(forKey: key) }
    json["frame"] = frame
    let old = try JSONDecoder().decode(Edits.self, from: JSONSerialization.data(withJSONObject: json)).frame
    #expect(old.verticalLayout == .split && old.fillsScreen && old.cameraOnTop && old.cameraShare == 1.0 / 3)
    #expect(FrameStyle().verticalLayout == .bubble && !FrameStyle().fillsScreen)  // a nova nasce flutuante, com a tela inteira
    frame["verticalLayout"] = "inventado"
    frame["cameraShare"] = 0.9  // fora da faixa: prende em 0,5
    json["frame"] = frame
    let odd = try JSONDecoder().decode(Edits.self, from: JSONSerialization.data(withJSONObject: json)).frame
    #expect(odd.verticalLayout == .bubble && odd.cameraShare == 0.5)
}

@Test func layoutsAntigosFitFillESplitViramFlutuanteEDivididoComOuSemPreencher() throws {
    let edits = Edits(keep: [TimeRange(start: 0, end: 5)], zoom: [])
    var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(edits)) as? [String: Any])
    var frame = try #require(json["frame"] as? [String: Any])
    frame.removeValue(forKey: "fillsScreen")
    func read(_ layout: String) throws -> FrameStyle {
        frame["verticalLayout"] = layout
        json["frame"] = frame
        return try JSONDecoder().decode(Edits.self, from: JSONSerialization.data(withJSONObject: json)).frame
    }
    let (fit, fill, split) = (try read("fit"), try read("fill"), try read("split"))
    #expect(fit.verticalLayout == .bubble && !fit.fillsScreen)
    #expect(fill.verticalLayout == .bubble && fill.fillsScreen)
    #expect(split.verticalLayout == .split && split.fillsScreen)
    #expect(try read("inventado").verticalLayout == .bubble)
    frame["fillsScreen"] = false  // o campo novo, quando existe, manda
    #expect(try !read("fill").fillsScreen)
}

@Test func edicoesAntigasSemLayoutContinuamAbrindo() throws {
    var edits = Edits(keep: [TimeRange(start: 0, end: 5)], zoom: [])
    edits.frame.radius = 0.2
    edits.frame.aspect = .vertical
    func decoded(_ change: (inout [String: Any]) -> Void) throws -> Edits {
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(edits)) as? [String: Any])
        var frame = try #require(json["frame"] as? [String: Any])
        change(&frame)
        json["frame"] = frame
        return try JSONDecoder().decode(Edits.self, from: JSONSerialization.data(withJSONObject: json))
    }
    let old = try decoded { _ in }
    #expect(old.frame.radius == 0.2 && old.frame.aspect == .vertical)
    #expect(try decoded { $0["showsScreen"] = false }.frame.radius == 0.2)  // a chave antiga é ignorada
    // E a chave antiga não volta a ser gravada.
    let saved = try #require(String(data: JSONEncoder().encode(edits), encoding: .utf8))
    #expect(!saved.contains("showsScreen"))
}

@Test func legendaNoArNoIdiomaMostrado() {
    var captions = Captions(spoken: "pt-BR", lines: [Caption(start: 1, end: 2, text: "Olá"), Caption(start: 2, end: 3, text: "pessoal")])
    captions.tracks["en"] = [Caption(start: 1, end: 3, text: "Hello everyone")]
    #expect(captions.line(at: 0.5) == nil)
    #expect(captions.line(at: 1.5)?.text == "Olá")
    #expect(captions.line(at: 2)?.text == "pessoal")  // a próxima começa onde a anterior acaba
    captions.language = "en"
    #expect(captions.line(at: 2.5)?.text == "Hello everyone")
}

@Test func legendasDeFontesDiferentesAparecemJuntas() {
    var captions = Captions(spoken: "pt-BR", lines: [Caption(start: 1, end: 3, text: "Olá", source: .microphone),
                                                     Caption(start: 2, end: 4, text: "Hello", source: .system)])
    #expect(captions.lines(at: 1.5).map(\.text) == ["Olá"])
    #expect(captions.lines(at: 2.5).map(\.text) == ["Olá", "Hello"])  // o microfone primeiro
    #expect(captions.line(at: 2.5)?.text == "Olá")
    #expect(captions.lines(at: 3.5).map(\.text) == ["Hello"])
    captions.tracks["pt-BR"]?[0].source = nil                          // sem fonte vale como microfone
    #expect(captions.lines(at: 2.5).map(\.text) == ["Olá", "Hello"])
}

@Test func juntarTranscricoesTiraOEcoDoAltoFalante() {
    let microphone = [Caption(start: 0, end: 2, text: "Bom dia, pessoal."),
                      Caption(start: 3, end: 5, text: "Veja este vídeo"),   // o microfone captou o alto-falante
                      Caption(start: 6, end: 8, text: "Agora outra coisa")]
    let system = [Caption(start: 3.1, end: 5.2, text: "veja este video agora"),
                  Caption(start: 6, end: 8, text: "Totalmente diferente")]  // só se sobrepõe no tempo
    let merged = Captions.merged(microphone: microphone, system: system)
    #expect(merged.map(\.text) == ["Bom dia, pessoal.", "veja este video agora", "Agora outra coisa", "Totalmente diferente"])
    #expect(merged.map(\.source) == [.microphone, .system, .microphone, .system])
}

@Test func legendaDoSomDaTelaAusenteNoJsonAntigoFicaNoLugarPadrao() throws {
    let old = try JSONDecoder().decode(Captions.self, from: Data(#"{"spoken":"pt-BR","tracks":{},"position":{"x":0.5,"y":0.9}}"#.utf8))
    #expect(old.systemPosition == nil && old.position != nil)
}

private func falada(_ text: String, from start: Double) -> Caption {
    let words = text.split(separator: " ").enumerated().map { Word(text: String($1), start: start + Double($0), end: start + Double($0) + 0.8) }
    return Caption(start: start, end: start + Double(words.count), text: text, words: words)
}

@Test func palavraCortadaSaiDaLegendaEVoltaSemOCorte() {
    let line = falada("dá pra dá pra fazer", from: 0)  // palavras em 0,1,2,3,4
    #expect(line.kept(in: [range(2, 5)]).text == "dá pra fazer")
    #expect(line.kept(in: [range(2, 5)]).words?.map(\.start) == [2, 3, 4])
    #expect(line.kept(in: [range(0, 5)]) == line)
}

@Test func palavraQueComecaNoTrechoFicaMesmoComOFimNoCorte() {
    let line = Caption(start: 37, end: 39, text: "oi gente", words: [Word(text: "oi", start: 37, end: 37.4),
                                                                   Word(text: "gente", start: 37.02, end: 38.58)])
    #expect(line.kept(in: [range(0, 37.5), range(38, 40)]).text == "oi gente")
}

@Test func fraseTodaNoCorteSaiSoDoQueAparece() {
    let captions = Captions(spoken: "pt-BR", lines: [falada("um dois", from: 0), falada("três", from: 5)])
    let shown = captions.kept(in: [range(4, 10)])
    #expect(shown.tracks["pt-BR"]?.map(\.text) == ["três"])
    #expect(captions.tracks["pt-BR"]?.count == 2)  // o original não muda
}

@Test func fraseSemPalavrasFicaInteira() {
    let manual = Caption(start: 0, end: 1, text: "")
    let translated = Caption(start: 0, end: 2, text: "Hi there")
    var captions = Captions(spoken: "pt-BR", lines: [manual])
    captions.tracks["en"] = [translated]
    let shown = captions.kept(in: [range(5, 6)])
    #expect(shown.tracks["pt-BR"] == [manual] && shown.tracks["en"] == [translated])
    // Palavras que já não formam o texto (editado à mão no JSON): a frase fica inteira.
    let odd = Caption(start: 0, end: 1, text: "outro texto", words: [Word(text: "oi", start: 0, end: 1)])
    #expect(odd.kept(in: [range(5, 6)]) == odd)
}

@Test func karaokeDestacaAPalavraCertaDepoisDoCorte() {
    let line = falada("dá pra dá pra fazer", from: 0).kept(in: [range(2, 5)])  // "dá pra fazer"
    #expect(line.spokenRange(at: 4.1) == NSRange(location: 7, length: 5))
    #expect(line.spokenRange(at: 3.1) == NSRange(location: 3, length: 3))
}

@Test func dublagensSaoListadasPeloIdiomaSemArquivosOcultos() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".foca")
    defer { try? FileManager.default.removeItem(at: folder) }
    let project = Project(folder: folder)
    #expect(project.dubs().isEmpty)  // sem a pasta dubs
    try FileManager.default.createDirectory(at: project.dubsFolder, withIntermediateDirectories: true)
    for name in ["en-US.mp3", "es-ES.m4a", ".DS_Store"] {
        try Data().write(to: project.dubsFolder.appending(path: name))
    }
    #expect(project.dubs().keys.sorted() == ["en-US", "es-ES"])
    #expect(project.dubs()["en-US"]?.lastPathComponent == "en-US.mp3")
}

@Test func arquivoAtrasadoEntraMaisTardeNosTrechosMantidos() {
    let timeline = Timeline(keep: [TimeRange(start: 0, end: 2), TimeRange(start: 5, end: 8)])
    // Sem atraso: o mesmo tempo da gravação.
    #expect(timeline.segments(delay: 0).map(\.file) == [TimeRange(start: 0, end: 2), TimeRange(start: 5, end: 8)])
    // Atrasado 1 s: o primeiro trecho começa vazio e o arquivo entra no segundo 1 do vídeo editado.
    let late = timeline.segments(delay: 1)
    #expect(late.map(\.file) == [TimeRange(start: 0, end: 1), TimeRange(start: 4, end: 7)])
    #expect(late.map(\.at) == [1, 2])
    // Adiantado meio segundo: toca meio segundo à frente da gravação.
    #expect(timeline.segments(delay: -0.5).map(\.file) == [TimeRange(start: 0.5, end: 2.5), TimeRange(start: 5.5, end: 8.5)])
    // Atraso maior que o trecho: ele fica todo vazio.
    #expect(timeline.segments(delay: 3).count == 1)
}

@Test func arquivoAtrasadoNumTrechoAceleradoEntraNoTempoEditadoCerto() {
    let timeline = Timeline(keep: [TimeRange(start: 0, end: 4, speed: 2)])
    let late = timeline.segments(delay: 1)
    #expect(late.map(\.file) == [TimeRange(start: 0, end: 3, speed: 2)])
    #expect(late.map(\.at) == [0.5])
}

@Test func edicoesAntigasSemDublagemContinuamAbrindo() throws {
    let audio = try JSONDecoder().decode(AudioMix.self, from: Data(#"{"systemVolume": 0.5, "microphoneVolume": 0.8}"#.utf8))
    #expect(audio.systemVolume == 0.5 && audio.microphoneVolume == 0.8 && audio.voice == nil && audio.voiceOffset == 0)
}

@Test func estiloGuardaOVisualEAplicaSemMexerNoConteudo() throws {
    var source = Edits(keep: [TimeRange(start: 0, end: 5)], zoom: [])
    source.frame.background = .color("#112233")
    source.frame.aspect = .vertical
    source.cursor.size = 2.5
    source.camera.position = .topLeft
    source.export.fps = 30
    let style = Style(name: "Meu YouTube", from: source)

    var other = Edits(keep: [TimeRange(start: 2, end: 9)], zoom: [ZoomSegment(start: 3, end: 4, x: 0.5, y: 0.5)])
    other.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 3, end: 4, text: "oi")])
    other.shown.remove(.camera)
    other.apply(style, hasCamera: false)
    #expect(other.frame == source.frame && other.cursor == source.cursor && other.export.fps == 30)
    #expect(other.camera.position == .topLeft && !other.shown.contains(.camera))  // o que aparece é do vídeo, não do estilo
    #expect(other.keep == [TimeRange(start: 2, end: 9)] && other.zoom.count == 1)  // o conteúdo fica
    #expect(other.captions?.tracks["pt-BR"]?.first?.text == "oi")

    // A lista vai e volta do disco e diz qual vale para os vídeos novos.
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/styles.json")
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    #expect(StyleBook.load(from: url).newVideoStyle == nil)  // sem arquivo: o padrão do Foca
    try StyleBook.update(at: url) {
        $0.styles.append(style)
        $0.forNewVideos = style.id
    }
    #expect(StyleBook.load(from: url).newVideoStyle == style)
}

@Test func estiloNaoMudaAsFontesDaFaixa() {
    let style = Style(name: "Padrão", from: Edits(keep: [], zoom: []))
    var target = Edits(keep: [], zoom: [])
    target.shown.remove(.screen)  // o Só eu de uma gravação antiga
    target.autoCamera = true
    target.apply(style, hasCamera: true)
    #expect(!target.shown.contains(.screen) && target.autoCamera)
}

@Test func estilosIlegiveisNaoSaoGravadosPorCima() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/styles.json")
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("{quebrado".utf8).write(to: url)
    #expect(throws: FocaError.self) { try StyleBook.update(at: url) { $0.forNewVideos = nil } }
    #expect(try String(contentsOf: url, encoding: .utf8) == "{quebrado")
    #expect(StyleBook.load(from: url) == StyleBook())  // para mostrar, a lista vazia

    // Um estilo escrito à mão só com o nome abre com o resto no padrão.
    let style = try JSONDecoder().decode(Style.self, from: Data(#"{"name":"Meu"}"#.utf8))
    #expect(style.name == "Meu" && style.frame == FrameStyle() && style.captionSize == 1 && style.camera == CameraStyle())
}

// MARK: S5

@Test func tituloEExportadoFicamNoLibraryJsonSemMudarAPasta() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let project = try Project.create(in: library, date: Date(timeIntervalSince1970: 1_800_000_000))
    #expect(project.loadEntry() == LibraryEntry())  // sem arquivo: sem título, nunca exportada

    try Library.rename(project, to: "  Demo do app \n")
    let date = Date(timeIntervalSince1970: 1_800_000_500)
    try Library.markExported(project, at: date)
    #expect(project.loadEntry() == LibraryEntry(title: "Demo do app", exportedAt: date))  // um não apaga o outro
    #expect(FileManager.default.fileExists(atPath: project.folder.path))  // a pasta fica com o mesmo nome

    try Library.rename(project, to: "   ")
    #expect(project.loadEntry() == LibraryEntry(exportedAt: date))  // título vazio volta à data
}

@Test func tituloMostradoVoltaParaADataDaGravacaoQuandoFicaVazio() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let created = Date(timeIntervalSince1970: 1_800_000_000)
    let project = try Project.create(in: library, date: created)
    #expect(project.displayTitle() == project.name)  // sem recording.json ainda: nome da pasta

    try project.save(RecordingInfo(createdAt: created, duration: 10, pixelWidth: 1920, pixelHeight: 1080,
                                   pixelsPerPoint: 2, hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: []))
    let expectedDate = created.formatted(date: .abbreviated, time: .shortened)
    #expect(project.displayTitle() == expectedDate)

    try Library.rename(project, to: "  Meu vídeo ")
    #expect(project.displayTitle() == "Meu vídeo")

    try Library.rename(project, to: " \n ")
    #expect(project.displayTitle() == expectedDate)
}

@Test func libraryJsonComCampoFaltandoAbreEIlegivelNaoEhGravadoPorCima() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let project = try Project.create(in: library, date: Date(timeIntervalSince1970: 1_800_000_000))

    try Data(#"{"title":"Só o título","outro":1}"#.utf8).write(to: project.libraryURL)
    #expect(try project.readEntry() == LibraryEntry(title: "Só o título"))
    try Data(#"{"exportedAt":"2027-01-15T08:00:00Z"}"#.utf8).write(to: project.libraryURL)  // escrito à mão por um agente
    #expect(try project.readEntry() == LibraryEntry(exportedAt: Date(timeIntervalSince1970: 1_800_000_000)))

    try Data("{quebrado".utf8).write(to: project.libraryURL)
    #expect(throws: FocaError.self) { try Library.markExported(project) }
    #expect(throws: FocaError.self) { try Library.rename(project, to: "Novo") }
    #expect(try String(contentsOf: project.libraryURL, encoding: .utf8) == "{quebrado")
    #expect(project.loadEntry() == LibraryEntry())  // para mostrar, sem título
}

// MARK: S3

@Test func legendasAntigasAbremSemPalavrasESemKaraoke() throws {
    let old = #"{"tracks":{"pt-BR":[{"start":0,"end":1,"text":"Oi"}]}}"#
    let captions = try JSONDecoder().decode(Captions.self, from: Data(old.utf8))
    #expect(!captions.karaoke && captions.tracks["pt-BR"]?[0].words == nil)
    var withWords = captions
    withWords.karaoke = true
    withWords.tracks["pt-BR"]?[0].words = [Word(text: "Oi", start: 0, end: 0.4)]
    #expect(try JSONDecoder().decode(Captions.self, from: JSONEncoder().encode(withWords)) == withWords)
}

@Test func palavraFaladaSoDestacaQuandoAsPalavrasBatemComOTexto() {
    var line = Caption(start: 1, end: 2.2, text: "Olá, pessoal",
                       words: [Word(text: "Olá,", start: 1, end: 1.3), Word(text: "pessoal", start: 1.4, end: 1.8)])
    #expect(line.spokenRange(at: 0.9) == nil)                              // antes da primeira palavra
    #expect(line.spokenRange(at: 1.1) == NSRange(location: 0, length: 4))
    #expect(line.spokenRange(at: 1.35) == NSRange(location: 0, length: 4)) // na pausa, fica a última falada
    #expect(line.spokenRange(at: 2.1) == NSRange(location: 5, length: 7))  // depois da última, até a frase sair
    line.text = "Olá pessoal"                                              // corrigido à mão: não bate mais, vira estimativa
    #expect(line.spokenRange(at: 1.5) == NSRange(location: 4, length: 7))
}

@Test func fraseSemPalavrasEstimaOTempoPeloTamanhoDeCadaPalavra() {
    let line = Caption(start: 0, end: 10, text: "um extraordinário fim")  // 2, 14 e 3 letras: começam em 0, 1.05 e 8.42
    #expect(line.spokenRange(at: 0) == NSRange(location: 0, length: 2))
    #expect(line.spokenRange(at: 1.0) == NSRange(location: 0, length: 2))
    #expect(line.spokenRange(at: 1.2) == NSRange(location: 3, length: 14))
    #expect(line.spokenRange(at: 8.0) == NSRange(location: 3, length: 14))  // a palavra longa ocupa mais tempo
    #expect(line.spokenRange(at: 9.9) == NSRange(location: 18, length: 3))
    #expect(Caption(start: 0, end: 1, text: "").spokenRange(at: 0.5) == nil)
}

// MARK: S4

@Test func emendaMaisProximaSoEntreTrechosComDistanciaComSinal() {
    let timeline = Timeline(keep: [range(0, 2), range(5, 6), range(8, 10)])  // emendas no editado: 2 e 3
    #expect(timeline.seams.map(\.at) == [2, 3])
    let before = timeline.seam(near: 1.8)
    #expect(abs(before!.offset + 0.2) < 1e-9 && before!.end == 2 && before!.start == 5)
    let after = timeline.seam(near: 2.9)
    #expect(abs(after!.offset + 0.1) < 1e-9 && after!.end == 6 && after!.start == 8)
    #expect(abs(timeline.seam(near: 9)!.offset - 6) < 1e-9)  // longe: ainda a mais próxima, a pessoa compara
    #expect(Timeline(keep: [range(0, 10)]).seam(near: 0) == nil)  // as pontas do vídeo não são emendas
    #expect(Timeline(keep: [range(0, 2), range(2, 4)]).seams.isEmpty)  // trechos encostados se juntam
}

@Test func emendaDepoisDeTrechoAceleradoCaiNoTempoEditado() {
    let keep = [TimeRange(start: 0, end: 4, speed: 2), range(8, 10)]
    let seams = Timeline(keep: keep).seams
    #expect(seams.map(\.at) == [2] && seams.map(\.speedBefore) == [2] && seams.map(\.speedAfter) == [1])
    let edits = Edits(keep: keep, zoom: [])
    #expect(edits.editedPieces(of: range(1, 9)) == [range(0.5, 3)])
    #expect(edits.editedPieces(of: range(1, 9), joined: false) == [range(0.5, 2), range(2, 3)])
}

@Test func trocaDeVelocidadeSemSaltoNaGravacaoNaoEhEmenda() {
    #expect(Timeline(keep: [range(0, 2), TimeRange(start: 2, end: 4, speed: 2)]).seams.isEmpty)
}

@Test func anelDoCliqueELimpezaDoFundoLemArquivoAntigoEVaoNoEstilo() throws {
    // edits.json sem os campos novos: sem anel e sem transição em nenhum trecho.
    let old = try JSONDecoder().decode(Edits.self, from: Data(#"{"keep":[{"start":0,"end":3},{"start":5,"end":6}],"frame":{"padding":0},"cursor":{"size":2}}"#.utf8))
    #expect(old.frame.spacing.isZero)
    #expect(old.keep.allSatisfy { $0.transition == .none } && !old.cursor.clickEffect)
    #expect(old.frame.blur == FrameStyle().blur)  // campo que falta fica no padrão
    var edits = Edits(keep: [range(0, 3)], zoom: [])
    edits.frame.blur = 4
    edits.cursor.clickEffect = true
    #expect(try JSONDecoder().decode(Edits.self, from: JSONEncoder.foca.encode(edits)) == edits)
    var other = Edits(keep: [range(0, 5)], zoom: [])
    other.apply(Style(name: "Tutorial", from: edits), hasCamera: false)
    #expect(other.cursor.clickEffect && other.frame.blur == 4)
}

@Test func transicaoAntigaDoVideoValeEmTodasAsEmendasEAoGravarSaiDoFrame() throws {
    let json = #"{"keep":[{"start":0,"end":3},{"start":5,"end":6},{"start":9,"end":10}],"frame":{"transition":"dissolve","transitionDuration":0.6}}"#
    let edits = try JSONDecoder().decode(Edits.self, from: Data(json.utf8))
    #expect(edits.keep.map(\.transition) == [.none, .dissolve, .dissolve] && edits.keep.map(\.transitionDuration) == [0.5, 0.6, 0.6])
    #expect(Timeline(keep: edits.keep).seams.map(\.transition) == [.dissolve, .dissolve])
    let saved = String(decoding: try JSONEncoder.foca.encode(edits), as: UTF8.self)
    let frame = try #require((try JSONSerialization.jsonObject(with: Data(saved.utf8)) as? [String: Any])?["frame"] as? [String: Any])
    #expect(frame["transition"] == nil && frame["transitionDuration"] == nil)  // não volta para o frame
    #expect(try JSONDecoder().decode(Edits.self, from: Data(saved.utf8)) == edits)
    // Sem transição antiga (corte seco), nada muda; e o antigo "none" com duração solta também não.
    let none = try JSONDecoder().decode(Edits.self, from: Data(#"{"keep":[{"start":0,"end":3},{"start":5,"end":6}],"frame":{"transition":"none","transitionDuration":0.9}}"#.utf8))
    #expect(none.keep.allSatisfy { $0.transition == .none && $0.transitionDuration == 0.5 })
}

@Test func trechoSemTransicaoNaoGravaOsCamposNovos() throws {
    var edits = Edits(keep: [range(0, 3), range(5, 6)], zoom: [])
    #expect(!String(decoding: try JSONEncoder.foca.encode(edits), as: UTF8.self).contains("ransition"))
    edits.keep[1].transition = .fadeBlack
    edits.keep[1].transitionDuration = 0.7
    let saved = String(decoding: try JSONEncoder.foca.encode(edits), as: UTF8.self)
    #expect(saved.contains("fadeBlack") && saved.contains("0.7"))
    #expect(try JSONDecoder().decode(Edits.self, from: Data(saved.utf8)) == edits)
}

@Test func emendasTrazemATransicaoDoTrechoDeDepois() {
    var keep = [range(0, 2), range(5, 6), range(6, 7), range(9, 10)]  // 5–6 e 6–7 encostam: duas emendas só
    keep[1].transition = .dissolve
    keep[1].transitionDuration = 0.8
    keep[3].transition = .fadeBlack
    let timeline = Timeline(keep: keep)
    #expect(timeline.seams.map(\.transition) == [.dissolve, .fadeBlack])
    #expect(timeline.seams.map(\.duration) == [0.8, 0.5])
    let near = timeline.seam(near: 2.9)  // a emenda do dissolver fica em 2, a do mergulho em 4
    #expect(near?.transition == .dissolve && near?.duration == 0.8)
    #expect(timeline.seam(near: 3.6)?.transition == .fadeBlack)
}

// MARK: Fontes por trecho

@Test func edicoesSemFontesAbremTudoLigadoEFonteDesconhecidaEhIgnorada() throws {
    let old = #"{"keep":[{"start":0,"end":5}]}"#
    #expect(try JSONDecoder().decode(Edits.self, from: Data(old.utf8)).keep.allSatisfy { $0.sources.isEmpty })
    let manual = #"{"keep":[{"start":0,"end":5}],"off":{"camera":[{"start":1,"end":2}],"voz":[{"start":0,"end":1}]}}"#
    let edits = try JSONDecoder().decode(Edits.self, from: Data(manual.utf8))
    #expect(edits.keep.map { $0.sources[.camera] } == [nil, false, nil])
    let saved = String(decoding: try JSONEncoder().encode(edits), as: UTF8.self)
    #expect(saved.contains(#""sources":{"camera":false}"#))  // objeto por nome, fácil de um agente ler e escrever
    #expect(!saved.contains("off"))
}

@Test func trechoSemVelocidadeAbreNormalEVelocidadeSoEhGravadaQuandoMuda() throws {
    func decode(_ json: String) throws -> TimeRange { try JSONDecoder().decode(TimeRange.self, from: Data(json.utf8)) }
    #expect(try decode(#"{"start":0,"end":2}"#).speed == 1)
    #expect(!String(decoding: try JSONEncoder().encode(range(0, 2)), as: UTF8.self).contains("speed"))
    let fast = TimeRange(start: 0, end: 2, speed: 2)
    #expect(try JSONDecoder().decode(TimeRange.self, from: JSONEncoder().encode(fast)) == fast)
    #expect(try decode(#"{"start":0,"end":2,"speed":0}"#).speed == 0.1)
    #expect(try decode(#"{"start":0,"end":2,"speed":-3}"#).speed == 0.1)
    #expect(try decode(#"{"start":0,"end":2,"speed":100}"#).speed == 20)
    #expect(try decode(#"{"start":0,"end":2,"speed":3}"#).speed == 2)  // fora do menu: a mais próxima (empate fica com a menor)
    #expect(try decode(#"{"start":0,"end":2,"speed":7}"#).speed == 8)
}

@Test func removerRuidoComecaLigadoEUsaAVozLimpaSoQuandoElaExiste() throws {
    let old = try JSONDecoder().decode(AudioMix.self, from: Data(#"{"systemVolume":1,"microphoneVolume":0.8}"#.utf8))
    #expect(old.denoise)  // edits.json de antes do Remover ruído: ligado, como numa gravação nova
    let project = Project(folder: FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).foca"))
    try FileManager.default.createDirectory(at: project.folder, withIntermediateDirectories: true)
    #expect(project.microphone(denoised: true) == project.microphoneURL)  // ainda não feita: a voz original
    try Data().write(to: project.cleanMicrophoneURL)
    #expect(project.microphone(denoised: true) == project.cleanMicrophoneURL)
    #expect(project.microphone(denoised: false) == project.microphoneURL)
}

@Test func normalizarAudioLigaNaGravacaoNovaGuardaODesligadoEUsaAVozNormalizadaDaVozEmUso() throws {
    let old = try JSONDecoder().decode(AudioMix.self, from: Data(#"{"systemVolume":1}"#.utf8))
    #expect(!old.normalize && AudioMix().normalize)  // edits.json de antes: desligada, o som não muda; gravação nova: ligada
    var off = AudioMix()
    off.normalize = false
    #expect(try !JSONDecoder().decode(AudioMix.self, from: JSONEncoder().encode(off)).normalize)
    let project = Project(folder: FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).foca"))
    try FileManager.default.createDirectory(at: project.folder, withIntermediateDirectories: true)
    #expect(project.microphone(denoised: false, normalized: true) == project.microphoneURL)  // ainda não feita
    try Data().write(to: project.normalizedURL(of: project.microphoneURL))
    #expect(project.microphone(denoised: false, normalized: true).lastPathComponent == "microphone-normalized.m4a")
    #expect(project.microphone(denoised: false) == project.microphoneURL)
    try Data().write(to: project.cleanMicrophoneURL)  // a limpa sem a normalizada dela: a limpa
    #expect(project.microphone(denoised: true, normalized: true) == project.cleanMicrophoneURL)
    try Data().write(to: project.normalizedURL(of: project.cleanMicrophoneURL))
    #expect(project.microphone(denoised: true, normalized: true).lastPathComponent == "microphone-clean-normalized.m4a")
}

private func click(_ t: Double, _ x: Double, _ y: Double) -> InputEvent {
    InputEvent(t: t, x: x, y: y, kind: .down)
}

@Test func semCliquesNaoHaZoom() {
    #expect(planZoom([InputEvent(t: 1, x: 0.5, y: 0.5, kind: .move)]).isEmpty)
}

@Test func umCliqueViraUmZoomEmVoltaDele() {
    let plan = planZoom([click(5, 0.5, 0.5)])
    #expect(plan == [ZoomSegment(start: 4.4, end: 7.1, x: 0.5, y: 0.5)])
}

@Test func cliquesProximosDividemUmZoom() {
    let plan = planZoom([click(5, 0.30, 0.50), click(6, 0.40, 0.50)])
    #expect(plan.count == 1)
    #expect(abs(plan[0].x - 0.35) < 1e-9)
    #expect(plan[0].end == 8.1)
}

@Test func cliquesDistantesNaTelaDeslizamSemSairDoZoom() {
    let plan = planZoom([click(5, 0.1, 0.1), click(6, 0.9, 0.9)])
    #expect(plan.count == 2)
    #expect(plan[0].end == plan[1].start)
    #expect(plan[1].start >= 5)  // o primeiro clique ainda aparece ampliado
}

@Test func cliquesDistantesNoTempoViramZoomsSeparados() {
    let plan = planZoom([click(5, 0.2, 0.2), click(20, 0.2, 0.2)])
    #expect(plan.count == 2)
    #expect(plan[0].end < plan[1].start)
}

@Test func cliqueForaDaTelaCapturadaEIgnorado() {
    #expect(planZoom([click(5, 1.4, 0.5)]).isEmpty)
}

// MARK: - Caixas de texto e digitação

private func caret(_ t: Double, _ x: Double, _ y: Double) -> InputEvent {
    InputEvent(t: t, x: x, y: y, kind: .caret)
}

private func key(_ t: Double) -> InputEvent {
    InputEvent(t: t, x: 0.9, y: 0.9, kind: .key)  // posição do mouse, que a tecla ignora
}

/// Clique no lado direito de uma caixa de texto cujo texto começa à esquerda, e depois 20 teclas
/// com o caret andando para a direita. Longe da borda, para o zoom ficar na ampliação da faixa.
private func typingSession() -> [InputEvent] {
    var events = [click(5, 0.6, 0.5), caret(5.2, 0.25, 0.5)]
    for i in 0..<20 {
        let t = 6 + 0.2 * Double(i)
        events += [key(t), caret(t + 0.06, 0.25 + 0.02 * Double(i + 1), 0.5)]
    }
    return events
}

@Test func cliqueNaCaixaDeTextoFocaNoTextoENaoNoClique() {
    let plan = planZoom([click(5, 0.6, 0.4), caret(5.2, 0.35, 0.4)], scale: 2)
    #expect(plan.count == 1)
    // O caret fica a 30% da área visível (largura 0,5 no zoom 2x): centro = 0,35 + 0,1.
    #expect(abs(plan[0].x - 0.45) < 1e-9)
    #expect(plan[0].y == 0.4)
}

@Test func caretQueApareceMuitoDepoisNaoContaComoCliqueEmTexto() {
    let plan = planZoom([click(5, 0.6, 0.3), caret(6, 0.2, 0.3)])
    #expect(plan.first?.x == 0.6)
}

@Test func digitarMantemOZoomEACameraAcompanhaOTexto() {
    let plan = planZoom(typingSession(), scale: 2)
    #expect(plan.count == 1)
    #expect(abs(plan[0].end - (6 + 0.2 * 19 + ZoomTuning.hold + ZoomTuning.ramp)) < 1e-9)
    // A câmera só anda quando o caret passa de 80% da área visível (x > 0,5): na 13ª tecla.
    #expect(plan[0].pans.count == 1)
    let pan = plan[0].pans[0]
    #expect(abs(pan.t - 8.4) < 1e-9)
    #expect(abs(pan.x - 0.61) < 1e-9)
    #expect(pan.y == 0.5)
}

@Test func digitarSemCliqueAbreZoomNoTexto() {
    let plan = planZoom([key(5), caret(5.06, 0.5, 0.5)], scale: 2)
    #expect(plan.count == 1)
    #expect(abs(plan[0].x - 0.6) < 1e-9)
}

@Test func caixaDeComandosAbertaPorAtalhoDaZoomDesdeOAtalho() {
    // ⇧⌘P abre a caixa de comandos sem caret legível; Enter e setas escolhem; o caret só aparece no fim.
    var shortcut = key(2.66)
    shortcut.modifiers = "⇧⌘"
    let plan = planZoom([shortcut, key(4.18), key(4.75), key(6.46), caret(6.53, 0.26, 0.12)])
    #expect(plan.count == 1)
    #expect(plan[0].start == 2.66)
    // Atalho solto, longe no tempo, não puxa o começo.
    #expect(planZoom([shortcut, key(6.46), caret(6.53, 0.26, 0.12)])[0].start == 6.46 - ZoomTuning.ramp)
}

@Test func botaoQueAbreDialogoDigitacaoECliqueSeguinteSaoTresZooms() {
    // Run (botão) abre o "Salvar Como"; digita o nome; depois seleciona a saída do script lá embaixo.
    var events = [click(14.55, 0.92, 0.08, role: "AXButton"), caret(15.07, 0.45, 0.39)]
    for t in [17.44, 17.95, 18.13] { events += [key(t), caret(t + 0.06, 0.45, 0.37)] }
    events += [click(20.5, 0.37, 0.7, role: "AXImage"), caret(20.67, 0.23, 0.75)]
    let plan = planZoom(events)
    #expect(plan.count == 3)
    #expect(plan[0].x == 0.92 && plan[0].y == 0.08)             // o botão
    #expect(plan[1].y == 0.37)                                   // o texto do diálogo
    #expect(plan[2].y == 0.75)                                   // a saída
    #expect(plan[0].end == plan[1].start && plan[1].end == plan[2].start)  // encostados: a câmera desliza
}

@Test func atalhosAntesDeUmCliqueNaoPuxamOComecoDoZoom() {
    var copy = key(10), paste = key(12)
    copy.modifiers = "⌘"
    paste.modifiers = "⌘"
    let plan = planZoom([copy, paste, click(14, 0.5, 0.5, role: "AXButton")])
    #expect(plan[0].start == 14 - ZoomTuning.ramp)
}

@Test func cadeiaDeTeclasNaoInvadeOZoomAnterior() {
    var shortcut = key(6)
    shortcut.modifiers = "⇧⌘"
    let plan = planZoom([click(5, 0.5, 0.5, role: "AXButton"), shortcut, key(7), key(9.5), caret(9.55, 0.4, 0.5)])
    #expect(plan.count == 2)
    #expect(plan[1].start >= 5)  // o clique ainda aparece ampliado
    #expect(plan[0].end == plan[1].start)
}

// MARK: ampliação de cada zoom

private func sized(_ event: InputEvent, _ extent: Double) -> InputEvent {
    var event = event
    event.extent = extent
    return event
}

@Test func focoNoMeioSemTamanhoFicaNaAmpliacaoDaFaixa() {
    #expect(zoomFit(at: (0.5, 0.5), track: 1.5) == 1)
    #expect(planZoom([click(5, 0.5, 0.5, role: "AXButton")])[0].scale == 1.5)
}

@Test func semTamanhoDoElementoFicaNaFaixaMesmoPertoDaBorda() {
    #expect(zoomFit(at: (0.92, 0.08), track: 1.5) == 1)  // a caixa de comandos larga, sem tamanho, não pode ser cortada
    #expect(planZoom([click(5, 0.92, 0.08, role: "AXButton")])[0].scale == 1.5)
}

@Test func focoPertoDaBordaAmpliaMaisParaChegarAoMeioAteOTeto() {
    let middle = zoomFit(at: (0.5, 0.5), size: 0.1, track: 1.5)
    let quarter = zoomFit(at: (0.25, 0.5), size: 0.1, track: 1.5)
    let corner = zoomFit(at: (0.92, 0.08), size: 0.1, track: 1.5)
    #expect(middle < quarter && quarter < corner)
    #expect(abs(quarter - 0.5 / 0.25 / 1.5) < 1e-9)  // 2× põe o ponto a 1/4 da borda no meio
    #expect(corner == ZoomTuning.grow)               // o canto pediria 6×: fica no teto
    #expect(zoomFit(at: (0.92, 0.08), card: 0.5, track: 1.5) < ZoomTuning.grow)  // sem cortar o card
}

@Test func botaoPequenoAmpliaMaisQueBotaoLargo() {
    let icon = planZoom([sized(click(5, 0.5, 0.5, role: "AXButton"), 0.012)])[0]
    let wide = planZoom([sized(click(5, 0.5, 0.5, role: "AXButton"), 0.15)])[0]
    #expect(abs(icon.scale - 1.5 * ZoomTuning.grow) < 1e-9)
    #expect(wide.scale == 1.5)
}

@Test func cliqueDuploNumBotaoPequenoMantemAAmpliacao() {
    let icon = sized(click(5, 0.5, 0.5, role: "AXButton"), 0.012)
    let plan = planZoom([icon, sized(click(5.2, 0.5, 0.5, role: "AXButton"), 0.012)])
    #expect(plan.count == 1)
    #expect(plan[0].fit == ZoomTuning.grow)
}

@Test func cardGrandeEmVoltaDoTextoAmpliaMenosParaCaber() {
    let small = planZoom([key(5), sized(caret(5.06, 0.45, 0.5), 0.3)])[0]
    let big = planZoom([key(5), sized(caret(5.06, 0.45, 0.5), 0.8)])[0]
    #expect(small.scale == 1.5)
    #expect(big.scale < 1.5 && big.scale >= ZoomTuning.scales.lowerBound)
}

@Test func faixaMudaOZoomAutomaticoMantendoOQueEleAmpliaAlem() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: planZoom([sized(click(5, 0.9, 0.1, role: "AXButton"), 0.02)]))
    let fit = edits.zoom[0].fit
    #expect(fit > 1)
    edits.setZoomScale(2)
    #expect(abs(edits.zoom[0].scale - 2 * fit) < 1e-9)
}

@Test func ampliacaoAlemDaFaixaVaiENoArquivoEArquivoAntigoAbreSemEla() throws {
    var zoom = ZoomSegment(start: 1, end: 3, x: 0.5, y: 0.5)
    zoom.fit = 1.3
    let back = try JSONDecoder().decode(ZoomSegment.self, from: JSONEncoder().encode(zoom))
    #expect(back.fit == 1.3)
    let old = try JSONDecoder().decode(ZoomSegment.self, from: Data(#"{"start":1,"end":3,"x":0.5,"y":0.5}"#.utf8))
    #expect(old.fit == 1)
}

@Test func teclaSemCaretNaoDaZoom() {
    #expect(planZoom([key(5), key(5.2)]).isEmpty)
}

@Test func caretQueMudaSemTeclaNemCliqueNaoDaZoom() {
    // Rolar a página move o caret na tela sem ninguém digitar.
    #expect(planZoom([caret(5, 0.2, 0.3), caret(5.5, 0.2, 0.1)]).isEmpty)
}

// MARK: zoom em controles

private func click(_ t: Double, _ x: Double, _ y: Double, role: String?, clicks: Int = 1) -> InputEvent {
    InputEvent(t: t, x: x, y: y, kind: .down, role: role, clicks: clicks)
}

@Test func cliqueEmBotaoDaZoomECliqueSoltoNao() {
    #expect(planZoom([click(5, 0.3, 0.7, role: "AXButton")]).count == 1)
    #expect(planZoom([click(5, 0.3, 0.7, role: "AXStaticText")]).isEmpty)
    #expect(planZoom([click(5, 0.3, 0.7, role: "AXWebArea")]).isEmpty)
}

@Test func gravacaoSemPapelDoCliqueContinuaComoAntes() {
    #expect(planZoom([click(5, 0.3, 0.7, role: nil)]) == planZoom([click(5, 0.3, 0.7)]))
}

@Test func cliqueNumaPaginaQueAbreCaretDaZoomNoTexto() {
    // Um campo de texto da web pode vir como área genérica: o caret logo depois mostra que era para escrever.
    let plan = planZoom([click(5, 0.6, 0.5, role: "AXGroup"), caret(5.2, 0.4, 0.5)])
    #expect(plan.count == 1)
    #expect(plan[0].x < 0.6)  // foca no texto, não no ponto clicado
}

@Test func cliqueEmBotaoQueAbreCampoFocaNoBotao() {
    // O botão abre um diálogo com o campo já focado: o caret aparece longe, mas o zoom vai ao botão.
    let plan = planZoom([click(5, 0.92, 0.08, role: "AXButton"), caret(5.5, 0.45, 0.39)])
    #expect(plan.count == 1)
    #expect(plan[0].x == 0.92 && plan[0].y == 0.08)
    // Clique num campo de texto continua focando o texto.
    #expect(planZoom([click(5, 0.6, 0.5, role: "AXTextField"), caret(5.2, 0.4, 0.5)])[0].x < 0.6)
}

@Test func cliqueTriploPedeZoomOndeNaoTemControle() {
    #expect(planZoom([click(5, 0.3, 0.7, role: "AXStaticText", clicks: 3)]).count == 1)
    #expect(planZoom([click(5, 0.3, 0.7, role: "AXStaticText", clicks: 2)]).isEmpty)
}

@Test func cliqueSoltoEntreDoisBotoesNaoMexeNoZoom() {
    let buttons = planZoom([click(5, 0.30, 0.50, role: "AXButton"), click(6, 0.40, 0.50, role: "AXButton")])
    let withLoose = planZoom([click(5, 0.30, 0.50, role: "AXButton"), click(5.5, 0.9, 0.9, role: "AXStaticText"),
                              click(6, 0.40, 0.50, role: "AXButton")])
    #expect(withLoose == buttons)
}

// MARK: zoom no menu de contexto

private func rightClick(_ t: Double, _ x: Double, _ y: Double, menu: InputEvent.Menu?) -> InputEvent {
    var event = click(t, x, y, role: "AXStaticText")
    event.menu = menu
    return event
}

@Test func menuDeContextoDaZoomQueMostraOMenuInteiro() {
    let menu = InputEvent.Menu(x: 0.6, y: 0.65, extent: 0.3)
    let plan = planZoom([rightClick(5, 0.5, 0.5, menu: menu)])
    #expect(plan.count == 1)
    #expect(plan[0].x == menu.x && plan[0].y == menu.y)  // o meio do menu, não o ponto clicado
    #expect(plan[0].pinned)
    #expect(plan[0].scale * menu.extent <= ZoomTuning.cardFit + 1e-9)
    // Menu alto amplia menos para caber; o mesmo clique sem menu (texto solto) não dá zoom.
    let tall = planZoom([rightClick(5, 0.5, 0.5, menu: .init(x: 0.5, y: 0.5, extent: 0.7))])[0]
    #expect(tall.scale < plan[0].scale && tall.scale * 0.7 <= ZoomTuning.cardFit + 1e-9)
    #expect(planZoom([rightClick(5, 0.5, 0.5, menu: nil)]).isEmpty)
}

@Test func cliqueNoItemDoMenuNaoMexeNoZoomDoMenu() {
    let menu = InputEvent.Menu(x: 0.6, y: 0.65, extent: 0.3)
    let plan = planZoom([rightClick(5, 0.5, 0.5, menu: menu), click(6, 0.55, 0.6, role: "AXMenuItem")])
    #expect(plan.count == 2)
    #expect(plan[0].x == menu.x && plan[0].y == menu.y)
    #expect(plan[0].end == plan[1].start)  // a câmera desliza do menu ao item, sem sair do zoom
}

@Test func eventosAntigosSemPapelAbremIguais() throws {
    let old = #"[{"t":1,"x":0.5,"y":0.5,"kind":"down"}]"#
    let events = try JSONDecoder().decode([InputEvent].self, from: Data(old.utf8))
    #expect(events[0].role == nil && events[0].clicks == nil && events[0].menu == nil)
    let saved = String(decoding: try JSONEncoder().encode(events), as: UTF8.self)
    #expect(!saved.contains("role") && !saved.contains("clicks"))  // nada novo no arquivo de quem não tem
}

// MARK: Dados de outra versão e SRT

@Test func clipeAntigoSemIdiomaLeComoMusica() throws {
    let old = try JSONDecoder().decode(MediaClip.self, from: Data(#"{"file":"a.mp3","length":2}"#.utf8))
    #expect(old.language == nil)
    let saved = String(decoding: try JSONEncoder().encode(old), as: UTF8.self)
    #expect(!saved.contains("language"))  // nada novo no arquivo de quem não tem
}

@Test func edicoesComTraducaoEDublagemDeOutraVersaoVoltamIguaisAoGravar() throws {
    let json = #"""
    {"keep":[{"start":0,"end":10}],
     "captions":{"spoken":"pt-BR","language":"en-US","tracks":{"pt-BR":[{"start":1,"end":2,"text":"Olá"}],
                                                              "en-US":[{"start":1,"end":2,"text":"Hello"}]}},
     "audio":{"voice":"en-US","voiceOffset":0.4},
     "sounds":[{"file":"voz-en-US-000.m4a","start":1,"length":2,"language":"en-US"},{"file":"m.mp3","start":0,"length":3}]}
    """#
    let edits = try JSONDecoder().decode(Edits.self, from: Data(json.utf8))
    #expect(edits.audio.voice == "en-US" && edits.audio.voiceOffset == 0.4)
    #expect(edits.captions?.language == "en-US" && edits.captions?.tracks["en-US"]?.first?.text == "Hello")
    #expect(edits.sounds.map(\.language) == ["en-US", nil])
    let saved = try JSONEncoder.foca.encode(edits)
    #expect(try JSONDecoder().decode(Edits.self, from: saved) == edits)
    let root = try #require(try JSONSerialization.jsonObject(with: saved) as? [String: Any])
    let audio = try #require(root["audio"] as? [String: Any])
    let captions = try #require(root["captions"] as? [String: Any])
    let sounds = try #require(root["sounds"] as? [[String: Any]])
    #expect(audio["voice"] as? String == "en-US" && audio["voiceOffset"] as? Double == 0.4)
    #expect(captions["language"] as? String == "en-US" && (captions["tracks"] as? [String: Any])?.keys.sorted() == ["en-US", "pt-BR"])
    #expect(sounds.first?["language"] as? String == "en-US" && sounds.last?["language"] == nil)
}

@Test func srtFormataAsDeixas() {
    let cues = [SRT.Cue(start: 1.5, end: 3.25, text: "Olá\nmundo"), SRT.Cue(start: 3661.001, end: 3662, text: "Fim")]
    #expect(SRT.format(cues).hasPrefix("1\n00:00:01,500 --> 00:00:03,250\nOlá\nmundo\n\n2\n01:01:01,001 --> 01:01:02,000\nFim\n"))
}

@Test func srtExportaNoTempoEditadoComCorteETrechoDuplicado() {
    var edits = Edits(keep: [range(0, 4), range(10, 12), range(10, 12)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [
        Caption(start: 1, end: 2, text: "antes"), Caption(start: 5, end: 6, text: "cortada"), Caption(start: 10.5, end: 11.5, text: "repete"),
    ])
    #expect(edits.srtCues(language: "pt-BR") == [
        SRT.Cue(start: 1, end: 2, text: "antes"), SRT.Cue(start: 4.5, end: 5.5, text: "repete"), SRT.Cue(start: 6.5, end: 7.5, text: "repete"),
    ])
    #expect(edits.srtCues(language: "en-US").isEmpty)
}

// MARK: Faixa da gravação: faixa, câmera automática e trecho

private func edits(_ keep: [TimeRange]) -> Edits { Edits(keep: keep, zoom: []) }

@Test func trechoGanhaDaFaixa() {
    var e = edits([range(0, 5), range(5, 10)])
    e.keep[1].sources[.camera] = true
    e.shown.remove(.camera)
    #expect(!e.isOn(.camera, atEdited: 2, hasCamera: true))
    #expect(e.isOn(.camera, atEdited: 7, hasCamera: true))
}

@Test func cameraAutomaticaSoComTelaECameraNaFaixaEOTrechoGanhaDela() {
    var e = edits([range(0, 2), range(2, 8), range(8, 12), range(12, 18), range(18, 20)])
    e.autoCamera = true
    (e.keep[1].still, e.keep[3].still) = (true, true)  // a tela parada de 2 a 8 s e de 12 a 18 s
    #expect(!e.isOn(.screen, atEdited: 5, hasCamera: true))
    #expect(e.isOn(.camera, atEdited: 5, hasCamera: true))
    #expect(e.isOn(.screen, atEdited: 1, hasCamera: true))
    e.keep[3].sources[.screen] = true
    #expect(e.isOn(.screen, atEdited: 15, hasCamera: true))
    e.shown.remove(.camera)  // a faixa sem câmera: a tela parada não traz a câmera
    #expect(e.isOn(.screen, atEdited: 5, hasCamera: true))
    #expect(!e.isOn(.camera, atEdited: 5, hasCamera: true))
}

@Test func trechoSemAMarcaDeTelaParadaNaoAGravaEArquivoAntigoAbre() throws {
    let plain = try JSONEncoder().encode(range(0, 10))
    #expect(!String(decoding: plain, as: UTF8.self).contains("still"))
    #expect(try !JSONDecoder().decode(TimeRange.self, from: plain).still)  // edits.json de antes do campo
    var marked = range(0, 10)
    marked.still = true
    #expect(try JSONDecoder().decode(TimeRange.self, from: JSONEncoder().encode(marked)) == marked)
}

@Test func telaECameraNuncaSomemJuntas() {
    var e = edits([range(0, 10)])
    e.keep[0].sources = [.screen: false, .camera: false]
    #expect(e.isOn(.screen, atEdited: 5, hasCamera: true))
    #expect(!e.isOn(.camera, atEdited: 5, hasCamera: false))
    #expect(e.isOn(.screen, atEdited: 5, hasCamera: false))
}

@Test func pedacosDesligadosSeguemTrechosECameraAutomatica() {
    var e = edits([range(0, 30), range(40, 70)])
    e.autoCamera = true
    e.keep[1].sources[.microphone] = false
    #expect(e.offPieces(.microphone, hasCamera: true) == [range(30, 60)])
    var long = e, short = e
    long.markStill([range(2, 22)])
    #expect(long.offPieces(.screen, hasCamera: true) == [range(2, 22)])
    short.markStill([range(2, 10)])  // curto demais: a câmera piscaria
    #expect(short.offPieces(.screen, hasCamera: true).isEmpty && short.keep == e.keep)
}

@Test func desligarNoTrechoLigaAOutraImagemENaoMexeNaFaixa() {
    var e = edits([range(0, 10)])
    e.setSource(.camera, false, clip: 0, hasCamera: true)
    #expect(e.keep[0].sources == [.camera: false, .screen: true])
    #expect(e.shown == Set(Edits.Source.allCases))
    e.setSource(.screen, false, hasCamera: true)
    #expect(!e.shown.contains(.screen) && e.shown.contains(.camera))
    #expect(e.keep[0].sources[.screen] == true)  // a escolha do trecho fica
    e.setSource(.camera, false, hasCamera: true)
    #expect(!e.shown.contains(.camera) && e.shown.contains(.screen))
}

@Test func ligarNumIntervaloDivideOsTrechosNasBordas() {
    var e = edits([range(0, 10)])
    e.keep[0].speed = 2
    e.setSource(.system, false, in: range(3, 6), hasCamera: true)
    #expect(e.keep.map { [$0.start, $0.end] } == [[0, 3], [3, 6], [6, 10]])
    #expect(e.keep.map { $0.sources[.system] } == [nil, false, nil])
    #expect(e.keep.allSatisfy { $0.speed == 2 })
}

@Test func edicoesAntigasViramEscolhaDosTrechos() throws {
    let json = """
    {"keep":[{"start":0,"end":10},{"start":20,"end":30,"transition":"dissolve"}],
     "zoom":[{"start":1,"end":2,"x":0.5,"y":0.5,"scale":2},{"start":3,"end":4,"x":0.5,"y":0.5,"scale":3}],
     "off":{"screen":[[2,5]],"microphone":[[0,30]]},"videos":[{"file":"a.mov","start":0,"length":2}]}
    """.replacingOccurrences(of: "[[2,5]]", with: "[{\"start\":2,\"end\":5}]")
        .replacingOccurrences(of: "[[0,30]]", with: "[{\"start\":0,\"end\":30}]")
    let e = try JSONDecoder().decode(Edits.self, from: Data(json.utf8))
    #expect(!e.autoCamera)
    #expect(e.keep.map { [$0.start, $0.end] } == [[0, 2], [2, 5], [5, 10], [20, 30]])
    #expect(e.keep.map { $0.sources[.screen] } == [nil, false, nil, nil])
    #expect(e.keep.allSatisfy { $0.sources[.microphone] == false })
    #expect(e.keep.map(\.transition) == [.none, .none, .none, .dissolve])
    #expect(e.zoomScale == ZoomTuning.legacyScale)
    #expect(e.zoom.map(\.ownScale) == [false, true])
}

@Test func ampliacaoDaFaixaNaoMudaOZoomAjustadoAMao() {
    var e = edits([range(0, 10)])
    e.zoom = [ZoomSegment(start: 1, end: 2, x: 0.5, y: 0.5, scale: 1.5), ZoomSegment(start: 3, end: 4, x: 0.5, y: 0.5, scale: 1.5)]
    e.setZoomScale(3, zoom: 1)
    e.setZoomScale(2)
    #expect(e.zoom.map(\.scale) == [2, 3])
    #expect(e.zoomScale == 2)
}

@Test func fontesDoTrechoGravamSoQuandoHa() throws {
    var clip = range(0, 1)
    #expect(!String(decoding: try JSONEncoder().encode(clip), as: UTF8.self).contains("sources"))
    clip.sources[.camera] = false
    let back = try JSONDecoder().decode(TimeRange.self, from: JSONEncoder().encode(clip))
    #expect(back.sources == [.camera: false])
}

@Test func forcarAFaixaApagaAsEscolhasDosTrechosSoNaquelaFonte() {
    var e = edits([range(0, 5), range(5, 10)])
    e.keep[0].sources = [.camera: true, .microphone: false]
    e.keep[1].sources = [.camera: true]
    e.setSource(.camera, false, hasCamera: true)
    #expect(e.exceptions(.camera, hasCamera: true) == 2)
    e.applyTrack(.camera)
    #expect(e.exceptions(.camera, hasCamera: true) == 0)
    #expect(e.keep[0].sources == [.microphone: false])
    #expect(!e.isOn(.camera, atEdited: 7, hasCamera: true))
}

@Test func velocidadeDaFaixaNaoMudaOTrechoAjustadoAMao() {
    var e = edits([range(0, 10), range(10, 20)])
    e.setSpeed(1, 4)
    e.setSpeed(2)
    #expect(e.keep.map(\.speed) == [2, 4])
    #expect(e.speedExceptions == 1)
    e.applySpeed()
    #expect(e.keep.map(\.speed) == [2, 2])
    #expect(e.speedExceptions == 0)
    #expect(Timeline(keep: e.keep).duration == 10)
}

@Test func velocidadeAntigaDoTrechoViraEscolhaDele() throws {
    let old = try JSONDecoder().decode(Edits.self, from: Data(#"{"keep":[{"start":0,"end":5,"speed":2},{"start":5,"end":9}]}"#.utf8))
    #expect(old.speed == 1)
    #expect(old.keep.map(\.ownSpeed) == [true, false])
    var e = edits([range(0, 10)])
    e.setSpeed(2)
    let back = try JSONDecoder().decode(Edits.self, from: JSONEncoder().encode(e))
    #expect(back.speed == 2)
    #expect(back.keep.map(\.ownSpeed) == [false])  // segue a faixa, mesmo com velocidade diferente de 1
}

@Test func cortarMantemAVelocidadePropria() {
    var e = edits([range(0, 10)])
    e.setSpeed(0, 2)
    e.split(atEdited: 2)
    _ = e.keepParts { _, r in [r] }
    #expect(e.keep.allSatisfy { $0.ownSpeed && $0.speed == 2 })
}

@Test func seguirAFaixaDevolveFontesEVelocidade() {
    var e = edits([range(0, 10)])
    e.setSpeed(2)
    e.setSpeed(0, 4)
    e.keep[0].sources[.camera] = false
    e.followTrack(clip: 0)
    #expect(!e.keep[0].hasOwnChoices)
    #expect(e.keep[0].speed == 2)
}

@Test func selecionarTextoArrastandoDaZoomAteSoltar() {
    let down = click(5, 0.2, 0.4, role: "AXStaticText")
    let up = InputEvent(t: 8, x: 0.4, y: 0.42, kind: .up)
    let plan = planZoom([down, up])
    #expect(plan.count == 1)
    #expect(abs(plan[0].x - 0.3) < 1e-9 && abs(plan[0].y - 0.41) < 1e-9)  // o meio da seleção
    #expect(plan[0].end == 8 + ZoomTuning.hold + ZoomTuning.ramp)  // fica até soltar
    // Clicar num texto e soltar no mesmo lugar continua sem zoom; arrastar fora de texto (janela) também.
    #expect(planZoom([down, InputEvent(t: 5.1, x: 0.2, y: 0.4, kind: .up)]).isEmpty)
    #expect(planZoom([click(5, 0.2, 0.4, role: "AXWindow"), up]).isEmpty)
    // Num título de página o navegador devolve o título, e não o texto dentro dele.
    #expect(planZoom([click(5, 0.2, 0.4, role: "AXHeading"), up]).count == 1)
}

@Test func acompanharORostoTemTresNiveisNosDoisCamposDeAntes() {
    var camera = CameraStyle()
    #expect(camera.faceFollow == .gentle)  // o padrão
    camera.faceFollow = .locked
    #expect(camera.followFace && camera.centersFace)
    camera.faceFollow = .off
    #expect(!camera.followFace && !camera.centersFace && camera.faceFollow == .off)
    camera.faceFollow = .gentle
    #expect(camera.followFace && !camera.centersFace)
}

@Test func cameraDeAntesAbreNoPadraoComOCantoEOFormatoMaisPerto() throws {
    // Os quatro cantos viram os da grade; o retângulo arredondado (desenhado num quadrado) vira o quadrado arredondado.
    for corner in ["topLeft", "topRight", "bottomLeft", "bottomRight"] {
        let camera = try JSONDecoder().decode(CameraStyle.self, from: Data(#"{"corner":"\#(corner)","shape":"roundedRect"}"#.utf8))
        #expect(camera.position.rawValue == corner && camera.shape == .square)
    }
    // O contorno da aura saiu: "cameraAndAura" e o "aura" de antes dele abrem como o Padrão, sem perder o resto.
    for show in ["camera", "cameraAndAura", "aura"] {
        let camera = try JSONDecoder().decode(CameraStyle.self, from: Data(#"{"show":"\#(show)","mirror":false,"size":0.3}"#.utf8))
        #expect(camera.look == .standard && !camera.mirror && camera.size == 0.3 && camera.crop.isZero)
    }
    // Valor desconhecido fica no padrão, e o recorte fica nos limites: sempre sobram 10% da imagem.
    let odd = try JSONDecoder().decode(CameraStyle.self, from: Data(#"{"look":"hologram","position":"x","crop":{"left":0.9,"right":-1}}"#.utf8))
    #expect(odd.look == .standard && odd.position == .bottomRight && odd.crop == Sides(left: CameraStyle.maxCrop))
    // O que se grava volta igual.
    var camera = CameraStyle()
    (camera.look, camera.position, camera.shape, camera.crop) = (.soft, .middleCenter, .wide, Sides(top: 0.1, left: 0.2))
    #expect(try JSONDecoder().decode(CameraStyle.self, from: JSONEncoder().encode(camera)) == camera)
}

private func info(camera: Bool, microphone: Bool, kind: RecordingInfo.Kind? = nil) -> RecordingInfo {
    RecordingInfo(createdAt: .now, duration: 10, pixelWidth: 1600, pixelHeight: 1000, pixelsPerPoint: 2,
                  hasSystemAudio: false, hasMicrophone: microphone, hasCamera: camera, cursors: [], kind: kind)
}

@Test func aparenciaQueValeDependeDoQueFoiGravado() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: [])
    for look in CameraStyle.Look.allCases {
        edits.camera.look = look
        #expect(edits.presenter(info(camera: true, microphone: true)) == look)
        #expect(edits.presenter(info(camera: true, microphone: true, kind: .camera)) == .standard)  // só a câmera: ela é o vídeo
        // Sem câmera, só o orbe ou nada; Padrão e Desfoque viram o orbe, o que toda gravação sem câmera tinha.
        #expect(edits.presenter(info(camera: false, microphone: true)) == (look == .hidden ? .hidden : .orb))
        #expect(edits.presenter(info(camera: false, microphone: false)) == .hidden)  // sem voz, não há o que pulsar
    }
    edits.camera.look = .orb
    #expect(edits.presenter(info(camera: true, microphone: false)) == .hidden)
}

@Test func gravacaoSemCameraComecaComOOrbeMesmoComEstiloSalvo() {
    let recording = info(camera: false, microphone: true)
    var edits = Edits.initial(info: recording, events: [])
    #expect(edits.presenter(recording) == .orb)
    // Um estilo feito numa gravação com câmera (Padrão) não tira o orbe de uma sem câmera; um com Ocultar tira.
    var style = Style(name: "Meu", from: Edits(keep: [], zoom: []))
    edits.apply(style, hasCamera: false)
    #expect(edits.presenter(recording) == .orb)
    style.camera.look = .hidden
    edits.apply(style, hasCamera: false)
    #expect(edits.presenter(recording) == .hidden)
}

@Test func ondaDoSomSegueOVolumeEOLigaDesligaDeCadaTrecho() {
    var edits = Edits(keep: [TimeRange(start: 0, end: 2), TimeRange(start: 2, end: 4), TimeRange(start: 4, end: 6)], zoom: [])
    edits.audio.systemVolume = 0.5
    edits.setVolume(.system, 0.2, clip: 1)
    edits.keep[2].sources[.system] = false
    #expect(edits.audible(.system, clip: 0, hasCamera: false) == 0.5)
    #expect(edits.audible(.system, clip: 1, hasCamera: false) == 0.2)
    #expect(edits.audible(.system, clip: 2, hasCamera: false) == 0)
    edits.shown.remove(.system)  // desligado no vídeo todo; o trecho que ligou à mão continua
    edits.keep[0].sources[.system] = true
    #expect(edits.audible(.system, clip: 0, hasCamera: false) == 0.5 && edits.audible(.system, clip: 1, hasCamera: false) == 0)
    #expect(edits.audible(.system, clip: 9, hasCamera: false) == 0)
}

@Test func volumeDoTrechoSalvaSoQuandoDiferenteDaFaixa() throws {
    var edits = Edits(keep: [TimeRange(start: 0, end: 2), TimeRange(start: 2, end: 4)], zoom: [])
    edits.audio.systemVolume = 0.8
    edits.setVolume(.system, 0.4, clip: 0)
    edits.setVolume(.system, 0.8, clip: 1)  // igual ao da faixa: segue a faixa
    #expect(edits.keep[0].volumes == [.system: 0.4] && edits.keep[1].volumes.isEmpty && edits.volumeExceptions(.system) == 1)
    let back = try JSONDecoder().decode(Edits.self, from: JSONEncoder().encode(edits))
    #expect(back.volume(.system, clip: 0) == 0.4 && back.volume(.system, clip: 1) == 0.8)
    edits.applyTrackVolume(.system)
    #expect(edits.volumeExceptions(.system) == 0)
    // Arquivo antigo, sem `volumes`, abre seguindo a faixa.
    let old = try JSONDecoder().decode(TimeRange.self, from: Data(#"{"start":0,"end":1}"#.utf8))
    #expect(old.volumes.isEmpty)
}

@Test func trechoDoInstantePorBuscaBinariaIgualAoDeAntes() {
    // Trechos encostados e com velocidades diferentes: os começos crescem, e a busca binária acha o mesmo trecho.
    let keep = (0..<40).map { i in TimeRange(start: Double(i) * 3, end: Double(i) * 3 + 2, speed: [0.5, 1, 2][i % 3]) }
    let edits = Edits(keep: keep, zoom: [])
    let starts = edits.clipEditedStarts
    for t in stride(from: -1.0, through: Timeline(keep: keep).duration + 1, by: 0.37) {
        #expect(edits.clipIndex(atEdited: t) == keep.indices.last { starts[$0] <= t })
    }
    for i in keep.indices { #expect(edits.clipIndex(atEdited: starts[i]) == i) }  // bem no começo de cada trecho
    #expect(Edits.clipIndex(atEdited: 5, starts: []) == nil)
}

@Test func fonteMaisAltaDaFraseVenceMicrofoneOuSomDaTela() {
    let loud: [Float] = [0.5, 0.5, 0.5, 0.5], quiet: [Float] = [0.01, 0.01, 0.01, 0.01]
    #expect(Caption.louder(start: 0, end: 0.2, microphone: loud, system: quiet, window: 0.05) == .microphone)
    #expect(Caption.louder(start: 0, end: 0.2, microphone: quiet, system: loud, window: 0.05) == .system)
    #expect(Caption.louder(start: 0, end: 0.2, microphone: loud, system: [], window: 0.05) == .microphone)  // sem som da tela
    #expect(Caption.louder(start: 0, end: 0.2, microphone: [], system: loud, window: 0.05) == .system)     // sem microfone
    #expect(Caption.louder(start: 5, end: 6, microphone: quiet, system: loud, window: 0.05) == .microphone)  // além do fim do som da tela
}

@Test func fonteDaFraseLeArquivoAntigoEGuardaOQueFoiMarcado() throws {
    let old = try JSONDecoder().decode(Caption.self, from: Data(#"{"start":0,"end":1,"text":"oi"}"#.utf8))
    #expect(old.source == nil)
    let marked = try JSONDecoder().decode(Caption.self, from: Data(#"{"start":0,"end":1,"text":"oi","source":"system"}"#.utf8))
    #expect(marked.source == .system)
    #expect(try JSONDecoder().decode(Caption.self, from: JSONEncoder().encode(marked)) == marked)
}

@Test func fraseCortadaPeloMeioGuardaAFonte() {
    var line = falada("um dois três", from: 0)
    line.source = .system
    #expect(line.kept(in: [range(1, 3)]).source == .system)
}

@Test func camerasSemOTamanhoDoSoloAbremNoMaximo() throws {
    let json: [String: Any] = ["keep": [], "zoom": [], "camera": ["show": "camera", "mirror": false]]
    let camera = try JSONDecoder().decode(Edits.self, from: JSONSerialization.data(withJSONObject: json)).camera
    #expect(camera.soloSize == 1 && !camera.mirror)
    var edits = Edits(keep: [range(0, 3)], zoom: [])
    edits.camera.soloSize = 0.4
    #expect(try JSONDecoder().decode(Edits.self, from: JSONEncoder.foca.encode(edits)).camera.soloSize == 0.4)
}

@Test func gravacaoSoDaCameraEscondeATelaEAbreSemCameraAutomatica() throws {
    var info = RecordingInfo(createdAt: .now, duration: 8, pixelWidth: 1280, pixelHeight: 720, pixelsPerPoint: 1,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: true, cursors: [], kind: .camera)
    let edits = Edits.initial(info: info, events: [])
    #expect(!edits.shown.contains(.screen) && edits.shown.contains(.camera) && !edits.autoCamera && edits.frame.spacing.isZero && edits.camera.look == .standard)
    #expect(try JSONDecoder().decode(RecordingInfo.self, from: JSONEncoder().encode(info)).kind == .camera)
    // Com tela e câmera, a câmera automática segue ligada e a tela aparece.
    info.kind = .screen
    #expect(Edits.initial(info: info, events: []).autoCamera && Edits.initial(info: info, events: []).shown == Set(Edits.Source.allCases))
}

@Test func trocarDePastaLevaAsGravacoesEOEstilo() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let old = root.appending(path: "antiga"), new = root.appending(path: "nova")
    for name in ["a.foca", "b.foca"] { try FileManager.default.createDirectory(at: old.appending(path: name), withIntermediateDirectories: true) }
    try Data("{}".utf8).write(to: old.appending(path: "styles.json"))
    try Data().write(to: old.appending(path: "outro.txt"))  // o que não é da biblioteca fica

    try Library.move(from: old, to: new)
    #expect(Set(try FileManager.default.contentsOfDirectory(atPath: new.path)) == ["a.foca", "b.foca", "styles.json"])
    #expect(try FileManager.default.contentsOfDirectory(atPath: old.path) == ["outro.txt"])
}

@Test func trocarDePastaQueFalhaDevolveOQueJaFoiMovido() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let old = root.appending(path: "antiga"), new = root.appending(path: "nova")
    for name in ["a.foca", "b.foca"] { try FileManager.default.createDirectory(at: old.appending(path: name), withIntermediateDirectories: true) }
    try FileManager.default.createDirectory(at: new.appending(path: "b.foca"), withIntermediateDirectories: true)  // já existe lá

    #expect(throws: FocaError.self) { try Library.move(from: old, to: new) }
    #expect(Set(try FileManager.default.contentsOfDirectory(atPath: old.path)) == ["a.foca", "b.foca"])
    #expect(try FileManager.default.contentsOfDirectory(atPath: new.path) == ["b.foca"])
}

// MARK: - Teclas na tela

@Test func edicoesSemTeclasAbremComOPadraoEUmEstiloEscritoAMaoNaoDerrubaOArquivo() throws {
    func keystrokes(_ json: String) throws -> KeystrokeStyle {
        try JSONDecoder().decode(Edits.self, from: Data(#"{"keep":[{"start":0,"end":3}],"keystrokes":\#(json)}"#.utf8)).keystrokes
    }
    let old = try JSONDecoder().decode(Edits.self, from: Data(#"{"keep":[{"start":0,"end":3}],"cursor":{"size":2}}"#.utf8))
    #expect(old.keystrokes == KeystrokeStyle())
    let style = old.keystrokes
    #expect(!style.visible && style.size == 1 && style.position == .bottomLeft)  // o padrão: desligadas, embaixo à esquerda, a 25% da margem
    #expect(style.lineBreakDelay == 1 && style.linger == 1.5 && style.fadeDuration == 0.3 && !style.showClicks)
    #expect(style.bezelColor == "#000000BF" && style.textColor == "#FFFFFFFF" && style.edgeDistance == 0.25)
    // Um `keystrokes` salvo antes do padrão novo, sem o lugar ou a margem, fica onde estava.
    let before = try keystrokes(#"{"visible":true}"#)
    #expect(before.position == .bottomCenter && before.edgeDistance == 1)
    let closer = try keystrokes(#"{"edgeDistance":0.3}"#), pinned = try keystrokes(#"{"edgeDistance":-4}"#)
    #expect(closer.edgeDistance == 0.3)
    #expect(pinned.edgeDistance == 0)

    // Parte dos campos, valores fora da faixa e uma posição que não existe: o resto vale, o que não presta vira padrão.
    let edited = try keystrokes(#"{"visible":true,"position":"neon","size":9,"linger":99,"fadeDuration":-1,"lineBreakDelay":0,"showClicks":true}"#)
    #expect(edited.position == .bottomCenter && edited.size == 2 && edited.visible)
    #expect(edited.linger == 5 && edited.fadeDuration == 0 && edited.lineBreakDelay == 0.2 && edited.showClicks)

    // O arquivo de antes das cores livres: `theme` vira as cores; o campo novo ganha do antigo.
    let light = try keystrokes(#"{"theme":"light"}"#), dark = try keystrokes(#"{"theme":"neon"}"#)
    #expect(light.bezelColor == "#FFFFFFE6" && light.textColor == "#000000FF" && dark.bezelColor == "#000000BF")
    let own = try keystrokes(##"{"theme":"light","bezelColor":"#112233CC"}"##)
    #expect(own.bezelColor == "#112233CC" && own.textColor == "#000000FF")

    var edits = Edits(keep: [range(0, 3)], zoom: [])
    edits.keystrokes = KeystrokeStyle(lineBreakDelay: 2, bezelColor: "#FFFFFFE6", showClicks: true)
    let data = try JSONEncoder.foca.encode(edits)
    #expect(try JSONDecoder().decode(Edits.self, from: data) == edits)
    let text = String(decoding: data, as: UTF8.self)
    #expect(!text.contains("onlyShortcuts") && !text.contains("theme") && !text.contains("display"))  // não se grava mais o que saiu
    var other = Edits(keep: [range(0, 5)], zoom: [])
    other.apply(Style(name: "Tutorial", from: edits), hasCamera: false)
    #expect(other.keystrokes == edits.keystrokes)
}

/// Os modos de antes da regra só ("Mostrar" e "Aplicar modificadores", e o `onlyShortcuts` de antes deles) se ignoram: o
/// edits.json e o estilo salvo com eles abrem iguais, com o resto do que a pessoa escolheu.
@Test func edicoesEEstilosAntigosComDisplayEApplyModifiersContinuamAbrindo() throws {
    let json = #"{"keep":[{"start":0,"end":3}],"keystrokes":{"display":"allKeys","applyModifiers":false,"onlyShortcuts":false,"size":1.5,"position":"topLeft"}}"#
    let edits = try JSONDecoder().decode(Edits.self, from: Data(json.utf8))
    #expect(edits.keep == [range(0, 3)])
    // Salvos antes do padrão novo (embaixo à esquerda, 25%): o que falta fica onde estava, embaixo no centro e a 100%.
    #expect(edits.keystrokes == KeystrokeStyle(size: 1.5, position: .topLeft, edgeDistance: 1))
    let saved = try JSONDecoder().decode(Style.self, from: Data(#"{"name":"Tutorial","keystrokes":{"display":"modifiedKeys","applyModifiers":true,"linger":3}}"#.utf8))
    #expect(saved.name == "Tutorial" && saved.keystrokes == KeystrokeStyle(position: .bottomCenter, linger: 3, edgeDistance: 1))
}

@Test func atalhoNaoAbreZoomDeDigitacaoEEventoAntigoSemTeclaContinuaDigitacao() {
    var shortcut = key(5)
    shortcut.keyLabel = "K"
    shortcut.modifiers = "⌘"
    #expect(!shortcut.isTyping && key(5).isTyping)
    #expect(planZoom([shortcut, caret(5.06, 0.5, 0.5)], scale: 2).isEmpty)
    var capital = key(5)  // ⇧ com letra é texto
    capital.keyLabel = "A"
    capital.modifiers = "⇧"
    #expect(capital.isTyping && planZoom([capital, caret(5.06, 0.5, 0.5)], scale: 2).count == 1)
}

@Test func rotuloDaTeclaSegueOMacOSEAtalhoEEspecialAparecemMasOTextoNao() {
    #expect(KeyLabel.modifiers(control: true, option: true, shift: true, command: true) == "⌃⌥⇧⌘")
    #expect(KeyLabel.label(keyCode: 40, characters: "k", modifiers: "⌘") == "K")      // com ⌘, ⌃ ou ⌥ a letra vem maiúscula
    #expect(KeyLabel.label(keyCode: 0, characters: "a", modifiers: "") == "a")         // texto: como foi digitado
    #expect(KeyLabel.label(keyCode: 0, characters: "A", modifiers: "⇧") == "A")
    #expect(KeyLabel.label(keyCode: 36, characters: "\r", modifiers: "") == "↩")
    #expect(KeyLabel.label(keyCode: 96, characters: "\u{F708}", modifiers: "") == "F5")
    #expect(KeyLabel.label(keyCode: 200, characters: "\u{F709}", modifiers: "") == nil)  // tecla de função sem nome: nada a mostrar
    // A regra das teclas na tela: (tecla, modificadores, dentro de um campo de texto) → aparece.
    let rule: [(String, String, Bool, Bool)] = [
        ("K", "⌘", true, true), ("A", "⇧⌘", true, true), ("C", "⌃⇧", true, true),           // atalho: sempre
        ("↩", "", true, true), ("⎋", "", true, true), ("⌫", "", true, true), ("⇥", "", true, true), ("⌦", "", true, true),
        ("←", "⇧", true, true), ("⇞", "", true, true), ("F5", "", true, true), (KeyLabel.space, "", true, true),  // especial e Espaço: sempre
        ("C", "⇧", true, false), ("a", "", true, false), ("é", "⌥", true, false), ("E", "⌥⇧", true, false),  // no campo: texto
        ("k", "", false, true), ("K", "⇧", false, true), ("/", "", false, true), ("E", "⌥", false, true),  // fora dele: atalho do app
    ]
    for (label, modifiers, inText, shows) in rule {
        #expect(KeyLabel.isShortcut(label, modifiers: modifiers, inText: inText) == shows, "\(modifiers)\(label) no texto: \(inText)")
    }
}

// MARK: - Cena

@Test func edicaoAntigaDaMolduraAbreComOMesmoVisual() throws {
    // padding, cornerRadius, shadow e backgroundBlur de antes da Cena: viram as escalas novas, sem mudar o que se vê.
    let json = #"{"keep":[{"start":0,"end":3}],"frame":{"padding":0.1,"cornerRadius":0.03,"shadow":0.6,"backgroundBlur":0.5,"aspect":"wide"}}"#
    let frame = try JSONDecoder().decode(Edits.self, from: Data(json.utf8)).frame
    // A margem era 10% do lado menor (108 px a 1080): cada lado é 20% da sua dimensão, então 108/384 e 108/216.
    #expect(abs(frame.spacing.left - 0.28125) < 1e-9 && abs(frame.spacing.right - 0.28125) < 1e-9)
    #expect(abs(frame.spacing.top - 0.5) < 1e-9 && abs(frame.spacing.bottom - 0.5) < 1e-9)
    #expect(!frame.spacingLinked)  // os quatro lados não são iguais: o painel mostra os quatro sliders
    #expect(frame.radius == 0.03 && frame.shadowStrength == 0.6)
    // O desfoque: 0,5 · 4% do lado menor (1080) = 21,6 px; num quadro de 1920 de largura, 7,2 em 640.
    #expect(abs(frame.blur - 7.2) < 1e-9)
    // Quadrado: os quatro lados iguais, vinculados.
    let square = try JSONDecoder().decode(FrameStyle.self, from: Data(#"{"padding":0.1,"aspect":"square"}"#.utf8))
    #expect(square.spacing == Sides(all: 0.5) && square.spacingLinked)
    // As chaves de antes não voltam a ser gravadas, e o que se grava é lido igual.
    let saved = try JSONEncoder.foca.encode(frame)
    let text = try #require(String(data: saved, encoding: .utf8))
    #expect(!text.contains("\"padding\"") && !text.contains("\"cornerRadius\"") && !text.contains("\"backgroundBlur\""))
    #expect(try JSONDecoder().decode(FrameStyle.self, from: saved) == frame)
    // Sem nenhuma chave de moldura: os padrões da Cena (a janela, 25%), e o 9:16 de antes dos layouts (Dividido preenchendo).
    let empty = try JSONDecoder().decode(FrameStyle.self, from: Data("{}".utf8))
    var before = FrameStyle()
    (before.verticalLayout, before.fillsScreen) = (.split, true)
    #expect(empty == before && empty.spacing == Sides(all: 0.25) && empty.radius == 0.03 && empty.shadowStrength == 0.6 && empty.blur == 2)
}

@Test func ladosELeituraTolerante() throws {
    #expect(try JSONDecoder().decode(Sides.self, from: Data(#"{"top":0.3}"#.utf8)) == Sides(top: 0.3))
    let frame = try JSONDecoder().decode(FrameStyle.self, from: Data(#"{"spacing":{"top":1.5,"left":0.2},"crop":{"right":0.1}}"#.utf8))
    #expect(frame.spacing == Sides(top: 1.5, left: 0.2) && !frame.spacingLinked && frame.crop == Sides(right: 0.1))
    // Os fundos novos vão e voltam do disco.
    for background in [Background.custom(["#FF0000", "#00FF00", "#0000FF"], angle: 45), .video(URL(filePath: "/tmp/fundo.mov"))] {
        var edits = Edits(keep: [], zoom: [])
        edits.frame.background = background
        #expect(try JSONDecoder().decode(Edits.self, from: JSONEncoder.foca.encode(edits)).frame.background == background)
    }
}

@Test func galeriaDeFundosGuardaCoresDegradesImagensEVideos() async throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
    #expect(BackgroundGallery.colors(in: library).isEmpty && BackgroundGallery.images(in: library).isEmpty)
    // Cores e degradês: o mais novo primeiro; repetido não entra de novo.
    try BackgroundGallery.add(color: "#112233", in: library)
    try BackgroundGallery.add(color: "#AABBCC", in: library)
    try BackgroundGallery.add(color: "#aabbcc", in: library)
    #expect(BackgroundGallery.colors(in: library) == ["#AABBCC", "#112233"])
    let gradient = BackgroundGallery.Gradient(colors: ["#FF0000", "#0000FF"], angle: 135)
    try BackgroundGallery.add(gradient, in: library)
    #expect(BackgroundGallery.gradients(in: library) == [gradient] && BackgroundGallery.contains(gradient.background, in: library))
    // Arquivos: copiados, e a imagem e o vídeo mais novos primeiro.
    let originals = library.appending(path: "originais")
    try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
    var stored: [Background] = []
    for name in ["a.png", "b.png", "c.mov", "d.mov"] {
        let file = originals.appending(path: name)
        try Data(name.utf8).write(to: file)
        // O original mais novo entra antes: vale a ordem de chegada, não a data do arquivo.
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSinceNow: name.hasPrefix("a") || name.hasPrefix("c") ? 0 : -86_400)],
                                              ofItemAtPath: file.path)
        stored.append(try BackgroundGallery.add(file: file, in: library))
        try await Task.sleep(for: .milliseconds(20))  // datas de criação distintas
    }
    guard case .image(let first) = stored[0], case .video(let video) = stored[2] else { Issue.record("tipo"); return }
    #expect(first.deletingLastPathComponent().lastPathComponent == "images" && video.deletingLastPathComponent().lastPathComponent == "videos")
    #expect(BackgroundGallery.images(in: library).map(\.lastPathComponent) == ["b.png", "a.png"])
    #expect(BackgroundGallery.videos(in: library).map(\.lastPathComponent) == ["d.mov", "c.mov"])
    // O mesmo nome não apaga o que já está.
    let again = try BackgroundGallery.add(file: originals.appending(path: "a.png"), in: library)
    #expect(again != stored[0] && BackgroundGallery.images(in: library).count == 3)
    // Remover tira só da galeria; o original fica, e fundo que não é da pessoa não faz nada.
    try BackgroundGallery.remove(stored[0], in: library)
    try BackgroundGallery.remove(.color("#112233"), in: library)
    try BackgroundGallery.remove(.image(originals.appending(path: "b.png")), in: library)
    #expect(!BackgroundGallery.contains(stored[0], in: library) && BackgroundGallery.colors(in: library) == ["#AABBCC"])
    #expect(FileManager.default.fileExists(atPath: originals.appending(path: "a.png").path))
    #expect(FileManager.default.fileExists(atPath: originals.appending(path: "b.png").path))
    // A galeria acompanha as gravações numa troca de pasta.
    #expect(Library.movables(in: library).map(\.lastPathComponent).contains("backgrounds"))
}

@Test func fundoEscolhidoViraCopiaNoProjetoEContinuaSeASaiDaGaleria() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let project = try Project.create(in: library)
    let original = library.appending(path: "fundo.png")
    try Data([1, 2, 3, 4]).write(to: original)
    let copy = try project.adopt(original)
    #expect(copy.deletingLastPathComponent().lastPathComponent == "media" && FileManager.default.fileExists(atPath: copy.path))
    try FileManager.default.removeItem(at: original)  // sai da galeria: a gravação guarda a dela
    #expect(FileManager.default.fileExists(atPath: copy.path))
    #expect(try project.adopt(copy) == copy)  // já na gravação: ele mesmo
    // Escolher a mesma peça de novo reaproveita a cópia em vez de gastar o disco outra vez.
    try Data([1, 2, 3, 4]).write(to: original)
    #expect(try project.adopt(original) == copy)
    #expect(try FileManager.default.contentsOfDirectory(atPath: project.mediaFolder.path).count == 1)
    // A foto do papel de parede já é da gravação: não ganha outra cópia em media/.
    try Data([5]).write(to: project.desktopURL)
    #expect(try project.adopt(project.desktopURL) == project.desktopURL)
}

// MARK: - Pacote de cursor

/// Uma pasta de pacote de cursor nova, com estes arquivos (nome → conteúdo).
private func cursorPackFolder(_ files: [String: String]) throws -> URL { try cursorPackFolder("Meu cursor", files) }

private func cursorPackFolder(_ name: String, _ files: [String: String]) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for (file, text) in files { try Data(text.utf8).write(to: folder.appending(path: file)) }
    return folder
}

func message(_ body: () throws -> Void) -> String {
    do { try body() } catch { return error.localizedDescription }
    return ""
}

@Test func pacoDeCursorLeOJsonComSinonimosEPadroes() throws {
    let folder = try cursorPackFolder(["default.svg": "", "pointer.svg": "", "ew.svg": "", "espera.svg": "", "cursor.json": """
        {"name": "Meu estilo", "author": "Ana", "cursors": {
          "default": {"file": "default.svg", "hotspot": [0.1, 0.2], "height": 24},
          "pointer": {"file": "pointer.svg"},
          "ew-resize": {"file": "ew.svg"},
          "wait": {"file": "espera.svg"}}}
        """])
    let pack = try CursorPack.load(from: folder)
    #expect(pack.name == "Meu estilo" && pack.author == "Ana")
    #expect(Set(pack.entries.keys) == [.default, .pointer, .ewResize])  // papel que o Foca não conhece fica de fora
    #expect(pack.entries[.default]?.hotspot == [0.1, 0.2] && pack.entries[.default]?.height == 24)
    #expect(pack.entries[.pointer]?.hotspot == nil && CursorRole.pointer.defaultHotspot == [0.5, 0.5])
    #expect(CursorRole.default.defaultHotspot == [0, 0] && CursorRole.contextMenu.defaultHotspot == [0, 0])
    #expect(CursorRole.colResize.synonym == .ewResize && CursorRole.ewResize.synonym == .colResize)
    #expect(CursorRole.rowResize.synonym == .nsResize && CursorRole.nsResize.synonym == .rowResize && CursorRole.text.synonym == nil)
    // Sem nome no JSON, vale o da pasta.
    let unnamed = try cursorPackFolder("Sem nome", ["a.svg": "", "cursor.json": #"{"cursors": {"text": {"file": "a.svg"}}}"#])
    #expect(try CursorPack.load(from: unnamed).name == "Sem nome")
}

@Test func pastaSoComImagensTiraOPapelDoNomeDoArquivo() throws {
    let folder = try cursorPackFolder("Minhas imagens", ["pointer.png": "", "TEXT.svg": "", "minha-seta.png": "", "leia-me.txt": "", ".oculto.png": ""])
    let pack = try CursorPack.load(from: folder)
    #expect(pack.name == "Minhas imagens")
    #expect(pack.entries.mapValues(\.file) == [.pointer: "pointer.png", .text: "TEXT.svg", .default: "minha-seta.png"])
    #expect(pack.entries.values.allSatisfy { $0.hotspot == nil })  // a ponta padrão de cada papel vale
    // Uma pasta que já traz `default` não troca a seta por um nome desconhecido.
    let both = try CursorPack.load(from: cursorPackFolder(["default.svg": "", "outra.png": ""]))
    #expect(both.entries.mapValues(\.file) == [.default: "default.svg"])
}

@Test func pacoDeCursorComErroDizOQueEstaErrado() throws {
    #expect(message { _ = try CursorPack.load(from: cursorPackFolder(["leia-me.txt": ""])) }.contains("nenhuma imagem PNG ou SVG"))
    #expect(message { _ = try CursorPack.load(from: cursorPackFolder(["cursor.json": "{"])) }.contains("cursor.json"))
    #expect(message {
        _ = try CursorPack.load(from: cursorPackFolder(["cursor.json": #"{"cursors": {"pointer": {"file": "falta.svg"}}}"#]))
    }.contains("falta.svg"))
    #expect(message {
        _ = try CursorPack.load(from: cursorPackFolder(["a.svg": "", "cursor.json": #"{"cursors": {"wait": {"file": "a.svg"}}}"#]))
    }.contains("nenhum papel conhecido"))
    #expect(message {
        _ = try CursorPack.load(from: cursorPackFolder(["a.svg": "", "cursor.json": #"{"cursors": {"default": {"file": "a.svg", "hotspot": [2, 0]}}}"#]))
    }.contains("hotspot"))
    #expect(message {
        _ = try CursorPack.load(from: cursorPackFolder(["a.svg": "", "cursor.json": #"{"cursors": {"default": {"file": "a.svg", "height": 0}}}"#]))
    }.contains("height"))
}

@Test func pacoDeCursorEntraNaBibliotecaTrocaOMesmoNomeESaiSemAtingirOResto() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let folder = try cursorPackFolder("Seta preta", ["default.svg": "um"])
    let installed = try CursorPack.install([folder], in: library)
    #expect(installed.lastPathComponent == "Seta preta" && CursorPack.installed(in: library).map(\.lastPathComponent) == ["Seta preta"])
    // Refazer o pacote e instalar de novo troca o de antes, sem deixar sobra.
    try Data("dois".utf8).write(to: folder.appending(path: "default.svg"))
    try CursorPack.install([folder], in: library)
    #expect(try String(contentsOf: installed.appending(path: "default.svg"), encoding: .utf8) == "dois")
    // Imagens soltas: um arquivo dá o nome ao pacote (e o nome dele, sem papel, vira a seta); vários, o nome da pasta onde estão.
    let loose = try cursorPackFolder("Soltas", ["mao.png": "", "pointer.png": ""])
    let one = try CursorPack.install([loose.appending(path: "mao.png")], in: library)
    let oneFile = try CursorPack.load(from: one).entries[.default]?.file
    #expect(one.lastPathComponent == "mao" && oneFile == "mao.png")
    let two = try CursorPack.install([loose.appending(path: "mao.png"), loose.appending(path: "pointer.png")], in: library)
    let twoRoles = Set(try CursorPack.load(from: two).entries.keys)
    #expect(two.lastPathComponent == "Soltas" && twoRoles == [CursorRole.default, .pointer])
    #expect(CursorPack.installed(in: library).map(\.lastPathComponent) == ["Soltas", "mao", "Seta preta"])
    // Pacote que não presta não entra nem deixa pasta pela metade.
    let ruim = try cursorPackFolder("Ruim", ["leia-me.txt": ""])
    #expect(!message { try CursorPack.install([ruim], in: library) }.isEmpty)
    #expect(message { try CursorPack.install([library.appending(path: "nao-existe")], in: library) }.contains("Não encontrei"))
    #expect(CursorPack.installed(in: library).count == 3)
    #expect(try FileManager.default.contentsOfDirectory(atPath: CursorPack.folder(in: library).path).allSatisfy { !$0.hasPrefix(".novo") })
    // Tirar da biblioteca apaga só o pacote de dentro dela; a pasta de fora fica; e a biblioteca acompanha a troca de pasta.
    try CursorPack.remove(folder, in: library)
    #expect(FileManager.default.fileExists(atPath: folder.path))
    try CursorPack.remove(installed, in: library)
    #expect(!CursorPack.installed(in: library).contains(installed))
    #expect(Library.movables(in: library).map(\.lastPathComponent).contains("cursors"))
}

@Test func pacoEscolhidoViraCopiaNoProjetoEContinuaSeSaiDaBiblioteca() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    let project = try Project.create(in: library)
    let pack = try CursorPack.install([cursorPackFolder("Mão", ["pointer.svg": "um"])], in: library)
    #expect(try project.adoptCursorPack(pack) == "Mão")
    let copy = project.cursorPacksFolder.appending(path: "Mão")
    #expect(copy.path.hasSuffix("media/cursors/Mão"))
    try CursorPack.remove(pack, in: library)
    #expect(try CursorPack.load(from: copy).entries[.pointer]?.file == "pointer.svg")
    // Escolher de novo traz a versão nova; a pasta que já é a cópia fica como está.
    let again = try cursorPackFolder("Mão", ["pointer.svg": "dois"])
    #expect(try project.adoptCursorPack(again) == "Mão")
    #expect(try String(contentsOf: copy.appending(path: "pointer.svg"), encoding: .utf8) == "dois")
    #expect(try project.adoptCursorPack(copy) == "Mão" && FileManager.default.fileExists(atPath: copy.appending(path: "pointer.svg").path))
}

@Test func edicaoSemPacoDeCursorAbreSemPaco() throws {
    func cursor(_ json: String) throws -> CursorStyle {
        try JSONDecoder().decode(Edits.self, from: Data(#"{"keep":[{"start":0,"end":5}],"cursor":\#(json)}"#.utf8)).cursor
    }
    #expect(try cursor(#"{"shape":"dot"}"#).pack == nil && cursor("{}").pack == nil)
    #expect(try cursor(#"{"pack":"Meu cursor"}"#).pack == "Meu cursor")
    var edits = Edits(keep: [range(0, 3)], zoom: [])
    #expect(try !String(decoding: JSONEncoder.foca.encode(edits), as: UTF8.self).contains("pack"))  // arquivo igual ao de antes
    edits.cursor.pack = "Meu cursor"
    #expect(try JSONDecoder().decode(Edits.self, from: JSONEncoder.foca.encode(edits)) == edits)
}

// MARK: - Pacote de efeito de clique

@Test func pacoteDeCliqueLeOJsonOuAchaAAnimacaoNaPasta() throws {
    let folder = try cursorPackFolder("Anime", ["clique.jxl": "", "click.json": #"{"name": "Clique anime", "file": "clique.jxl", "anchor": [0.5, 1], "size": 0.3}"#])
    let pack = try ClickPack.load(from: folder)
    #expect(pack.name == "Clique anime" && pack.file == "clique.jxl" && pack.anchorPoint == [0.5, 1] && pack.height == 0.3)
    // Sem JSON: o formato principal ganha (JXL, depois WebP, depois PNG), o nome é o da pasta e valem os padrões.
    let bare = try ClickPack.load(from: cursorPackFolder("Solto", ["a.png": "", "b.webp": "", "c.jxl": "", "leia-me.txt": "", ".oculto.jxl": ""]))
    #expect(bare.name == "Solto" && bare.file == "c.jxl" && bare.anchorPoint == [0.5, 0.5] && bare.height == 0.2)
    #expect(try ClickPack.load(from: cursorPackFolder(["a.png": "", "b.webp": ""])).file == "b.webp")
    // Só o `file` basta no JSON.
    #expect(try ClickPack.load(from: cursorPackFolder(["x.png": "", "y.png": "", "click.json": #"{"file": "y.png"}"#])).file == "y.png")
    #expect(message { _ = try ClickPack.load(from: cursorPackFolder(["a.gif": "", "leia-me.txt": ""])) }.contains("nenhuma animação"))
    #expect(message { _ = try ClickPack.load(from: cursorPackFolder(["click.json": "{"])) }.contains("click.json"))
    #expect(message { _ = try ClickPack.load(from: cursorPackFolder(["click.json": #"{"file": "falta.jxl"}"#])) }.contains("não está na pasta"))
    #expect(message { _ = try ClickPack.load(from: cursorPackFolder(["a.gif": "", "click.json": #"{"file": "a.gif"}"#])) }.contains(".jxl, .webp ou .png"))
    #expect(message { _ = try ClickPack.load(from: cursorPackFolder(["a.png": "", "click.json": #"{"anchor": [2, 0]}"#])) }.contains("anchor"))
    #expect(message { _ = try ClickPack.load(from: cursorPackFolder(["a.png": "", "click.json": #"{"anchor": [0.5]}"#])) }.contains("anchor"))
    #expect(message { _ = try ClickPack.load(from: cursorPackFolder(["a.png": "", "click.json": #"{"size": 0}"#])) }.contains("size"))
}

@Test func pacoteDeCliqueEntraNaBibliotecaSaiEViraCopiaNoProjeto() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: library) }
    // Arquivo solto: o nome dele dá o nome ao pacote. Pasta: o nome dela. O mesmo nome troca o de antes.
    let loose = try cursorPackFolder("Soltos", ["clique.png": "um"])
    let one = try ClickPack.install(loose.appending(path: "clique.png"), in: library)
    #expect(try one.lastPathComponent == "clique" && ClickPack.load(from: one).file == "clique.png")
    let folder = try cursorPackFolder("Anime", ["a.webp": "um"])
    let two = try ClickPack.install(folder, in: library)
    try Data("dois".utf8).write(to: folder.appending(path: "a.webp"))
    try ClickPack.install(folder, in: library)
    #expect(try String(contentsOf: two.appending(path: "a.webp"), encoding: .utf8) == "dois")
    #expect(ClickPack.installed(in: library).map(\.lastPathComponent) == ["Anime", "clique"])
    // O que não presta (o arquivo, ou o `check`, que no app é a animação parada) não entra nem desfaz o que havia.
    #expect(!message { try ClickPack.install(cursorPackFolder("Ruim", ["leia-me.txt": ""]), in: library) }.isEmpty)
    #expect(!message { try ClickPack.install(loose.appending(path: "nao-existe.png"), in: library) }.isEmpty)
    #expect(message { try ClickPack.install(folder, in: library) { _, _ in throw FocaError.message("parado") } } == "parado")
    #expect(try String(contentsOf: two.appending(path: "a.webp"), encoding: .utf8) == "dois")
    #expect(try FileManager.default.contentsOfDirectory(atPath: ClickPack.folder(in: library).path).allSatisfy { !$0.hasPrefix(".novo") })
    // A cópia do projeto sobrevive à biblioteca, e a biblioteca acompanha a troca de pasta.
    let project = try Project.create(in: library)
    #expect(try project.adoptClickPack(two) == "Anime")
    let copy = project.clickPacksFolder.appending(path: "Anime")
    #expect(copy.path.hasSuffix("media/clicks/Anime"))
    try ClickPack.remove(folder, in: library)  // fora da biblioteca: nada sai
    #expect(FileManager.default.fileExists(atPath: folder.path))
    try ClickPack.remove(two, in: library)
    #expect(try ClickPack.installed(in: library).map(\.lastPathComponent) == ["clique"] && ClickPack.load(from: copy).file == "a.webp")
    #expect(Library.movables(in: library).map(\.lastPathComponent).contains("clicks"))
}

@Test func tamanhoDoEfeitoEInclinacaoAbremNoPadraoEFicamNoIntervalo() throws {
    func cursor(_ json: String) throws -> CursorStyle {
        try JSONDecoder().decode(Edits.self, from: Data(#"{"keep":[{"start":0,"end":5}],"cursor":\#(json)}"#.utf8)).cursor
    }
    let old = try cursor("{}")
    #expect(old.clickSize == 1 && !old.tilts)  // arquivo de antes: o efeito do mesmo tamanho e o cursor reto
    #expect(try cursor(#"{"clickSize":9}"#).clickSize == CursorStyle.clickSizes.upperBound)
    #expect(try cursor(#"{"clickSize":0.1}"#).clickSize == CursorStyle.clickSizes.lowerBound)
    var style = CursorStyle()
    style.clickSize = 1.5
    style.tilts = true
    let back = try JSONDecoder().decode(CursorStyle.self, from: JSONEncoder().encode(style))
    #expect(back.clickSize == 1.5 && back.tilts)
}

@Test func edicaoSemPacoteDeCliqueAbreSemPacote() throws {
    func cursor(_ json: String) throws -> CursorStyle {
        try JSONDecoder().decode(Edits.self, from: Data(#"{"keep":[{"start":0,"end":5}],"cursor":\#(json)}"#.utf8)).cursor
    }
    #expect(try cursor(#"{"clickEffect":true}"#).clickPack == nil && cursor("{}").clickPack == nil)
    #expect(try cursor(#"{"clickPack":"Clique anime"}"#).clickPack == "Clique anime")
    var edits = Edits(keep: [range(0, 3)], zoom: [])
    #expect(try !String(decoding: JSONEncoder.foca.encode(edits), as: UTF8.self).contains("clickPack"))  // arquivo igual ao de antes
    edits.cursor.clickPack = "Clique anime"
    #expect(try JSONDecoder().decode(Edits.self, from: JSONEncoder.foca.encode(edits)) == edits)
}

@Test func efeitoDeCliqueLeOTintDoJsonEFicaSemEleNoPadrao() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try Data().write(to: folder.appending(component: "clique.webp"))
    try Data(#"{"file": "clique.webp", "tint": true}"#.utf8).write(to: folder.appending(component: ClickPack.fileName))
    #expect(try ClickPack.load(from: folder).tinted)
    try Data(#"{"file": "clique.webp"}"#.utf8).write(to: folder.appending(component: ClickPack.fileName))
    #expect(try !ClickPack.load(from: folder).tinted)  // sem o campo, a animação traz as próprias cores
}

@Test func fontesLigadasDaFaixaGravamEmOrdemFixaEFaltandoSaoTodas() throws {
    var a = Edits(keep: [TimeRange(start: 0, end: 5)], zoom: [])
    var b = a
    for source in Edits.Source.allCases { a.shown.remove(source) }
    for source in Edits.Source.allCases.reversed() { a.shown.insert(source) }
    b.shown = Set(Edits.Source.allCases)
    #expect(a == b)
    #expect(try JSONEncoder.foca.encode(a) == JSONEncoder.foca.encode(b))
    let saved = try #require(String(data: JSONEncoder().encode(a), encoding: .utf8))
    #expect(saved.contains(#""shown":["camera","microphone","screen","system"]"#))
    let none = try JSONDecoder().decode(Edits.self, from: Data(#"{"keep":[{"start":0,"end":5}]}"#.utf8))
    #expect(none.shown == Set(Edits.Source.allCases))
}

/// O `encode` do `Edits` é escrito à mão (para `shown` ir ordenado): um campo novo esquecido nele sumiria ao salvar.
@Test func edicoesGravamTodoCampo() throws {
    let edits = Edits(keep: [], zoom: [])
    let saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(edits)) as? [String: Any] ?? [:]
    let fields = Set(Mirror(reflecting: edits).children.compactMap(\.label)).subtracting(["captions"])  // nil não se grava
    #expect(fields.subtracting(saved.keys).isEmpty, "Campos que o encode não grava: \(fields.subtracting(saved.keys).sorted())")
}

@Test func recomendacaoEhOOriginal() {
    #expect(ExportSettings.recommendedResolution == .original)  // reduzir a tela borra o texto
    #expect(ExportSettings.fpsChoices.contains(ExportSettings.recommendedFPS) && ExportSettings.recommendedCodec == .hevc)
}

@Test func gravacaoNovaAbreNaExportacaoRecomendada() {
    func info(_ width: Int, _ height: Int) -> RecordingInfo {
        RecordingInfo(createdAt: Date(), duration: 5, pixelWidth: width, pixelHeight: height, pixelsPerPoint: 2,
                      hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    }
    let retina = Edits.initial(info: info(2940, 1912), events: []).export
    #expect(retina.resolution == .original && retina.fps == 60 && retina.codec == .hevc)
    #expect(Edits.initial(info: info(1280, 800), events: []).export.resolution == .original)
}

@Test func exportacaoSemCamposAbreComOsPadroes() throws {
    let empty = try JSONDecoder().decode(ExportSettings.self, from: Data("{}".utf8))
    #expect(empty == ExportSettings())
    #expect(empty.format == .mp4 && empty.resolution == .original && empty.fps == 60 && empty.codec == .hevc)  // o recomendado
    #expect(empty.gif.loops && !empty.maximumQuality)
    // Um edits.json de antes do GIF e do Original só tinha estes três campos.
    let old = try JSONDecoder().decode(ExportSettings.self, from: Data(#"{"resolution":720,"fps":30,"codec":"hevc"}"#.utf8))
    #expect(old.resolution == .p720 && old.fps == 30 && old.codec == .hevc && old.format == .mp4 && old.gif == ExportSettings.GIFSettings())
    let partial = try JSONDecoder().decode(ExportSettings.self, from: Data(#"{"format":"gif","gif":{"loops":false}}"#.utf8))
    #expect(partial.format == .gif && !partial.gif.loops)
    var animation = partial
    animation.format = .jxl
    #expect(try JSONDecoder().decode(ExportSettings.self, from: JSONEncoder().encode(animation)) == animation)
    // O `size` e o `fps` do GIF de antes saíram: o Foca escolhe, e o arquivo antigo abre sem eles.
    let before = try JSONDecoder().decode(ExportSettings.self, from: Data(#"{"gif":{"size":1080,"fps":25,"loops":false}}"#.utf8))
    #expect(before.gif == partial.gif)
}

@Test func exportacaoComValorForaDasEscolhasCaiNoMaisProximo() throws {
    func decode(_ json: String) throws -> ExportSettings { try JSONDecoder().decode(ExportSettings.self, from: Data(json.utf8)) }
    #expect(try decode(#"{"fps":50}"#).fps == 60)
    #expect(try decode(#"{"fps":26}"#).fps == 24)
    // Valor desconhecido de enum não derruba o arquivo: vira o padrão.
    let strange = try decode(#"{"format":"webm","resolution":999,"codec":"av1","gif":{"loops":"talvez"}}"#)
    #expect(strange == ExportSettings())
    let saved = try JSONDecoder().decode(ExportSettings.self, from: JSONEncoder().encode(try decode(#"{"format":"gif","gif":{"loops":false}}"#)))
    #expect(saved.format == .gif && !saved.gif.loops)
}

@Test func cadaEstiloDaLegendaPreencheOsValoresEInverterTrocaAsCores() {
    var captions = Captions(spoken: "pt-BR", lines: [])
    captions.size = 1.4
    captions.highlight = "#00FF88"
    captions.karaoke = true
    for preset in Captions.Preset.allCases {
        for inverted in [false, true] {
            captions.apply(preset, inverted: inverted)
            #expect(captions.preset == preset && captions.inverted == inverted && captions.hasBox == (preset == .box) && !captions.serif)
            // Normal: letra branca (borda ou caixa escura). Invertido: letra preta (borda ou caixa branca).
            #expect(captions.textColor == (inverted ? "#000000" : "#FFFFFF") && captions.boxColor == (inverted ? "#FFFFFF" : "#000000CC"))
            // O destaque da palavra falada, o tamanho e a cor do destaque não são estilo: ficam como estavam.
            #expect(captions.karaoke && captions.size == 1.4 && captions.highlight == "#00FF88")
        }
    }
    captions.textColor = "#1C1C1E"  // a caixa clara de antes, com a letra quase preta: conta como invertida
    #expect(captions.inverted)
}

@Test func legendaDeAntesDoVisualProprioAbreNoPadrao() throws {
    let old = try JSONDecoder().decode(Captions.self, from: Data(##"{"spoken":"pt-BR","tracks":{},"textColor":"#000000","hasBox":true}"##.utf8))
    #expect(old.font == nil && old.weight == .semibold && !old.uppercase && old.strokeColor == nil && !old.highlightBox)
    #expect(old.preset == nil)  // letra preta na caixa escura: nenhum dos fixos
    #expect(Captions(spoken: "pt-BR", lines: []).look == Captions.Look())  // o padrão da legenda é o do visual
    // Peso desconhecido cai no padrão sem derrubar o resto.
    let odd = try JSONDecoder().decode(Captions.self, from: Data(#"{"spoken":"pt-BR","tracks":{},"weight":"black","font":"Georgia"}"#.utf8))
    #expect(odd.weight == .semibold && odd.font == "Georgia")
}

@Test func visualProprioVaiEVoltaENaoEEstiloFixoAteEscolherUm() throws {
    var captions = Captions(spoken: "pt-BR", lines: [])
    (captions.karaoke, captions.highlight, captions.size) = (true, "#00FF88", 1.4)
    var look = Captions.Look()
    (look.font, look.weight, look.uppercase, look.strokeColor, look.highlightBox, look.textColor) =
        ("Georgia", .heavy, true, "#FF0000", true, "#FFEE00")
    captions.look = look
    #expect(captions.look == look && captions.font == "Georgia" && captions.weight == .heavy && captions.textColor == "#FFEE00")
    #expect(captions.preset == nil)
    #expect(try JSONDecoder().decode(Captions.self, from: JSONEncoder().encode(captions)) == captions)
    #expect(try JSONDecoder().decode(Captions.Look.self, from: JSONEncoder().encode(look)) == look)
    captions.apply(.box, inverted: true)
    #expect(captions.look == Captions.look(.box, inverted: true) && captions.preset == .box && captions.inverted)
    #expect(captions.font == nil && captions.weight == .semibold && !captions.uppercase && captions.strokeColor == nil && !captions.highlightBox)
    #expect(captions.karaoke && captions.highlight == "#00FF88" && captions.size == 1.4)  // não são estilo
}

@Test func galeriaDeLegendasAdicionaSemRepetirListaNaOrdemERemove() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: library) }
    #expect(CaptionGallery.styles(in: library).isEmpty)
    var first = Captions.Look(), second = Captions.Look()
    first.font = "Georgia"
    second.uppercase = true
    try CaptionGallery.add(first, in: library)
    try CaptionGallery.add(second, in: library)
    try CaptionGallery.add(first, in: library)
    #expect(CaptionGallery.styles(in: library) == [first, second])  // do mais velho ao mais novo, sem repetir
    try CaptionGallery.remove(first, in: library)
    #expect(CaptionGallery.styles(in: library) == [second])
    // A galeria acompanha as gravações numa troca de pasta.
    #expect(Library.movables(in: library).map(\.lastPathComponent).contains("captions"))
}

@Test func legendaDeAntesDosEstilosAbreNaClassica() throws {
    let old = try JSONDecoder().decode(Captions.self, from: Data(#"{"spoken":"pt-BR","tracks":{},"size":1.2,"karaoke":false}"#.utf8))
    #expect(old.textColor == "#FFFFFF" && !old.hasBox && !old.serif && old.preset == .classic)
    var captions = old
    captions.apply(.box, inverted: true)
    #expect(!old.inverted && captions.inverted)
    #expect(try JSONDecoder().decode(Captions.self, from: JSONEncoder().encode(captions)) == captions)
}

@Test func edicoesAbremComOsTrechosDaTelaParadaJaMedida() throws {
    let project = Project(folder: FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).foca"))
    try FileManager.default.createDirectory(at: project.folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let info = RecordingInfo(createdAt: .now, duration: 80, pixelWidth: 1920, pixelHeight: 1080, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: true, cursors: [])
    var edits = Edits(keep: [range(0, 80)], zoom: [])
    edits.autoCamera = true
    try project.save(edits)  // um edits.json de antes dos trechos: a regra ligada e nenhum trecho marcado
    func still(version: Int) throws { try Data(#"{"ranges":[{"start":20,"end":60}],"version":\#(version)}"#.utf8).write(to: project.stillURL) }
    #expect(try project.loadEdits(info: info, events: [], style: nil).keep == [range(0, 80)])  // a tela parada ainda não foi medida
    try still(version: StillCache.current - 1)  // medida por uma regra anterior: quem mede faz de novo
    #expect(try project.loadEdits(info: info, events: [], style: nil).keep == [range(0, 80)])
    try still(version: StillCache.current)
    let marked = try project.loadEdits(info: info, events: [], style: nil)
    #expect(marked.keep.map(\.start) == [0, 20, 60] && marked.keep.map(\.still) == [false, true, false])
    edits.autoCamera = false
    try project.save(edits)
    #expect(try project.loadEdits(info: info, events: [], style: nil).keep == [range(0, 80)])  // regra desligada: nada é cortado
}

@Test func usoLevaSoNumeroSimNaoNomeDeEnumEODominioECodigoDoErro() {
    let error = NSError(domain: "AVFoundationErrorDomain", code: -11800,
                        userInfo: [NSLocalizedDescriptionKey: "Falhou em /Users/alguem/Filmes/segredo.foca"])
    let report = Usage.exportFailed.report(["format": .name(ExportSettings.Format.gif), "seconds": .number(12), "camera": .flag(true)],
                                           error: error)
    #expect(report.event.rawValue == "export_failed")
    #expect(report.properties["format"]?.plain as? String == "gif")
    #expect(report.properties["seconds"]?.plain as? Double == 12)
    #expect(report.properties["camera"]?.plain as? Bool == true)
    #expect(report.error?.domain == "AVFoundationErrorDomain")
    #expect(report.error?.code == -11800)
    #expect(Usage.editorOpened.report().error == nil)
}

@Test func erroDizDeOndeVeioESeEFalhaDoFoca() {
    func failure(_ error: Error) -> Usage.Failure? { Usage.recordingFailed.report(error: error).error }
    let own = failure(FocaError.message("segredo.foca não abre")), line = #line
    #expect(own?.domain.hasSuffix("ModelTests.swift") == true && own?.code == line && own?.expected == false)
    #expect(failure(FocaError.message("Sem permissão.", expected: true))?.expected == true)
    // A mensagem embrulha o erro do sistema: vale o domínio e o código dele, e disco cheio não é falha do Foca.
    let full = failure(FocaError.message("A exportação falhou", cause: NSError(domain: "AVFoundationErrorDomain", code: -11807)))
    #expect(full?.domain == "AVFoundationErrorDomain" && full?.code == -11807 && full?.expected == true)
    #expect(failure(FocaError.message("fora", cause: FocaError.message("dentro", expected: true)))?.expected == true)
    #expect(failure(NSError(domain: "AVFoundationErrorDomain", code: -11800))?.expected == false)
}

@Test func modalAvisaAoAbrirEAoFecharEDevolveAResposta() {
    let seen = OSAllocatedUnfairLock(initialState: [Bool]())
    let token = NotificationCenter.default.addObserver(forName: Usage.modalNotification, object: nil, queue: nil) { note in
        seen.withLock { $0.append(note.object as? Bool ?? false) }
    }
    defer { NotificationCenter.default.removeObserver(token) }
    #expect(Usage.modal { seen.withLock { $0 } == [true] && Usage.isModalOpen ? 7 : 0 } == 7)  // aberto: só o primeiro aviso chegou
    #expect(seen.withLock { $0 } == [true, false])
}

@Test func estiloGuardaOFundoMesmoSemAGravacaoDeOndeSaiu() throws {
    let files = FileManager.default
    let library = files.temporaryDirectory.appending(path: UUID().uuidString), url = library.appending(path: "styles.json")
    let moved = files.temporaryDirectory.appending(path: UUID().uuidString)
    defer { for folder in [library, moved] { try? files.removeItem(at: folder) } }
    let source = try Project.create(in: library), target = try Project.create(in: library, date: .now + 60)
    let picture = library.appending(path: "praia.png")
    try Data("praia".utf8).write(to: picture)
    var edits = Edits(keep: [TimeRange(start: 0, end: 5)], zoom: [])
    edits.frame.background = .image(try source.adopt(picture))
    let book = try StyleBook.update(at: url) { $0.styles.append(Style(name: "Praia", from: edits)) }
    #expect(book.styles[0].isApplied(to: edits, hasCamera: false))  // continua marcado como em uso
    try files.removeItem(at: source.folder)

    let own = try target.adopt(book.styles[0], over: FrameStyle().background)
    let file = try #require(own.frame.background.file)
    #expect(try file.path.hasPrefix(target.mediaFolder.path) && Data(contentsOf: file) == Data("praia".utf8))
    var other = Edits(keep: [TimeRange(start: 0, end: 5)], zoom: [])
    other.apply(own, hasCamera: false)
    #expect(book.styles[0].isApplied(to: other, hasCamera: false))
    // A gravação nova que usa o estilo também ganha a sua cópia.
    let new = try Project.create(in: library, date: .now + 120)
    let info = RecordingInfo(createdAt: .now, duration: 5, pixelWidth: 1920, pixelHeight: 1080, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    let first = try new.loadEdits(info: info, events: [], style: book.styles[0], lastExport: nil)
    #expect(first.frame.background.file?.path.hasPrefix(new.mediaFolder.path) == true)
    // Atualizar o estilo troca a cópia, e ela acompanha uma troca da pasta das gravações.
    try Data("montanha".utf8).write(to: file)
    try StyleBook.update(at: url) { $0.replace(book.styles[0].id, from: other) }
    try Library.move(from: library, to: moved)
    let after = try #require(try StyleBook.read(from: moved.appending(path: "styles.json")).styles[0].frame.background.file)
    #expect(try after.path.hasPrefix(moved.path) && Data(contentsOf: after) == Data("montanha".utf8))
    // Um vídeo do macOS (~300 MB) não é copiado.
    var mac = Style(name: "Mac", from: edits)
    mac.frame.background = .video(URL(filePath: "/System/Library/Desktop Pictures/x.mov"))
    #expect(try target.adopt(mac, over: FrameStyle().background).frame.background.file?.path.hasPrefix(target.mediaFolder.path) != true)
}

@Test func h264SoAteOndeOChipCodifica() {
    var settings = ExportSettings()
    settings.codec = .h264
    #expect(settings.codec(at: CGSize(width: 3840, height: 2160)) == .h264)
    #expect(settings.codec(at: CGSize(width: 2160, height: 3840)) == .h264)  // em pé também cabe
    #expect(settings.codec(at: CGSize(width: 5120, height: 2880)) == .hevc)
    #expect(settings.codec(at: CGSize(width: 5120, height: 2160)) == .hevc)
    // A taxa segue a codificação que sai de verdade, não a escolhida.
    var hevc = settings
    hevc.codec = .hevc
    let size = CGSize(width: 5120, height: 2880)
    #expect(Exporter.bitrate(settings, size: size, fps: 60) == Exporter.bitrate(hevc, size: size, fps: 60))
}

@Test func estiloAntigoGanhaCopiaEEstiloApagadoLevaASua() throws {
    let files = FileManager.default
    let library = files.temporaryDirectory.appending(path: UUID().uuidString), url = library.appending(path: "styles.json")
    defer { try? files.removeItem(at: library) }
    let source = try Project.create(in: library), target = try Project.create(in: library, date: .now + 60)
    func style(_ name: String) throws -> Style {
        let picture = library.appending(path: "\(name).png")
        try Data(name.utf8).write(to: picture)
        var edits = Edits(keep: [], zoom: [])
        edits.frame.background = .image(try source.adopt(picture))
        return Style(name: name, from: edits)
    }
    // Como a versão anterior salvava: o estilo aponta para dentro da gravação de origem.
    let kept = try style("praia"), lost = try style("montanha"), gallery = try style("lago")
    try StyleBook(styles: [kept]).save(to: url)
    try StyleBook.keepBackgrounds(at: url)
    let copy = try #require(try StyleBook.read(from: url).styles[0].frame.background.file)
    try StyleBook(styles: [kept, lost, gallery]).save(to: url)  // dois que só vão ser vistos depois de a origem sumir
    _ = try BackgroundGallery.add(file: library.appending(path: "lago.png"), in: library)
    try files.removeItem(at: source.folder)
    let after = try StyleBook.read(from: url).styles
    #expect(after[0].frame.background.file == copy && files.fileExists(atPath: copy.path))
    // Sem cópia, vale a mesma peça na galeria; sem ela também, o vídeo fica com o fundo que já tem.
    let own = try target.adopt(after[2], over: .color("#112233"))
    #expect(try Data(contentsOf: #require(own.frame.background.file)) == Data("lago".utf8))
    #expect(try target.adopt(after[1], over: .color("#112233")).frame.background == .color("#112233"))
    // Trocar o fundo por uma cor ou apagar o estilo tira só a cópia dele do disco.
    try StyleBook.keepBackgrounds(at: url)
    let other = try #require(try StyleBook.read(from: url).styles[2].frame.background.file)
    try StyleBook.update(at: url) { $0.remove(kept.id) }
    #expect(!files.fileExists(atPath: copy.path) && files.fileExists(atPath: other.path))
    try StyleBook.update(at: url) { $0.replace(gallery.id, from: Edits(keep: [], zoom: [])) }
    #expect(!files.fileExists(atPath: other.path))
    #expect(BackgroundGallery.images(in: library).count == 1)  // a galeria da pessoa não é mexida
}
