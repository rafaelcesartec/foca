import AppKit
import AVFoundation
import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Foca

@Test func tempoDecorridoUsaMinutosEHorasSoQuandoPrecisa() {
    #expect(Format.elapsed(0) == "0:00")
    #expect(Format.elapsed(7.9) == "0:07")
    #expect(Format.elapsed(65) == "1:05")
    #expect(Format.elapsed(3599) == "59:59")
    #expect(Format.elapsed(3600) == "1:00:00")
    #expect(Format.elapsed(3725) == "1:02:05")
    #expect(Format.elapsed(-3) == "0:00")
}

@Test @MainActor func traçoDoIconeLeLinhasRetasECurvasQuadraticas() {
    // Um quadrado em H e V com um canto em Q: o fim de cada comando segue do ponto atual.
    let path = MenuBarIcon.path("M0 0 H10 V10 Q5 15 0 10 Z")
    #expect(path.bounds.minX == 0 && path.bounds.maxX == 10)
    #expect(path.bounds.minY == 0 && path.bounds.maxY > 10 && path.bounds.maxY < 15)
    #expect(path.elementCount == 6)  // move, duas linhas, curva, fechamento e o move implícito do Z
}

// Duas telas: a principal (1440×900) e uma 1920×1080 à direita e mais alta, como no Ajustes de Telas.
// No AppKit a origem fica embaixo à esquerda da principal, então a segunda tem y de -180 a 900.
private let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
private let secondary = CGRect(x: 1440, y: -180, width: 1920, height: 1080)

@Test func janelaForaDasTelasNaoTemTela() {
}

@Test func paresDeTemposDoComandoMantemAOrdemERecusamSobreposicao() throws {
    #expect(try FocaCommand.timeRanges(["20", "25", "0", "10"], duration: 30)
            == [TimeRange(start: 20, end: 25), TimeRange(start: 0, end: 10)])
    #expect(try FocaCommand.timeRanges(["0", "5", "5", "8"], duration: 30).count == 2)  // encostados podem
    #expect(try FocaCommand.timeRanges(["0", "30.005"], duration: 30).count == 1)  // folga do arredondamento
    for bad in [["1"], ["5", "2"], ["0", "10", "8", "12"], ["x", "2"], ["-1", "2"], ["50", "60"], ["20", "31"]] {
        #expect(throws: FocaError.self) { try FocaCommand.timeRanges(bad, duration: 30) }
    }
}

@Test func trechosDevolvidosPeloComandoFicamDentroDoTrechoMesmoComErroDeUmUlp() throws {
    let keep = [TimeRange(start: 0.35.nextUp, end: 0.70.nextDown)]
    let pairs = try #require(FocaCommand.clips(Edits(keep: keep, zoom: []))["keep"] as? [[Double]])
    #expect(try #require(Double(String(format: "%.2f", pairs[0][0]))) >= keep[0].start)
    #expect(try #require(Double(String(format: "%.2f", pairs[0][1]))) <= keep[0].end)
}

@Test func respostaDosTrechosTrazAVelocidadeDeCadaUm() throws {
    var fast = TimeRange(start: 0, end: 2)
    fast.speed = 2
    let reply = FocaCommand.clips(Edits(keep: [fast, TimeRange(start: 5, end: 8)], zoom: []))
    #expect(reply["speeds"] as? [Double] == [2, 1])
    #expect(reply["duration"] as? Double == 4)
}

@Test func retanguloDoArrastoIgnoraADirecao() {
    #expect(Geometry.rect(from: CGPoint(x: 50, y: 40), to: CGPoint(x: 10, y: 90)) == CGRect(x: 10, y: 40, width: 40, height: 50))
}

@Test func janelaVaiParaATelaQueMaisACobre() {
    let displays = [(id: CGDirectDisplayID(1), bounds: CGRect(x: 0, y: 0, width: 1440, height: 900)),
                    (id: CGDirectDisplayID(2), bounds: CGRect(x: 1440, y: 0, width: 1920, height: 1080))]
    #expect(Geometry.displayID(for: CGRect(x: 1300, y: 100, width: 500, height: 300), in: displays) == 2)
    #expect(Geometry.displayID(for: CGRect(x: 100, y: 100, width: 500, height: 300), in: displays) == 1)
    #expect(Geometry.displayID(for: CGRect(x: 9000, y: 0, width: 10, height: 10), in: displays) == nil)
}

@Test func fonteIndisponivelNaoViraATelaPrincipal() {
    #expect(CaptureTarget.display(kCGNullDirectDisplay).bounds == nil)
    #expect(CaptureTarget.display(.max).bounds == nil)
    #expect(CaptureTarget.window(.max).bounds == nil)
    #expect(CaptureTarget.camera.bounds == nil)
}

@Test func ultimaFonteSobreviveAoTexto() {
    let targets: [CaptureTarget] = [.display(3), .window(42)]
    for target in targets { #expect(CaptureTarget(stored: target.stored) == target) }
    #expect(CaptureTarget(stored: "lixo") == nil)
    // Área e câmera não são a escolha da tela ou janela: o que ficou salvo de antes volta para a tela.
    #expect(CaptureTarget(stored: "area:2:10.5,20,300,200.25") == nil && CaptureTarget(stored: CaptureTarget.camera.stored) == nil)
}

@Test func chavesDeConfiguracaoNaoMudam() {
    // Mudar uma chave perde a preferência salva de quem já usa o app.
    #expect(SettingsKey.systemAudio == "systemAudio")
    #expect(SettingsKey.microphone == "microphone")
    #expect(SettingsKey.camera == "camera")
    #expect(SettingsKey.countdown == "countdown")
    #expect(SettingsKey.lastTarget == "lastTarget")
    #expect(SettingsKey.recordsMac == "recordsMac" && SettingsKey.cameraOn == "cameraOn" && SettingsKey.microphoneOn == "microphoneOn")
    #expect(SettingsKey.recordingsFolder == "recordingsFolder")
    #expect(HotKey.record.label == "⌥⇧⌘R")
}

@Test func configuracaoLidaDasPreferencias() throws {
    let defaults = try #require(UserDefaults(suiteName: "foca.tests.\(UUID().uuidString)"))
    let sources = CaptureSources(microphones: [.init(id: "mic1", name: "Mic")], cameras: [.init(id: "cam1", name: "Cam")])

    // Sem nada salvo: os padrões.
    let fresh = Settings.config(for: .display(1), sources: sources, defaults: defaults)
    #expect(fresh.systemAudio && fresh.countdown == 3 && fresh.microphone == nil && fresh.camera == nil)
    #expect(!fresh.maximumQuality)
    #expect(!fresh.showsOwnApp)  // o Foca fica fora do vídeo até a pessoa pedir

    defaults.set(false, forKey: SettingsKey.systemAudio)
    defaults.set("mic1", forKey: SettingsKey.microphone)
    defaults.set(true, forKey: SettingsKey.microphoneOn)
    defaults.set("cam-que-sumiu", forKey: SettingsKey.camera)
    defaults.set(true, forKey: SettingsKey.cameraOn)
    defaults.set(true, forKey: SettingsKey.maximumQuality)
    defaults.set(5, forKey: SettingsKey.countdown)
    defaults.set(true, forKey: SettingsKey.showsFoca)
    let config = Settings.config(for: .display(1), sources: sources, defaults: defaults)
    #expect(!config.systemAudio)
    #expect(config.microphone == "mic1")
    #expect(config.camera == "cam1")  // dispositivo desconectado: o primeiro da lista
    #expect(config.maximumQuality)
    #expect(config.countdown == 5)
    #expect(config.showsOwnApp)
    let window = Settings.config(for: .window(42), sources: sources, defaults: defaults)
    #expect(window.maximumQuality && !window.showsOwnApp)
    defaults.set(false, forKey: SettingsKey.recordsMac)
    let camera = Settings.config(for: .display(1), sources: sources, defaults: defaults)
    #expect(camera.target == .camera && !camera.maximumQuality && !camera.showsOwnApp)
    #expect(defaults.bool(forKey: SettingsKey.maximumQuality) && defaults.bool(forKey: SettingsKey.showsFoca))
}

@Test func setasAndamNaGradeDaBiblioteca() {
    // 7 itens em 3 colunas:  0 1 2 / 3 4 5 / 6
    #expect(GridNavigation.move(from: nil, .rightArrow, columns: 3, count: 7) == 0)
    #expect(GridNavigation.move(from: 0, .leftArrow, columns: 3, count: 7) == 0)
    #expect(GridNavigation.move(from: 2, .rightArrow, columns: 3, count: 7) == 3)
    #expect(GridNavigation.move(from: 1, .downArrow, columns: 3, count: 7) == 4)
    #expect(GridNavigation.move(from: 5, .downArrow, columns: 3, count: 7) == 6)  // linha incompleta: para no último
    #expect(GridNavigation.move(from: 4, .upArrow, columns: 3, count: 7) == 1)
    #expect(GridNavigation.move(from: 1, .upArrow, columns: 3, count: 7) == 0)
    #expect(GridNavigation.move(from: 4, .end, columns: 3, count: 7) == 6)
    #expect(GridNavigation.move(from: 4, .home, columns: 3, count: 7) == 0)
    #expect(GridNavigation.move(from: nil, .downArrow, columns: 3, count: 0) == nil)
}

@MainActor
@Test func semAPerguntaOLixoNaoPedeConfirmacao() throws {
    let defaults = try #require(UserDefaults(suiteName: "foca.teste.lixo"))
    defer { defaults.removePersistentDomain(forName: "foca.teste.lixo") }
    // Com "Não perguntar de novo" marcado, confirma sem abrir alerta (um alerta travaria o teste).
    defaults.set(false, forKey: SettingsKey.confirmTrash)
    #expect(Dialogs.confirmTrash(name: "teste", defaults: defaults))
}

@Test func selecaoEmLoteDaBibliotecaContaMarcaTudoEEstendeComShift() {
    let ids = (1...5).map { URL(filePath: "/tmp/\($0).foca") }
    #expect(!LibrarySelection.allMarked([], marked: []))  // sem visíveis, não há "tudo" a desmarcar
    #expect(!LibrarySelection.allMarked(ids, marked: Set(ids.dropLast())))
    #expect(LibrarySelection.allMarked(ids, marked: Set(ids)))
    #expect(LibrarySelection.allMarked(Array(ids.prefix(2)), marked: Set(ids)))  // marcados escondidos pela busca não contam
    #expect(LibrarySelection.countText(0) == "Nenhum selecionado")
    #expect(LibrarySelection.countText(1) == "1 selecionado")
    #expect(LibrarySelection.countText(2) == "2 selecionados")
    #expect(LibrarySelection.range(in: ids, from: ids[1], to: ids[3]) == Array(ids[1...3]))
    #expect(LibrarySelection.range(in: ids, from: ids[3], to: ids[1]) == Array(ids[1...3]))  // também para trás
    #expect(LibrarySelection.range(in: ids, from: URL(filePath: "/tmp/fora.foca"), to: ids[2]) == [ids[2]])
}

/// O painel da barra de menus encolhe até o conteúdo, mantendo o topo no mesmo lugar.
@MainActor
@Test func painelEncolheAteOConteudoComOTopoFixo() async throws {
    struct Content: View {
        @State var height: CGFloat = 0
        var body: some View {
            Color.clear.frame(width: 300, height: 180)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                .background(FitPanelHeight(height: height))
        }
    }
    let window = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 300, height: 700), styleMask: [.borderless],
                          backing: .buffered, defer: false)
    let hosting = NSHostingView(rootView: Content())
    hosting.sizingOptions = []  // como o painel da barra de menus, que não encolhe sozinho
    window.contentView = hosting
    let top = window.frame.maxY
    for _ in 0..<20 where abs(window.frame.height - 180) > 0.5 {
        try await Task.sleep(for: .milliseconds(50))
    }
    #expect(abs(window.frame.height - 180) < 0.5)
    #expect(abs(window.frame.maxY - top) < 0.5)
}

@Test func bordaDeLuzConverteCoordenadasDoCoreGraphicsParaOAppKit() {
    // Tela principal de 900 pt de altura; uma janela a 100 pt do topo, com 300 pt de altura.
    let window = CGRect(x: 50, y: 100, width: 400, height: 300)
    #expect(Geometry.appKitRect(fromGlobal: window, primaryHeight: 900) == CGRect(x: 50, y: 500, width: 400, height: 300))
    // Monitor acima da tela principal (y negativo no CoreGraphics) fica acima de 900 no AppKit.
    let above = CGRect(x: 0, y: -1080, width: 1920, height: 1080)
    #expect(Geometry.appKitRect(fromGlobal: above, primaryHeight: 900) == CGRect(x: 0, y: 900, width: 1920, height: 1080))
}

@Test func cameraSoEntraComAChaveLigada() throws {
    let defaults = try #require(UserDefaults(suiteName: "foca.tests.\(UUID().uuidString)"))
    let sources = CaptureSources(cameras: [.init(id: "cam1", name: "FaceTime"), .init(id: "cam2", name: "iPhone")])
    #expect(Settings.config(for: .display(1), sources: sources, defaults: defaults).camera == nil)
    defaults.set("cam2", forKey: SettingsKey.camera)  // escolhida, mas com a chave desligada
    #expect(Settings.config(for: .window(7), sources: sources, defaults: defaults).camera == nil)
    defaults.set(true, forKey: SettingsKey.cameraOn)
    #expect(Settings.config(for: .window(7), sources: sources, defaults: defaults).camera == "cam2")
}

@Test func macECameraNuncaFicamOsDoisDesligados() {
    // Desligar um liga o outro; ligar não mexe no outro.
    #expect(Settings.switching(.mac, to: false, mac: true, camera: false) == (false, true))
    #expect(Settings.switching(.camera, to: false, mac: false, camera: true) == (true, false))
    #expect(Settings.switching(.camera, to: true, mac: true, camera: false) == (true, true))
    // Sem câmera conectada, só o Mac; os dois desligados (câmera que sumiu) também voltam ao Mac.
    #expect(Settings.inputs(mac: false, camera: true, hasCamera: false) == (true, false))
    #expect(Settings.inputs(mac: false, camera: false, hasCamera: true) == (true, false))
    #expect(Settings.inputs(mac: false, camera: true, hasCamera: true) == (false, true))
}

@Test func macDesligadoGravaSoACameraSemOSomDoMac() throws {
    let defaults = try #require(UserDefaults(suiteName: "foca.tests.\(UUID().uuidString)"))
    let sources = CaptureSources(cameras: [.init(id: "cam1", name: "FaceTime")])
    defaults.set(false, forKey: SettingsKey.recordsMac)
    defaults.set(true, forKey: SettingsKey.cameraOn)
    let only = Settings.config(for: .display(1), sources: sources, defaults: defaults)
    #expect(only.target == .camera && only.camera == "cam1" && !only.systemAudio)
    // A câmera desconectada com o Mac desligado: grava o Mac, nunca nada.
    #expect(Settings.config(for: .display(1), sources: CaptureSources(), defaults: defaults).target == .display(1))
}

@Test func atalhoComSoACameraSoGravaComACameraEscolhidaConectada() throws {
    let name = "foca.tests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let cam1 = CaptureSources(cameras: [.init(id: "cam1", name: "FaceTime")])
    #expect(!Settings.recordsOnlyCamera(defaults: defaults))  // padrão: grava o Mac
    defaults.set(false, forKey: SettingsKey.recordsMac)
    #expect(Settings.recordsOnlyCamera(defaults: defaults))
    #expect(!Settings.cameraReady(in: cam1, defaults: defaults))
    defaults.set(true, forKey: SettingsKey.cameraOn)
    #expect(Settings.cameraReady(in: cam1, defaults: defaults))  // sem escolha, a primeira serve
    #expect(!Settings.cameraReady(in: nil, defaults: defaults))  // a lista falhou
    #expect(!Settings.cameraReady(in: CaptureSources(), defaults: defaults))  // nenhuma câmera
    defaults.set("cam2", forKey: SettingsKey.camera)
    #expect(!Settings.cameraReady(in: cam1, defaults: defaults))  // a escolhida foi desconectada
    defaults.set("cam1", forKey: SettingsKey.camera)
    #expect(Settings.cameraReady(in: cam1, defaults: defaults))
}

@Test func preferenciasDeAntesLigamACameraEOMicrofoneJaEscolhidos() throws {
    let defaults = try #require(UserDefaults(suiteName: "foca.tests.\(UUID().uuidString)"))
    defaults.set("cam1", forKey: SettingsKey.camera)
    Settings.migrate(defaults: defaults)
    #expect(defaults.bool(forKey: SettingsKey.cameraOn) && !defaults.bool(forKey: SettingsKey.microphoneOn))
    defaults.set(false, forKey: SettingsKey.cameraOn)  // a chave desligada de propósito não volta
    Settings.migrate(defaults: defaults)
    #expect(!defaults.bool(forKey: SettingsKey.cameraOn))
}

// MARK: S5

private typealias Item = Foca.LibraryItem  // o SwiftUI também tem um LibraryItem

@Test func buscaDaBibliotecaAchaPeloTituloEPelaDataSemLigarParaAcentos() {
    func item(_ folder: String, title: String? = nil) -> Item {
        Item(project: Project(folder: URL(filePath: "/tmp/\(folder).foca")), info: nil, entry: LibraryEntry(title: title))
    }
    let items = [item("2026-11-17T140229", title: "Demonstração do Editor"), item("2026-10-02T090000"), item("2026-11-20T100000")]
    #expect(Item.filter(items, query: "").count == 3)
    #expect(Item.filter(items, query: "  ").count == 3)
    #expect(Item.filter(items, query: "demonstracao").map(\.project.name) == ["2026-11-17T140229"])  // sem acento nem maiúscula
    #expect(Item.filter(items, query: "2026-11").count == 2)  // pela data no nome da pasta
    #expect(Item.filter(items, query: "editor 2026-11").count == 1)  // todas as palavras
    #expect(Item.filter(items, query: "editor 2026-10").isEmpty)
}

@Test func ordemEPeriodoDaBibliotecaSeguemAUltimaEdicaoOCriadoEONome() {
    let now = Date(timeIntervalSince1970: 1_800_000_000), day = 86_400.0
    func item(_ folder: String, title: String? = nil, edited: Double, created: Double) -> Item {
        let info = RecordingInfo(createdAt: now - created * day, duration: 1, pixelWidth: 1, pixelHeight: 1, pixelsPerPoint: 2,
                                 hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
        return Item(project: Project(folder: URL(filePath: "/tmp/\(folder).foca")), info: info,
                    entry: LibraryEntry(title: title), editedAt: now - edited * day)
    }
    // a: criado há 40 dias, editado ontem; b: criado há 10, editado há 9; c: criado ontem, editado há 20.
    let items = [item("a", title: "Beta", edited: 1, created: 40), item("b", title: "alfa", edited: 9, created: 10),
                 item("c", edited: 20, created: 1)]
    func names(_ sort: LibrarySort, _ period: LibraryPeriod = .all, reversed: Bool = false) -> [String] {
        Item.arrange(items, period: period, sort: sort, reversed: reversed, now: now).map(\.project.name)
    }
    #expect(names(.edited) == ["a", "b", "c"])
    #expect(names(.created) == ["c", "b", "a"])
    #expect(names(.name) == ["b", "a", "c"])  // "alfa", "Beta" e, sem título, o nome da pasta ("c"); sem ligar para maiúsculas
    #expect(names(.edited, reversed: true) == ["c", "b", "a"])
    #expect(names(.name, reversed: true) == ["c", "a", "b"])
    #expect(names(.edited, .week) == ["a"])  // só o que foi editado nos últimos 7 dias
    #expect(names(.edited, .month) == ["a", "b", "c"])
}

// MARK: - Espelho da câmera

@Test func espelhoComecaNoCantoInferiorDireitoEMantemOArrastoNaMesmaTela() {
    let screens = [primary, secondary]
    let size = CameraMirror.size(nil), d = size.width, m = CameraMirror.margin
    func frame(_ target: CGRect, _ current: CGRect?, _ same: Bool, _ screens: [CGRect], _ size: CGSize = size) -> CGRect {
        CameraMirror.frame(target: target, size: size, current: current, sameDisplay: same, screens: screens)
    }
    let initial = frame(primary, nil, false, screens)
    #expect(initial == CGRect(x: primary.maxX - d - m, y: primary.minY + m, width: size.width, height: size.height))

    // Arrastado para a segunda tela enquanto grava a principal: próxima gravação na principal mantém o lugar.
    let dragged = CGRect(x: secondary.minX + 80, y: secondary.minY + 120, width: size.width, height: size.height)
    #expect(frame(primary, dragged, true, screens) == dragged)

    // Mudou a tela gravada: vai para o canto inferior direito da nova tela.
    let onSecondary = frame(secondary, dragged, false, screens)
    #expect(onSecondary == CGRect(x: secondary.maxX - d - m, y: secondary.minY + m, width: size.width, height: size.height))

    // Monitor desconectado: volta para o canto inferior direito da tela gravada em vez de sumir fora da tela.
    #expect(frame(primary, dragged, true, [primary]) == initial)

    // Outra câmera na próxima gravação: mantém a origem arrastada, com o tamanho novo.
    let square = CameraMirror.size(CMVideoDimensions(width: 1000, height: 1000))
    #expect(frame(primary, dragged, true, screens, square) == CGRect(origin: dragged.origin, size: square))
}

@Test func espelhoSegueAProporcaoDaCameraEUsa16por9SemDimensao() {
    let w = CameraMirror.defaultWidth
    #expect(CameraMirror.size(CMVideoDimensions(width: 1920, height: 1080)) == CGSize(width: w, height: 117))
    #expect(CameraMirror.size(CMVideoDimensions(width: 1280, height: 960)) == CGSize(width: w, height: 156))  // 4:3
    #expect(CameraMirror.size(nil) == CameraMirror.size(CMVideoDimensions(width: 0, height: 0)))
    #expect(CameraMirror.size(nil).height == 117)
    #expect(CameraMirror.size(CMVideoDimensions(width: 1920, height: 1080), width: 300) == CGSize(width: 300, height: 169))
}

@Test func espelhoCresceEDiminuiPelaBordaComOLadoOpostoParado() {
    let frame = CGRect(x: 500, y: 300, width: 160, height: 90)  // 16:9
    let right = CameraMirror.resized(frame, from: .right, outward: 40)
    #expect(right.width == 200 && right.minX == frame.minX)
    let left = CameraMirror.resized(frame, from: .left, outward: -40)
    #expect(left.width == 120 && left.maxX == frame.maxX)
    let top = CameraMirror.resized(frame, from: .top, outward: 45)  // altura 135 → largura 240
    #expect(abs(top.width - 240) < 0.001 && top.minY == frame.minY)
    let bottom = CameraMirror.resized(frame, from: .bottom, outward: 45)  // a borda de baixo desce 45: cresce
    #expect(abs(bottom.width - 240) < 0.001 && bottom.maxY == frame.maxY)
}

@Test func espelhoRedimensionadoNuncaMudaAProporcao() {
    let frame = CGRect(x: 500, y: 300, width: 208, height: 117)
    let aspect = frame.width / frame.height
    for edge in [CameraMirror.Edge.left, .right, .top, .bottom] {
        for outward in [-80, -7, 13, 90, 900] as [CGFloat] {
            let r = CameraMirror.resized(frame, from: edge, outward: outward)
            #expect(abs(r.width / r.height - aspect) < 0.0001)
        }
    }
}

@Test func larguraGuardadaDoEspelhoFicaNosLimitesEUsaAPadraoSemNada() {
    #expect(CameraMirror.savedWidth(0) == CameraMirror.defaultWidth)
    #expect(CameraMirror.savedWidth(300) == 300)
    #expect(CameraMirror.savedWidth(5) == CameraMirror.widths.lowerBound)
    #expect(CameraMirror.savedWidth(5000) == CameraMirror.widths.upperBound)
}

@Test func espelhoRedimensionadoFicaEntreOMinimoEOMaximo() {
    let frame = CGRect(x: 0, y: 0, width: 160, height: 90)
    #expect(CameraMirror.resized(frame, from: .right, outward: -1000).width == CameraMirror.widths.lowerBound)
    #expect(CameraMirror.resized(frame, from: .right, outward: 10000).width == CameraMirror.widths.upperBound)
}

@Test func espelhoNuncaSaiDaTela() {
    let size = CameraMirror.size(nil), d = size.width, h = size.height
    // Arrastado para além da borda direita e de baixo: encosta nelas, inteiro.
    let pastCorner = CGRect(x: primary.maxX - 150, y: primary.minY - 20, width: d, height: h)
    #expect(CameraMirror.kept(pastCorner, inside: [primary, secondary])
            == CGRect(x: primary.maxX - d, y: primary.minY, width: d, height: h))
    // Dentro da tela, fica onde está.
    let inside = CGRect(x: primary.minX + 100, y: primary.minY + 100, width: d, height: h)
    #expect(CameraMirror.kept(inside, inside: [primary]) == inside)
    // Centro já na segunda tela: fica nela, inteiro.
    let crossing = CGRect(x: secondary.minX - 20, y: secondary.minY + 50, width: d, height: h)
    #expect(CameraMirror.kept(crossing, inside: [primary, secondary]).minX == secondary.minX)
    // Lembrado meio para fora da tela gravada: volta inteiro na próxima gravação.
    let half = CGRect(x: primary.maxX - d / 2, y: primary.minY + 200, width: d, height: h)
    #expect(CameraMirror.frame(target: primary, size: size, current: half, sameDisplay: true, screens: [primary]).maxX == primary.maxX)
}

@MainActor
@Test func janelaDoEspelhoNasceSemCompartilhamentoEForaDaGravacao() throws {
    let mirror = CameraMirror()
    defer { mirror.panel?.close() }
    mirror.hide()
    #expect(mirror.panel == nil)  // esconder sem ter usado não cria janela à toa

    let id = mirror.windowID
    let panel = try #require(mirror.panel)
    #expect(id != 0)
    #expect(!panel.isVisible)
    #expect(panel.sharingType == .none)
    #expect(!panel.hidesOnDeactivate)
    #expect(panel.styleMask.contains(.borderless) && panel.styleMask.contains(.nonactivatingPanel))
    #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))

    let suite = "foca.tests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(true, forKey: SettingsKey.showsFoca)
    let config = Settings.config(for: .display(1), sources: CaptureSources(), excludedWindows: [id], defaults: defaults)
    #expect(config.showsOwnApp && config.excludedWindows == [id])

    mirror.show(AVCaptureSession(), on: CGMainDisplayID())
    #expect(panel.isVisible && mirror.windowID == id)
    mirror.hide()
    #expect(!panel.isVisible && mirror.windowID == id)
}

@MainActor
@Test func cartaoEmEdicaoInlineMostraCampoECancelaOuConfirma() async throws {
    func editableField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        for subview in view.subviews {
            if let field = editableField(in: subview) { return field }
        }
        return nil
    }

    var events: [String] = []
    @MainActor final class StateBox: ObservableObject {
        @Published var editing = true
        @Published var draft = "Título antigo"
    }
    let box = StateBox()
    struct Host: View {
        @ObservedObject var box: StateBox
        let onEvent: (String) -> Void
        var body: some View {
            let item = Item(project: Project(folder: URL(filePath: "/tmp/2026-11-17T234800.foca")),
                            info: nil, entry: LibraryEntry(title: "Título antigo"))
            ProjectCard(item: item, selected: true, editing: box.editing, draft: $box.draft,
                        onCommit: { onEvent("commit:\(box.draft)"); box.editing = false },
                        onCancel: { onEvent("cancel"); box.editing = false }) { EmptyView() }
                .frame(width: 240)
        }
    }

    let controller = NSHostingController(rootView: Host(box: box) { events.append($0) })
    let window = NSWindow(contentViewController: controller)
    window.styleMask = [.titled, .closable]
    window.makeKeyAndOrderFront(nil)
    defer { window.close() }
    try await Task.sleep(for: .milliseconds(100))

    let field = try #require(editableField(in: controller.view))
    #expect(field.stringValue == "Título antigo")

    let esc = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                            windowNumber: window.windowNumber, context: nil,
                                            characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                                            isARepeat: false, keyCode: 53))
    window.sendEvent(esc)
    try await Task.sleep(for: .milliseconds(50))
    #expect(events == ["cancel"])

    box.editing = true
    try await Task.sleep(for: .milliseconds(100))
    let ret = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                            windowNumber: window.windowNumber, context: nil,
                                            characters: "\r", charactersIgnoringModifiers: "\r",
                                            isARepeat: false, keyCode: 36))
    window.sendEvent(ret)
    try await Task.sleep(for: .milliseconds(50))
    #expect(events == ["cancel", "commit:Título antigo"])
}

@Test func comandoRelePorCimaDoQueMudouNoMeio() throws {
    let project = Project(folder: FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).foca"))
    try FileManager.default.createDirectory(at: project.folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let info = RecordingInfo(createdAt: .now, duration: 10, pixelWidth: 2560, pixelHeight: 1600, pixelsPerPoint: 2,
                             hasSystemAudio: true, hasMicrophone: false, hasCamera: false, cursors: [])
    // A pessoa cortou no editor enquanto o comando rodava com a cópia velha (o vídeo inteiro).
    try project.save(Edits(keep: [TimeRange(start: 0, end: 4), TimeRange(start: 6, end: 10)], zoom: []))
    let after = try FocaCommand.save(project, Edits(keep: [TimeRange(start: 0, end: 10)], zoom: []), events: [], info: info) {
        $0.audio.denoise = false
    }
    let saved = try project.loadEdits(info: info, events: [])
    for edits in [after, saved] {
        #expect(edits.keep == [TimeRange(start: 0, end: 4), TimeRange(start: 6, end: 10)] && edits.audio.denoise == false)
    }
}

@Test func falaDoTrechoDaCameraAutomaticaVemDasPalavrasDoIdiomaFalado() {
    let words = [Word(text: "olha", start: 4.1, end: 4.4), Word(text: "aqui", start: 4.5, end: 4.9), Word(text: "depois", start: 9, end: 9.3)]
    let captions = Captions(spoken: "pt-BR", lines: [Caption(start: 4, end: 9.5, text: "olha aqui depois", words: words),
                                                    Caption(start: 6, end: 7, text: "sem palavras")])
    #expect(FocaCommand.spoken(in: TimeRange(start: 4, end: 8), captions: captions) == "olha aqui sem palavras")
    #expect(FocaCommand.spoken(in: TimeRange(start: 20, end: 24), captions: captions).isEmpty)
    #expect(FocaCommand.spoken(in: TimeRange(start: 4, end: 8), captions: nil).isEmpty)
}

@Test func memoriaDoProcessoAumentaComOQueEleSegura() {
    let before = Relaunch.footprint
    let held = [UInt8](repeating: 1, count: 64 * 1024 * 1024)
    #expect(before > 1024 * 1024)
    #expect(Relaunch.footprint >= before + 32 * 1024 * 1024)
    #expect(held.count > 0)
}

@Test func skillDoFocaVaiParaOsAgentesSemMexerNoQueEDaPessoa() throws {
    let files = FileManager.default
    let root = files.temporaryDirectory.appending(path: "agentes-\(UUID().uuidString)")
    defer { try? files.removeItem(at: root) }
    let home = root.appending(path: "casa"), recordings = home.appending(path: "Movies/Foca")
    let guide = root.appending(path: "Foca.app/Contents/Resources/comando-foca.md")
    let executable = root.appending(path: "Foca.app/Contents/MacOS/Foca")
    try files.createDirectory(at: home.appending(path: ".claude"), withIntermediateDirectories: true)  // só o Claude Code
    func target(_ path: String) -> String? { try? files.destinationOfSymbolicLink(atPath: home.appending(path: path).path) }
    func apply(_ scope: AgentSetup.Scope) {
        AgentSetup.apply(scope, home: home, recordings: recordings, guide: guide, executable: executable, destinations: [".claude"])
    }

    apply(.everywhere)
    #expect(target(".claude/skills/foca/SKILL.md") == guide.path)
    #expect(target(".local/bin/foca") == executable.path)
    #expect(!files.fileExists(atPath: home.appending(path: ".codex").path))  // sem Codex no Mac, nada dele

    apply(.recordings)
    #expect(target(".claude/skills/foca/SKILL.md") == nil)
    #expect(!files.fileExists(atPath: home.appending(path: ".claude/skills/foca").path))
    #expect(target("Movies/Foca/.claude/skills/foca/SKILL.md") == guide.path)

    apply(.off)
    #expect(target("Movies/Foca/.claude/skills/foca/SKILL.md") == nil && target(".local/bin/foca") == nil)

    // Uma skill "foca" escrita pela pessoa fica como está.
    let own = home.appending(path: ".claude/skills/foca/SKILL.md")
    try files.createDirectory(at: own.deletingLastPathComponent(), withIntermediateDirectories: true)
    try "minha".write(to: own, atomically: true, encoding: .utf8)
    apply(.everywhere)
    #expect(try String(contentsOf: own, encoding: .utf8) == "minha")

    // O Foca Dev só põe o foca-dev: o foca e a skill continuam do Foca instalado.
    try files.removeItem(at: own)
    apply(.everywhere)
    let dev = root.appending(path: "FocaDev.app/Contents/MacOS/Foca")
    AgentSetup.apply(.everywhere, home: home, recordings: recordings, guide: guide, executable: dev, destinations: nil)
    #expect(target(".local/bin/foca-dev") == dev.path)
    #expect(target(".local/bin/foca") == executable.path)
    #expect(target(".claude/skills/foca/SKILL.md") == guide.path)
}

@Test func primeiraAberturaOfereceAgentesEAtualizacaoPreservaAEscolha() throws {
    let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    try FileManager.default.createDirectory(at: home.appending(path: ".codex"), withIntermediateDirectories: true)
    for existing in [false, true] {
        let suite = "foca.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        if existing { defaults.set("off", forKey: SettingsKey.agentSkills) }
        AgentSetup.migrate(defaults: defaults, home: home)
        Settings.migrate(defaults: defaults)
        AgentSetup.migrate(defaults: defaults, home: home)
        #expect(defaults.bool(forKey: SettingsKey.agentSetupComplete) == existing)
        #expect(defaults.bool(forKey: SettingsKey.codexSkill) == existing)
        #expect(!defaults.bool(forKey: SettingsKey.sharedSkill))
        #expect(!defaults.bool(forKey: SettingsKey.claudeSkill))
        if existing { #expect(defaults.string(forKey: SettingsKey.agentSkills) == "off") }
    }
}

@Test func skillCompartilhadaMudaDePastaEAvisaSeHouverConflito() throws {
    let files = FileManager.default
    let home = files.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? files.removeItem(at: home) }
    let guide = home.appending(path: "Foca.app/Contents/Resources/comando-foca.md")
    let executable = home.appending(path: "Foca.app/Contents/MacOS/Foca")
    let first = home.appending(path: "primeira"), second = home.appending(path: "segunda")
    let skill = ".agents/skills/foca/SKILL.md"
    func apply(_ scope: AgentSetup.Scope, _ folder: URL, old: URL? = nil) -> [URL] {
        AgentSetup.apply(scope, home: home, recordings: folder, guide: guide, executable: executable,
                         destinations: [".agents"], previousFolder: old)
    }
    #expect(apply(.everywhere, first).isEmpty)
    #expect(try files.destinationOfSymbolicLink(atPath: home.appending(path: skill).path) == guide.path)
    #expect(!files.fileExists(atPath: home.appending(path: ".claude").path))
    #expect(apply(.recordings, first).isEmpty)
    #expect(try files.destinationOfSymbolicLink(atPath: first.appending(path: skill).path) == guide.path)
    #expect(apply(.recordings, second, old: first).isEmpty)
    #expect((try? files.destinationOfSymbolicLink(atPath: first.appending(path: skill).path)) == nil)
    #expect(try files.destinationOfSymbolicLink(atPath: second.appending(path: skill).path) == guide.path)
    #expect(apply(.off, second).isEmpty)
    let own = home.appending(path: skill)
    try files.createDirectory(at: own.deletingLastPathComponent(), withIntermediateDirectories: true)
    try files.createSymbolicLink(atPath: own.path, withDestinationPath: "/meu/docs/comando-foca.md")
    #expect(apply(.everywhere, second).map(\.path) == [own.path])
    #expect(try files.destinationOfSymbolicLink(atPath: own.path) == "/meu/docs/comando-foca.md")
}

@Test func comandoDistinguePermissaoIndisponivelDeAcessoNegado() {
    let report = FocaCommand.permissionReport { permission in
        switch permission {
        case .screen: .notDetermined
        case .accessibility: .granted
        case .camera: .denied
        case .microphone: .notDetermined
        }
    }
    #expect(report == ["process": "cli", "screen": "unavailable", "accessibility": "granted",
                       "camera": "denied", "microphone": "notDetermined"])
}

@Test func fontesComMesmoNomeMantemIdentificadoresDistintos() throws {
    let sources = CaptureSources(displays: [.init(id: 9, name: "Monitor", width: 1920, height: 1080)],
                                 windows: [.init(id: 4, app: "Code", title: "Arquivo"),
                                           .init(id: 5, app: "Code", title: "Arquivo")],
                                 microphones: [.init(id: "mic", name: "Interno")])
    let report = FocaCommand.sourceReport(sources)
    #expect(JSONSerialization.isValidJSONObject(report))
    let windows = try #require(report["windows"] as? [[String: Any]])
    #expect(windows.compactMap { $0["id"] as? UInt32 } == [4, 5])
    #expect((report["cameras"] as? [[String: String]])?.isEmpty == true)
}

@Test func timelineIdentificaOrigemDosTrechosReordenadosAceleradosEDuplicados() {
    let fast = TimeRange(start: 6, end: 10, speed: 2)
    let clips = FocaCommand.timelineClips(Edits(keep: [fast, TimeRange(start: 2, end: 3), fast], zoom: []))
    #expect(clips.compactMap { $0["start"] as? Double } == [0, 2, 3])
    #expect(clips.compactMap { $0["end"] as? Double } == [2, 3, 5])
    #expect(clips.compactMap { $0["originalStart"] as? Double } == [6, 2, 6])
    #expect(clips.compactMap { $0["originalEnd"] as? Double } == [10, 3, 10])
}

private let blankEdits = Edits(keep: [TimeRange(start: 0, end: 5), TimeRange(start: 6, end: 9)], zoom: [])

@Test func setTrocaOValorNoCaminhoDoEditsJson() throws {
    let after = try FocaCommand.setting(blankEdits, [("frame.blur", "2.4"), ("cursor.tilts", "false"), ("frame.spacing.top", "0.5")])
    #expect(after.frame.blur == 2.4)
    #expect(after.cursor.tilts == false)
    #expect(after.frame.spacing.top == 0.5)
    #expect(FocaCommand.stored(after, "frame.blur") as? Double == 2.4)
}

@Test func setPrendeOValorNosLimitesDoDecoder() throws {
    let after = try FocaCommand.setting(blankEdits, [("cursor.clickSize", "9")])
    #expect(after.cursor.clickSize == 2)
    #expect(FocaCommand.stored(after, "cursor.clickSize") as? Double == 2)
}

@Test func setAceitaTextoSemAspasEIndiceDeLista() throws {
    let after = try FocaCommand.setting(blankEdits, [("cursor.clickStyle", "ripple"), ("keep[1].transition", "dissolve")])
    #expect(after.cursor.clickStyle == .ripple)
    #expect(after.keep[1].transition == .dissolve)
    #expect(try FocaCommand.setting(blankEdits, [("cursor.clickColor", "#FF0000")]).cursor.clickColor == "#FF0000")
}

@Test func setDizQueAsOpcoesQueSairamDasTeclasNaoExistemMais() {
    for path in ["keystrokes.display", "keystrokes.applyModifiers"] {
        #expect { try FocaCommand.setting(blankEdits, [(path, "allKeys")]) } throws: { "\($0)".contains("não existe mais") }
    }
}

@Test func setRecusaCaminhoQueNaoExisteOuTemComandoProprio() {
    for path in ["frame.blurr", "keep[9].transition", "captions.size", "cursor..size", "frame.aspect", "keep[0].start", "keep[0].speed",
                 "zoom[0].scale", "sounds[0].volume", "zoomScale"] {
        #expect(throws: FocaError.self, "\(path)") { try FocaCommand.setting(blankEdits, [(path, "1")]) }
    }
    #expect(throws: FocaError.self) { try FocaCommand.setting(blankEdits, [("cursor.size", "grande")]) }
}

@Test func setRecusaOQueSaiuDaCameraComOCaminhoNovo() throws {
    for (path, value, hint) in [("camera.show", "cameraAndAura", "camera.look"), ("camera.corner", "topLeft", "camera.position"),
                                ("camera.shape", "roundedRect", "square")] {
        #expect { try FocaCommand.setting(blankEdits, [(path, value)]) } throws: { "\($0)".contains(hint) }
    }
    #expect(throws: FocaError.self) { try FocaCommand.setting(blankEdits, [("camera.look", "aura")]) }  // opção que não existe
    let after = try FocaCommand.setting(blankEdits, [("camera.look", "orb"), ("camera.position", "topCenter"), ("camera.shape", "wide"),
                                                     ("camera.crop.left", "0.2")])
    #expect(after.camera.look == .orb && after.camera.position == .topCenter && after.camera.shape == .wide && after.camera.crop.left == 0.2)
}

@Test func corDoFundoVemEmMaiusculasComOuSemOJogoDaVelha() throws {
    #expect(try FocaCommand.hexColor("#ff00aa") == "#FF00AA")
    #expect(try FocaCommand.hexColor("00ff00") == "#00FF00")
    for bad in ["#FFF", "vermelho", "#GG0000", "#FF00000"] { #expect(throws: FocaError.self) { try FocaCommand.hexColor(bad) } }
}

@Test func fundoPeloComandoGuardaNaGaleriaEValidaOQueRecebe() async throws {
    let library = FileManager.default.temporaryDirectory.appending(path: "foca-fundo-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: library) }
    #expect(try await FocaCommand.background(["color", "#abcdef"], in: library) == .color("#ABCDEF"))
    #expect(try await FocaCommand.background(["gradient", "#000000", "ffffff", "--angle", "90"], in: library) == .custom(["#000000", "#FFFFFF"], angle: 90))
    #expect(try await FocaCommand.background(["gradient", "#000000", "#FFFFFF"], in: library) == .custom(["#000000", "#FFFFFF"], angle: 135))
    #expect(BackgroundGallery.colors(in: library) == ["#ABCDEF"])
    #expect(BackgroundGallery.gradients(in: library).count == 2)
    for bad in [["gradient", "#000000"], ["gradient", "#111111", "#222222", "#333333", "#444444", "#555555", "#666666"],
                ["color"], ["image", "/não/existe.png"], ["rosa", "#FFFFFF"]] {
        await #expect(throws: FocaError.self) { try await FocaCommand.background(bad, in: library) }
    }
    try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
    let notImage = library.appending(path: "texto.png")
    try Data("não sou imagem".utf8).write(to: notImage)
    await #expect(throws: FocaError.self) { try await FocaCommand.background(["image", notImage.path], in: library) }
    await #expect(throws: FocaError.self) { try await FocaCommand.background(["video", notImage.path], in: library) }
}

/// Tudo o que o inspetor ajusta fica no edits.json: um campo novo sem linha no guia do `foca` é um controle que a IA não acha.
@Test func guiaDoFocaFalaDeTodoCampoDoVisual() throws {
    let guide = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../docs/comando-foca.md"),
                           encoding: .utf8)
    let edits = try JSONSerialization.jsonObject(with: JSONEncoder.foca.encode(Edits(keep: [], zoom: []))) as? [String: Any] ?? [:]
    func keys(_ node: Any, _ path: String) -> [(String, String)] {
        guard let object = node as? [String: Any], path != "frame.background." else { return [] }  // as formas do fundo: `foca background`
        return object.flatMap { [($0.key, path + $0.key)] + keys($0.value, path + $0.key + ".") }
    }
    let missing = ["frame", "cursor", "camera", "keystrokes", "audio", "export"].flatMap { keys(edits[$0] ?? [:], $0 + ".") }
        .filter { key, _ in !["`\(key)`", ".\(key)`", "`\(key).", ".\(key).", ".\(key),", "`\(key)\""].contains(where: guide.contains) }
        .map(\.1)
    #expect(missing.isEmpty, "Campos sem linha em docs/comando-foca.md: \(missing.sorted())")
}

/// O texto em português é a chave do Localizable.xcstrings (`make strings` o atualiza); toda chave viva precisa de tradução nos outros idiomas.
/// Chave que não é texto (`shouldTranslate: false`) ou que sumiu do código (`stale`) fica de fora.
@Test
func todaChaveDoCatalogoTemTraducaoNosIdiomas() throws {
    let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Localizable.xcstrings")
    let catalog = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let strings = try #require(catalog["strings"] as? [String: [String: Any]])
    var missing: [String] = []
    for (key, entry) in strings where entry["extractionState"] as? String != "stale" && entry["shouldTranslate"] as? Bool != false {
        for language in ["en", "zh-Hans", "es", "fr"] {
            let localization = (entry["localizations"] as? [String: [String: Any]])?[language]
            let value = (localization?["stringUnit"] as? [String: Any])?["value"] as? String ?? ""
            if value.isEmpty, localization?["variations"] == nil { missing.append("\(language): \(key)") }
        }
    }
    #expect(missing.isEmpty, "Sem tradução (\(missing.count)): \(missing.sorted().prefix(20))")
}

/// O seletor de idioma dos Ajustes oferece exatamente os idiomas que o app declara ter (`CFBundleLocalizations`).
@Test func seletorDeIdiomaTemOsIdiomasDoInfoPlist() throws {
    let plist = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Info.plist")
    let info = try #require(NSDictionary(contentsOf: plist) as? [String: Any])
    let declared = try #require(info["CFBundleLocalizations"] as? [String])
    #expect(Set(AppLanguage.all.map(\.code)) == Set(declared))
    #expect(info["CFBundleDevelopmentRegion"] as? String == "en")
}

/// Sistema deixa o app seguir o macOS (sem aparência fixa); um valor guardado que não existe cai em Sistema.
@Test func aparenciaDaCadaOpcaoEValorDesconhecidoCaiEmSistema() {
    #expect(AppAppearance.system.name == nil)
    #expect(AppAppearance.light.name == .aqua)
    #expect(AppAppearance.dark.name == .darkAqua)
    #expect(AppAppearance(stored: "dark") == .dark)
    #expect(AppAppearance(stored: "roxo") == .system)
    #expect(AppAppearance(stored: nil) == .system)
}

// MARK: Atualização

@Test func versoesSaoComparadasPorNumeroEIgnoramOV() {
    #expect(Release.isNewer("1.10.0", than: "1.9.2"))
    #expect(!Release.isNewer("1.9.2", than: "1.10.0"))
    #expect(Release.isNewer("v0.2.0", than: "0.1.9"))
    #expect(Release.isNewer("1.0.1", than: "1.0"))
    #expect(!Release.isNewer("1.0.0", than: "1.0"))  // o que falta vale 0
    #expect(!Release.isNewer("1.2.3", than: "1.2.3"))
}

@Test func releaseDoGitHubVemDaTag() throws {
    // Só os campos usados da resposta de /releases/latest; o resto vem junto e é ignorado.
    let json = Data(#"{"url":"https://api.github.com/repos/rafaelcesartec/foca/releases/1","tag_name":"v1.4.0","published_at":"2026-11-27T12:00:00Z","html_url":"https://github.com/rafaelcesartec/foca/releases/tag/v1.4.0","body":"Novidades","assets":[]}"#.utf8)
    let release = try Release(json: json)
    #expect(release.version == "1.4.0")
    #expect(release.asset("Foca.zip").absoluteString == "https://github.com/rafaelcesartec/foca/releases/download/v1.4.0/Foca.zip")
    #expect(throws: (any Error).self) { try Release(json: Data("{}".utf8)) }
}

@Test func canalDeTesteEscolheAMaiorVersaoDaListaEmQualquerOrdem() throws {
    // /releases traz as de pré-lançamento e não vem em ordem de versão.
    // Uma Release sem tag de versão no mesmo repositório não conta: sem o filtro, ela viraria a versão 0 ou passaria na frente.
    let json = Data(#"[{"tag_name":"nightly","prerelease":true,"published_at":"2026-11-29T12:00:00Z"},{"tag_name":"v0.2.9","prerelease":false,"published_at":"2026-11-27T12:00:00Z"},{"tag_name":"v0.2.10","prerelease":true,"published_at":"2026-11-28T12:00:00Z"},{"tag_name":"v0.2.5","prerelease":false,"published_at":"2026-11-20T12:00:00Z"}]"#.utf8)
    #expect(try Release.newest(json: json).version == "0.2.10")
    #expect(throws: (any Error).self) { try Release.newest(json: Data("[]".utf8)) }
    #expect(throws: (any Error).self) { try Release.newest(json: Data(#"[{"tag_name":"nightly","published_at":"2026-11-29T12:00:00Z"}]"#.utf8)) }
}

@Test func zipEASomaDaAtualizacaoVemDaTagDaVersao() throws {
    let release = try Release(json: Data(#"{"tag_name":"v1.4.0","published_at":"2026-11-27T12:00:00Z"}"#.utf8))
    #expect(release.asset("Foca.zip").absoluteString == "https://github.com/rafaelcesartec/foca/releases/download/v1.4.0/Foca.zip")
    #expect(release.asset("Foca.zip.sha256").absoluteString == "https://github.com/rafaelcesartec/foca/releases/download/v1.4.0/Foca.zip.sha256")
}

@Test func perguntaDeAtualizarSoUmaVezComJanelaESemGravar() {
    #expect(Updater.asks(manual: false, asked: false, hasWindow: true, busy: false))
    #expect(!Updater.asks(manual: false, asked: true, hasWindow: true, busy: false))   // já perguntou nesta execução: sobra o botão
    #expect(!Updater.asks(manual: false, asked: false, hasWindow: false, busy: false))  // só na barra de menus
    #expect(!Updater.asks(manual: false, asked: false, hasWindow: true, busy: true))    // nunca no meio de uma gravação
    #expect(Updater.asks(manual: true, asked: true, hasWindow: false, busy: true))      // a pessoa mandou procurar
}

@Test func canalDeAtualizacaoVemDaChaveDoInfoPlist() {
    #expect(UpdateChannel(info: ["FocaUpdates": "stable"]) == .stable)
    #expect(UpdateChannel(info: ["FocaUpdates": "aurora"]) == nil)  // o canal antigo deixou de existir
    // O build local não tem a chave: nunca procura.
    #expect(UpdateChannel(info: ["CFBundleIdentifier": "app.foca.Foca.dev"]) == nil)
    #expect(UpdateChannel(info: ["FocaUpdates": "beta"]) == nil)
    #expect(UpdateChannel(info: nil) == nil)
}

@Test func atualizacaoAssinadaSemOCertificadoDoTimeEhRecusada() throws {
    // O ataque: um app com o identificador do Foca, assinado sem certificado (ad-hoc), como qualquer um faz.
    let app = FileManager.default.temporaryDirectory.appending(path: "foca-falso-\(UUID().uuidString).app")
    defer { try? FileManager.default.removeItem(at: app) }
    let macOS = app.appending(path: "Contents/MacOS")
    try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: URL(filePath: "/usr/bin/true"), to: macOS.appending(path: "Foca"))
    let info: [String: Any] = ["CFBundleIdentifier": "app.foca.Foca", "CFBundleExecutable": "Foca", "CFBundlePackageType": "APPL"]
    try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: app.appending(path: "Contents/Info.plist"))
    let sign = try Process.run(URL(filePath: "/usr/bin/codesign"), arguments: ["--force", "--sign", "-", app.path])
    sign.waitUntilExit()
    #expect(sign.terminationStatus == 0)
    #expect(!Updater.hasValidSignature(app, identifier: "app.foca.Foca"))
    // O Foca instalado, quando existe, é do time e passa: a regra não barra a atualização de verdade.
    let installed = URL(filePath: "/Applications/Foca.app")
    if FileManager.default.fileExists(atPath: installed.path) {
        #expect(Updater.hasValidSignature(installed, identifier: "app.foca.Foca"))
    }
}

@Test func somaSha256ConfereComOuSemONomeDoArquivo() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "foca-sha-\(UUID().uuidString)")
    try Data("abc".utf8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let abc = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    #expect(try Release.sha256(of: file) == abc)
    #expect(try Release.checksumMatches(file: file, expected: abc + "\n"))
    #expect(try Release.checksumMatches(file: file, expected: abc.uppercased() + "  Foca.zip\n"))
    #expect(try !Release.checksumMatches(file: file, expected: String(abc.reversed())))
    #expect(try !Release.checksumMatches(file: file, expected: ""))
}

@Test func versaoEAjudaSaoComandoMasAsOpcoesDoFinderAbremOApp() {
    for comando in ["-v", "--version", "version", "-h", "--help", "list"] { #expect(FocaCommand.isCommand(comando)) }
    for app in [nil, "-psn_0_12345", "-NSDocumentRevisionsDebugMode"] { #expect(!FocaCommand.isCommand(app)) }
    #expect(FocaCommand.versionLine(["CFBundleShortVersionString": "0.2.1", "CFBundleVersion": "250"]) == "foca 0.2.1")
    #expect(FocaCommand.versionLine(nil) == "foca ?")
}

@MainActor
@Test func comandoCaptionsStyleTrocaOEstiloDeUmaLegendaAntiga() throws {
    let project = Project(folder: FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).foca"))
    try FileManager.default.createDirectory(at: project.folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: project.folder) }
    let info = RecordingInfo(createdAt: .now, duration: 10, pixelWidth: 2560, pixelHeight: 1600, pixelsPerPoint: 2,
                             hasSystemAudio: false, hasMicrophone: true, hasCamera: false, cursors: [])
    // Um edits.json de antes dos estilos: a legenda sem cor da letra, caixa nem fonte.
    let old = #"{"keep":[{"start":0,"end":10}],"zoom":[],"captions":{"spoken":"pt-BR","tracks":{"pt-BR":[{"start":1,"end":2,"text":"oi"}]}}}"#
    try Data(old.utf8).write(to: project.editsURL)
    let edits = try project.loadEdits(info: info, events: [])
    let (preset, inverted) = try FocaCommand.captionPreset(["x", "style", "box", "inverted"], edits: edits)
    try FocaCommand.save(project, edits, events: [], info: info) { $0.captions?.apply(preset, inverted: inverted) }
    let saved = try project.loadEdits(info: info, events: []).captions
    #expect(saved?.preset == .box && saved?.inverted == true)
    #expect(try FocaCommand.captionPreset(["x", "style", "classic"], edits: edits) == (.classic, false))
    #expect(throws: FocaError.self) { try FocaCommand.captionPreset(["x", "style", "neon"], edits: edits) }
    #expect(throws: FocaError.self) { try FocaCommand.captionPreset(["x", "style", "box", "ao-contrario"], edits: edits) }
    #expect(throws: FocaError.self) { try FocaCommand.captionPreset(["x", "style", "classic"], edits: Edits(keep: [], zoom: [])) }
    // Os campos novos também mudam pelo `foca set`, num edits.json antigo.
    let after = try FocaCommand.setting(edits, [("captions.hasBox", "true"), ("captions.textColor", "#111111")])
    #expect(after.captions?.hasBox == true && after.captions?.textColor == "#111111")
}

/// A mensagem do erro que `body` joga; vazia se não jogou.
private func failure(_ body: () throws -> Any) -> String {
    do { _ = try body(); return "" } catch { return error.localizedDescription }
}

@Test func comandoSetValidaOsCamposNovosDaLegenda() throws {
    var edits = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [])
    edits.captions?.serif = true
    var after = try FocaCommand.setting(edits, [("captions.weight", "heavy"), ("captions.uppercase", "true"), ("captions.highlightBox", "true"),
                                                ("captions.font", "helvetica"), ("captions.strokeColor", "00ff00"), ("captions.boxColor", "#ff000080")])
    let captions = try #require(after.captions)
    #expect(captions.weight == .heavy && captions.uppercase && captions.highlightBox)
    // A família com o nome certo, e sem o serif, como o seletor do editor; a cor como o seletor grava.
    #expect(captions.font == "Helvetica" && !captions.serif && captions.strokeColor == "#00FF00" && captions.boxColor == "#FF000080")
    #expect(FocaCommand.stored(after, "captions.font") as? String == "Helvetica")
    // `null` volta ao automático; já automático, o caminho "não existe ou já vale".
    after = try FocaCommand.setting(after, [("captions.font", "null"), ("captions.strokeColor", "null")])
    #expect(after.captions?.font == nil && after.captions?.strokeColor == nil)
    #expect(failure { try FocaCommand.setting(after, [("captions.font", "null")]) }.contains("já vale null"))
    // O que o desenho trocaria calado pelo padrão é erro que diz o que vale.
    #expect(failure { try FocaCommand.setting(edits, [("captions.weight", "bold")]) } == "Peso inválido: bold. Use regular, semibold, heavy.")
    #expect(failure { try FocaCommand.setting(edits, [("captions.strokeColor", "verde")]) }.contains("null para a borda automática"))
    #expect(failure { try FocaCommand.setting(edits, [("captions.textColor", "#FFF")]) }.contains("Use #RRGGBB ou #RRGGBBAA"))
    #expect(failure { try FocaCommand.setting(edits, [("captions.font", "Fonte Que Não Existe")]) }.contains("não está instalada"))
    #expect(failure { try FocaCommand.setting(edits, [("captions.uppercase", "sim")]) }.contains("não serve para captions.uppercase"))
    // "#ffffff" seria um visual próprio, não a Clássica.
    #expect(try FocaCommand.setting(edits, [("captions.textColor", "#ffffff")]).captions?.textColor == "#FFFFFF")
}

@Test func comandoGuardaListaAplicaETiraEstilosDeLegendaDaGaleria() throws {
    let library = FileManager.default.temporaryDirectory.appending(path: "foca-legenda-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: library) }
    var edits = Edits(keep: [TimeRange(start: 0, end: 10)], zoom: [])
    edits.captions = Captions(spoken: "pt-BR", lines: [])
    let style = { (rest: [String], edits: Edits) in try FocaCommand.captionStyle(["x", "style"] + rest, edits: edits, in: library) }
    // Um fixo não entra na galeria, e com ela vazia não há estilo 1.
    #expect(failure { try style(["add"], edits) }.contains("estilo fixo"))
    #expect(failure { try style(["1"], edits) }.contains("Ela está vazia"))
    // Guardar limpa o campo que o desenho ignora (a cor da caixa sem caixa) e deixa o visual limpo na gravação.
    var mine = try FocaCommand.setting(edits, [("captions.uppercase", "true"), ("captions.boxColor", "#FF0000")])
    mine = try style(["add"], mine)
    var look = Captions.Look(uppercase: true)
    #expect(mine.captions?.look == look && CaptionGallery.styles(in: library) == [look])
    #expect(FocaCommand.captionStyleFields(try #require(mine.captions), in: library)["style"] as? Int == 1)
    // Um visual fora da galeria é `custom`, com o visual; um fixo responde como antes.
    var loose = try #require(mine.captions)
    loose.weight = .heavy
    #expect(FocaCommand.captionStyleFields(loose, in: library)["style"] as? String == "custom")
    #expect(FocaCommand.captionStyleFields(loose, in: library)["look"] as? [String: Any] != nil)
    let classic = try #require(try style(["box", "inverted"], mine).captions)
    #expect(classic.look == Captions.look(.box, inverted: true))  // o fixo traz o visual inteiro de volta: sem as maiúsculas
    #expect(FocaCommand.captionStyleFields(classic, in: library)["style"] as? String == "box")
    // Aplicar pelo número, como o "Estilo 2" do editor; a lista pula um igual a um fixo escrito à mão.
    look.weight = .heavy
    try CaptionGallery.add(Captions.look(.classic, inverted: true), in: library)
    try CaptionGallery.add(look, in: library)
    #expect(try style(["2"], edits).captions?.look == look)
    #expect(failure { try style(["3"], edits) }.contains("Vai de 1 a 2"))
    #expect(try FocaCommand.captionStyles([], in: library).map { $0["style"] as? Int } == [1, 2])
    // Tirar da galeria não muda a gravação; os números andam.
    let left = try FocaCommand.captionStyles(["remove", "1"], in: library)
    #expect(left.count == 1 && left[0]["style"] as? Int == 1 && CaptionGallery.styles(in: library).contains(look))
    #expect(mine.captions?.uppercase == true)
    #expect(throws: FocaError.self) { try FocaCommand.captionStyles(["remove", "5"], in: library) }
    #expect(throws: FocaError.self) { try FocaCommand.captionStyles(["apagar", "1"], in: library) }
}

@Test func aceiteDosDadosDeUsoTemTresEstados() throws {
    let defaults = try #require(UserDefaults(suiteName: "foca.teste.aceite"))
    defaults.removePersistentDomain(forName: "foca.teste.aceite")
    #expect(Telemetry.sharesUsage(defaults: defaults) == nil)  // nunca perguntado
    defaults.set(true, forKey: SettingsKey.sharesUsage)
    #expect(Telemetry.sharesUsage(defaults: defaults) == true)
    defaults.set(false, forKey: SettingsKey.sharesUsage)
    #expect(Telemetry.sharesUsage(defaults: defaults) == false)
    defaults.removePersistentDomain(forName: "foca.teste.aceite")
}

@Test func limpezaTrocaAPastaPessoalPorTilEMantemOsCaminhosDoSistema() {
    let home = "/Users/rafa"
    #expect(Telemetry.scrubbed("/Users/alguem/Applications/Foca.app/Contents/MacOS/Foca", home: home) == "~/Applications/Foca.app/Contents/MacOS/Foca")
    #expect(Telemetry.scrubbed("/Users/rafa/Filmes/Foca", home: home) == "~/Filmes/Foca")
    #expect(Telemetry.scrubbed("/var/home/rafa/x", home: "/var/home/rafa") == "~/x")  // pasta pessoal fora de /Users
    #expect(Telemetry.scrubbed("/System/Library/Frameworks/AppKit.framework/AppKit", home: home) == "/System/Library/Frameworks/AppKit.framework/AppKit")
    #expect(Telemetry.scrubbed("/Applications/Foca.app/Contents/MacOS/Foca", home: home) == "/Applications/Foca.app/Contents/MacOS/Foca")
}

@Test func cpuEmPorcentagemEntreDuasAmostras() {
    #expect(Telemetry.cpuPercent(used: 2.5, elapsed: 5) == 50)
    #expect(Telemetry.cpuPercent(used: 10, elapsed: 5) == 200)  // dois núcleos cheios
    #expect(Telemetry.cpuPercent(used: 1, elapsed: 0) == 0)
    #expect(Telemetry.cpuPercent(used: -1, elapsed: 5) == 0)
}

@Test func gravacaoVenceExportacaoQueVenceEdicao() {
    #expect(Telemetry.activity(recording: true, exporting: true, editing: true) == .recording)
    #expect(Telemetry.activity(recording: false, exporting: true, editing: true) == .exporting)
    #expect(Telemetry.activity(recording: false, exporting: false, editing: true) == .editing)
    #expect(Telemetry.activity(recording: false, exporting: false, editing: false) == .idle)
}

@Test func gravacaoPeloComandoUsaSoAJanelaPedidaPorPadrao() throws {
    guard case .start(let config) = try RecordCommand(["start", "--window", "42"]) else {
        Issue.record("Esperava uma gravação")
        return
    }
    #expect(config == RecordingConfig(target: .window(42), systemAudio: false, countdown: 0))
    let screens = CaptureSources(displays: [.init(id: 42, name: "Monitor", width: 800, height: 600)])
    #expect(throws: FocaError.self) { try RecordCommand.validate(config, sources: screens) }
    try RecordCommand.validate(config, sources: .init(windows: [.init(id: 42, app: "Code", title: "Demo")]))
}

@Test func qualidadeMaximaDoAgenteValeParaTelaEJanela() throws {
    for target in ["--display", "--window"] {
        guard case .start(let config) = try RecordCommand(["start", target, "42", "--maximum-quality", "on"]) else {
            Issue.record("Esperava uma gravação")
            return
        }
        #expect(config.maximumQuality)
    }
    #expect(throws: FocaError.self) { try RecordCommand(["start", "--window", "42", "--maximum-quality", "talvez"]) }
    #expect(throws: FocaError.self) { try RecordCommand(["start", "--camera-only", "cam", "--maximum-quality", "on"]) }
    let values = try SettingsCommand.changes(["set", "maximumQuality", "on"], sources: .init())
    #expect(values[SettingsKey.maximumQuality] as? Bool == true)
}

@Test func gravacaoPeloComandoExigeOsDispositivosExatos() throws {
    let args = ["start", "--countdown", "3", "--display", "7", "--system-audio", "on", "--camera", "cam", "--microphone", "mic"]
    guard case .start(let config) = try RecordCommand(args) else {
        Issue.record("Esperava uma gravação")
        return
    }
    #expect(config == RecordingConfig(target: .display(7), systemAudio: true, microphone: "mic", camera: "cam", countdown: 3))
    var sources = CaptureSources(displays: [.init(id: 7, name: "Monitor", width: 800, height: 600)],
                                 microphones: [.init(id: "outro", name: "Outro")])
    #expect(throws: FocaError.self) { try RecordCommand.validate(config, sources: sources) }
    sources.cameras = [.init(id: "cam", name: "Câmera")]
    #expect(throws: FocaError.self) { try RecordCommand.validate(config, sources: sources) }
    sources.microphones.append(.init(id: "mic", name: "Microfone"))
    try RecordCommand.validate(config, sources: sources)
}

@Test func comandoDeGravacaoRecusaAmbiguidadeEExigeSessaoParaAlterar() throws {
    let id = UUID()
    for args in [[], ["start"], ["start", "--window", "0"], ["start", "--display", "-1"],
                 ["start", "--window", "1", "--display", "2"], ["start", "--window", "1", "--window", "2"],
                 ["start", "--display", "1", "--countdown", "2"], ["start", "--window", "1", "--camera"],
                 ["start", "--window", "1", "--system-audio", "sim"], ["stop"], ["pause", "last"],
                 ["preview", id.uuidString, "a.mov"], ["resume", id.uuidString, "--discard"], ["cancel", id.uuidString, "sim"]] {
        #expect(throws: FocaError.self) { try RecordCommand(args) }
    }
    guard case .cancel(let session, let discard) = try RecordCommand(["cancel", id.uuidString, "--discard"]) else {
        Issue.record("Esperava cancelamento com confirmação")
        return
    }
    #expect(session == id && discard)
}

@Test func comandoDeMarcacaoExigeSessaoETexto() throws {
    let id = UUID()
    guard case .mark(let session, let text) = try RecordCommand(["mark", id.uuidString, "  Exibir resultado  "]) else {
        Issue.record("Esperava uma marcação")
        return
    }
    #expect(id == session && text == "Exibir resultado")
    for args in [["mark", "last", "A"], ["mark", id.uuidString, "   "], ["mark", id.uuidString, "A\nB"],
                 ["mark", id.uuidString, String(repeating: "ç", count: 81)]] {
        #expect(throws: FocaError.self) { try RecordCommand(args) }
    }
}

@Test func comandoDeProjetoExigeIdDaBibliotecaEConfirmacaoParaOLixo() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let project = try Project.create(in: folder)
    let id = project.name
    let trash = try ProjectCommand(["trash", id, "--confirm"])
    for args in [["trash", id], ["trash", id, "--yes"], ["trash", "last", "--confirm"],
                 ["trash", project.folder.path, "--confirm"], ["trash", id, "--confirm", id], ["close", "last"]] {
        #expect(throws: FocaError.self) { try ProjectCommand(args) }
    }
    #expect(throws: FocaError.self) { try trash.resolve(in: folder, open: nil) }
    let info = RecordingInfo(createdAt: .now, duration: 5, pixelWidth: 800, pixelHeight: 600, pixelsPerPoint: 1,
                             hasSystemAudio: false, hasMicrophone: false, hasCamera: false, cursors: [])
    try project.save(info)
    #expect(try trash.resolve(in: folder, open: nil) == project)
    let link = folder.appending(path: "atalho.foca")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: project.folder)
    #expect(throws: FocaError.self) { try trash.resolve(in: folder, open: link) }
    #expect(throws: FocaError.self) { try ProjectCommand(["trash", "atalho", "--confirm"]).resolve(in: folder, open: nil) }
    #expect(throws: FocaError.self) { try ProjectCommand(["duplicate", id]).resolve(in: folder, open: project.folder) }
    #expect(throws: FocaError.self) { try ProjectCommand(["close", id]).resolve(in: folder, open: nil) }
    #expect(try ProjectCommand(["close", id]).resolve(in: folder, open: project.folder) == project)
    try Data().write(to: project.partialInfoURL)
    #expect(throws: FocaError.self) { try trash.resolve(in: folder, open: nil) }
}

@Test func listaAceitaFiltrosDaBibliotecaERecusaOpcaoRepetida() throws {
    let items = ["Conta B", "Conta A", "Outro"].map { (name: String) in
        Foca.LibraryItem(project: Project(folder: URL(filePath: "/tmp/\(name).foca")), info: nil,
                         entry: LibraryEntry(title: name), editedAt: .now)
    }
    let args = ["--search", "conta", "--sort", "name", "--period", "week"]
    #expect(try Foca.LibraryItem.list(items, options: args).map(\.entry.title) == ["Conta A", "Conta B"])
    #expect(try Foca.LibraryItem.list(items, options: args + ["--reverse"]).map(\.entry.title) == ["Conta B", "Conta A"])
    for bad in [["--sort"], ["--sort", "abc"], ["--period", "ontem"], ["--reverse", "--reverse"]] {
        #expect(throws: FocaError.self) { try Foca.LibraryItem.list(items, options: bad) }
    }
}

@Test func ajustesDoAgenteRespeitamAsFontesEValidamAntesDeGravar() throws {
    let suite = "foca.tests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let sources = CaptureSources(windows: [.init(id: 42, app: "Code", title: "Demo")],
                                 microphones: [.init(id: "mic", name: "Mic")], cameras: [.init(id: "cam", name: "Cam")])
    func settings(_ args: [String]) throws -> [String: Any] {
        try SettingsCommand.changes(["set"] + args, sources: sources, defaults: defaults)
    }
    let values = try settings(["recordsMac", "off", "camera", "cam", "countdown", "5", "lastTarget", "window:42"])
    #expect(values[SettingsKey.cameraOn] as? Bool == true)
    #expect(values[SettingsKey.recordsMac] as? Bool == false)
    #expect(values[SettingsKey.lastTarget] as? String == "window:42")
    #expect(values[SettingsKey.countdown] as? Int == 5)
    for bad in [["countdown", "3", "camera", "missing"], ["recordsMac", "off", "cameraOn", "off"], ["countdown", "7"],
                ["cameraOn", "on", "cameraOn", "off"], ["appearance", "blue"], ["lastTarget", "display:42"],
                ["microphoneOn", "yes"], ["sharesUsage", "on"], ["confirmTrash", "off"], ["recordingsFolder", "/tmp"]] {
        #expect(throws: FocaError.self) { try settings(bad) }
    }
    #expect(defaults.persistentDomain(forName: suite)?.isEmpty != false)
    for (key, value) in values { defaults.set(value, forKey: key) }
    let config = Settings.config(for: .window(42), sources: sources, defaults: defaults)
    #expect(config.target == .camera && config.camera == "cam" && config.countdown == 5 && !config.systemAudio)
    #expect(try settings(["cameraOn", "off"])[SettingsKey.recordsMac] as? Bool == true)
    #expect(try settings(["microphone", "default"])[SettingsKey.microphone] as? String == "")
    #expect(throws: FocaError.self) { try SettingsCommand.changes(["set", "recordsMac", "off"], sources: .init()) }
}

@Test func comandoGravaSoCameraOuTelaComEspelhoSemMisturarAlvos() throws {
    let sources = CaptureSources(cameras: [.init(id: "cam", name: "Cam")])
    guard case .start(let camera) = try RecordCommand(["start", "--camera-only", "cam", "--mirror", "off"]),
          case .start(let display) = try RecordCommand(["start", "--display", "3", "--show-foca", "on", "--camera", "cam", "--mirror", "on"]) else {
        Issue.record("Esperava uma gravação")
        return
    }
    try RecordCommand.validate(camera, sources: sources)
    #expect(camera.target == .camera && camera.camera == "cam" && camera.showsMirror == false && !camera.systemAudio)
    #expect(display.showsOwnApp && display.showsMirror == true && display.target == .display(3))
    for args in [["--camera-only", "cam", "--display", "3"], ["--camera-only", "cam", "--camera", "cam"],
                 ["--camera-only", "cam", "--system-audio", "on"], ["--window", "3", "--show-foca", "on"],
                 ["--display", "3", "--mirror", "on"]] {
        #expect(throws: FocaError.self) { try RecordCommand(["start"] + args) }
    }
}

@Test func estilosDoAgenteExigemConfirmacaoEPreservamIdentidade() throws {
    var book = StyleBook()
    var edits = Edits(keep: [TimeRange(start: 0, end: 3)], zoom: [])
    func run(_ args: [String]) throws { try StyleCommand.change(&book, args: args) { _ in edits } }
    try run(["save", "gravacao", "Demo"])
    let id = try #require(book.styles.first?.id.uuidString)
    try run(["default", id])
    try run(["rename", id, "Relatório"])
    #expect(book.newVideoStyle?.name == "Relatório")
    #expect(throws: FocaError.self) { try run(["save", "gravacao", "Relatório"]) }
    #expect(throws: FocaError.self) { try run(["replace", id, "gravacao"]) }
    #expect(throws: FocaError.self) { try run(["remove", id]) }
    edits.cursor.size = 2
    try run(["replace", id, "gravacao", "--confirm"])
    #expect(book.newVideoStyle?.cursor.size == 2 && book.newVideoStyle?.name == "Relatório")
    try run(["remove", id, "--confirm"])
    #expect(book.styles.isEmpty && book.forNewVideos == nil)
}

@Test func roteiroMostraTemposOriginaisDeCadaCopiaMesmoSemLegenda() throws {
    var edits = Edits(keep: [TimeRange(start: 6, end: 10, speed: 2), TimeRange(start: 6, end: 10)], zoom: [])
    edits.markers = [8]
    let events = [InputEvent(t: 8.5, x: 0.5, y: 0.25, kind: .down)]
    let result = FocaCommand.narration(edits, events: events, marks: [RecordingMark(t: 8, text: "Abrir")])
    let scenes = try #require(result["scenes"] as? [[String: Any]])
    #expect(scenes.compactMap { $0["start"] as? Double } == [0, 1, 2, 4])
    #expect(scenes.compactMap { $0["mark"] as? String } == ["Abrir", "Abrir"])
    #expect(scenes.compactMap { $0["originalStart"] as? Double } == [6, 8, 6, 8])
    #expect(scenes.compactMap { ($0["clicks"] as? [[String: Double]])?.first?["t"] } == [1.25, 4.5])
    #expect(JSONSerialization.isValidJSONObject(result))
}

@Test func frasePertoDaMarcaPertenceACenaEmQueMaisTempoAparece() throws {
    var edits = Edits(keep: [TimeRange(start: 0, end: 6)], zoom: [])
    edits.markers = [3]
    edits.captions = Captions(spoken: "pt-BR", lines: [Caption(start: 2.95, end: 5, text: "Resultado")])
    let result = FocaCommand.narration(edits, events: [], marks: [])
    let scenes = try #require(result["scenes"] as? [[String: Any]])
    #expect(scenes.compactMap { $0["text"] as? String } == ["", "Resultado"])
}

@Test func previaDaBarraRespeitaSoACameraEAusenciaDoAparelho() throws {
    let name = "foca.tests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    #expect(Settings.inputs(defaults: defaults, hasCamera: true).mac)
    defaults.set(false, forKey: SettingsKey.recordsMac)
    defaults.set(true, forKey: SettingsKey.cameraOn)
    #expect(!Settings.inputs(defaults: defaults, hasCamera: true).mac)
    #expect(Settings.inputs(defaults: defaults, hasCamera: false).mac)
}

@Test func buscaDeJanelasEncontraAppOuTituloIgnorandoAcentos() {
    for query in ["", "  ", "  T3 ", "GRAVACAO"] {
        #expect(SourcePickerView.matches(query, app: "T3 Code", title: "Gravação no Mac"))
    }
    #expect(!SourcePickerView.matches("Outra", app: "T3 Code", title: "Gravação no Mac"))
}

@Test func painelIdentificaAJanelaPeloIdMesmoComTitulosIguais() {
    let sources = CaptureSources(displays: [.init(id: 8, name: "Monitor", width: 1536, height: 960)],
                                 windows: [.init(id: 5, app: "Editor", title: "Aula"),
                                           .init(id: 7, app: "Navegador", title: "Aula")])
    #expect(sources.details(for: .window(7)).name == "Navegador")
    #expect(sources.details(for: .display(8)).subtitle == "1536 × 960")
    #expect(sources.details(for: .window(6)).subtitle.isEmpty)
}

@Test func comandoMarkerPoeNomeiaETira() throws {
    var e = Edits(keep: [TimeRange(start: 0, end: 20)], zoom: [])
    let marks = [RecordingMark(t: 5, text: "Abertura")]
    e.markers = [5]
    try MarkerCommand.change(&e, args: ["add", "12", "Instalar"], marks: marks)
    #expect(e.markerPositions(marks).map(\.text) == ["Abertura", "Instalar"])
    try MarkerCommand.change(&e, args: ["name", "5.03", "Começo"], marks: marks)  // o segundo veio arredondado
    #expect(e.markerPositions(marks).map(\.text) == ["Começo", "Instalar"])
    #expect(throws: FocaError.self) { try MarkerCommand.change(&e, args: ["add", "12"], marks: marks) }  // já existe: não tira
    #expect(throws: FocaError.self) { try MarkerCommand.change(&e, args: ["add", "25"], marks: marks) }     // fora do vídeo
    #expect(throws: FocaError.self) { try MarkerCommand.change(&e, args: ["remove", "8"], marks: marks) }   // nenhum ali
    try MarkerCommand.change(&e, args: ["remove", "12"], marks: marks)
    #expect(e.markers == [5] && e.markerNames.map(\.text) == ["Começo"])
}

@Test func comandoMarkerAchaOExatoERecusaAmbiguidade() throws {
    var e = Edits(keep: [TimeRange(start: 0, end: 40, speed: 20)], zoom: [])
    e.markers = [20, 20.08]  // a 20×: 1 e 1,004 no vídeo editado
    #expect(MarkerCommand.seconds(e.editedMarkers[1]) == NSDecimalNumber(string: "1.004"))  // a saída separa os dois
    try MarkerCommand.change(&e, args: ["name", "1.004", "Fim"], marks: [])
    #expect(e.markerNames.map(\.t) == [20.08])
    #expect(throws: FocaError.self) { try MarkerCommand.change(&e, args: ["remove", "1.002"], marks: []) }  // dois na folga
    #expect(throws: FocaError.self) { try MarkerCommand.change(&e, args: ["name", "1.000001", "Outro"], marks: []) }
    try MarkerCommand.change(&e, args: ["remove", "1.004"], marks: [])
    #expect(e.markers == [20] && e.markerNames.isEmpty)
    try MarkerCommand.change(&e, args: ["remove", "1.03"], marks: [])  // sozinho na folga, vale
    #expect(e.markers.isEmpty)
    for bad in ["-0.5", "2.5", "nan", "inf"] {
        for op in [["add", bad], ["name", bad, "x"], ["remove", bad]] {
            #expect(throws: FocaError.self) { try MarkerCommand.change(&e, args: op, marks: []) }
        }
    }
    try MarkerCommand.change(&e, args: ["add", "2", "Fim"], marks: [])
    #expect(throws: FocaError.self) { try MarkerCommand.change(&e, args: ["add", "2"], marks: []) }
    #expect(e.markers.count == 1 && e.markerNames.map(\.text) == ["Fim"])
}

@Test func adicionarMarcadorNaoExigeDistanciaMinima() throws {
    var e = Edits(keep: [TimeRange(start: 0, end: 30)], zoom: [])
    try MarkerCommand.change(&e, args: ["add", "12"], marks: [])
    try MarkerCommand.change(&e, args: ["add", "12.02", "Detalhe"], marks: [])
    #expect(e.editedMarkers == [12, 12.02])
    #expect(e.markerNames == [RecordingMark(t: 12.02, text: "Detalhe")])
}

@Test func trocarDeProjetoFechaOAberto() {
    let open = URL(filePath: "/tmp/a.foca", directoryHint: .isDirectory), other = URL(filePath: "/tmp/b.foca")
    #expect(AppModel.closesProject(open, showing: .editor(other)))  // parar uma gravação abre o editor dela
    #expect(AppModel.closesProject(open, showing: .home) && AppModel.closesProject(open, showing: .settings))
    #expect(!AppModel.closesProject(open, showing: .editor(URL(filePath: "/tmp/./a.foca"))))  // o mesmo projeto só vem para a frente
    #expect(!AppModel.closesProject(open, showing: .permissions))
    #expect(!AppModel.closesProject(nil, showing: .editor(other)))
}

@Test func sairPerguntaSeExportaEEsperaGravacaoEMudancaDePasta() {
    #expect(AppModel.quit(recording: false, exporting: false, movingFolder: false) == (false, false))
    #expect(AppModel.quit(recording: false, exporting: true, movingFolder: false) == (true, false))
    #expect(AppModel.quit(recording: true, exporting: false, movingFolder: false) == (false, true))
    #expect(AppModel.quit(recording: false, exporting: false, movingFolder: true) == (false, true))
}

@Test func umFocaDeCadaVez() {
    let lock = FileManager.default.temporaryDirectory.appending(path: "foca-trava-\(UUID().uuidString)/foca.lock")
    defer { try? FileManager.default.removeItem(at: lock.deletingLastPathComponent()) }
    #expect(SingleInstance.claim(lock))
    #expect(!SingleInstance.claim(lock))
}

@Test func aMesmaInterrupcaoAvisaDeNovoNaGravacaoSeguinte() {
    var shown: String?
    #expect(AppModel.newInterruption("caiu", shown: &shown) == "caiu")
    #expect(AppModel.newInterruption("caiu", shown: &shown) == nil)  // o estado mudou de novo, mas é a mesma queda
    #expect(AppModel.newInterruption(nil, shown: &shown) == nil)     // começou outra gravação
    #expect(AppModel.newInterruption("caiu", shown: &shown) == "caiu")
}

@Test func opcaoDesconhecidaDoComandoEErroEmVezDeSucesso() throws {
    func check(_ line: String...) throws { try FocaCommand.checkOptions(line[0], Array(line.dropFirst())) }
    // Ignorada, exportava o vídeo inteiro e respondia que deu certo; a mensagem ensina a forma certa.
    let error = #expect(throws: FocaError.self) { try check("export", "last", "v.mp4", "--start=5", "--end=10") }
    #expect(error?.localizedDescription.contains("--start 5") == true)
    #expect(throws: FocaError.self) { try check("zoom", "last", "add", "3", "--inicio", "2") }
    #expect(throws: FocaError.self) { try check("cut", "last", "3", "5", "--dry-run") }
    // As certas passam, com número negativo no valor, e o texto livre de quem dá um nome também.
    try check("export", "last", "v.mp4", "--start", "5", "--end", "10", "--codec", "hevc", "--maximum-quality", "on")
    try check("zoom", "last", "0", "--start", "-1", "--x", "0.5", "--scale", "2")
    try check("media", "last", "sounds[0]", "--from", "1", "--volume", "0.5", "--sync")
    try check("caption", "last", "0", "--text", "- oi")
    try check("rename", "last", "--", "Título")
    // Toda opção que a ajuda mostra num comando conferido é aceita por ele.
    for line in FocaCommand.usage.split(separator: "\n") {
        let words = line.split(whereSeparator: { " []|()".contains($0) }).map(String.init)
        guard let command = words.first, words.contains("<gravação>") else { continue }
        #expect(throws: Never.self) { try FocaCommand.checkOptions(command, words.filter { $0.hasPrefix("--") }) }
    }
}

@MainActor @Test func fecharAJanelaPerguntaERepassaORestoAoDelegadoDela() {
    final class Original: NSObject, NSWindowDelegate {
        var resized = 0, allows = true
        func windowDidResize(_ notification: Notification) { resized += 1 }
        func windowShouldClose(_ sender: NSWindow) -> Bool { allows }
    }
    _ = NSApplication.shared
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 200), styleMask: [.titled, .closable, .resizable],
                          backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let original = Original(), guarding = CloseGuard()
    window.delegate = original
    var asked = 0, allows = false
    guarding.mayClose = { asked += 1; return allows }
    guarding.watch(window)
    guarding.watch(window)  // de novo na mesma janela: não vira delegado de si mesmo
    #expect(window.delegate?.windowShouldClose?(window) == false && asked == 1)
    allows = true
    #expect(window.delegate?.windowShouldClose?(window) == true)
    original.allows = false
    #expect(window.delegate?.windowShouldClose?(window) == false)  // o dono da janela ainda pode recusar
    window.setContentSize(CGSize(width: 300, height: 300))
    #expect(original.resized > 0)
}
