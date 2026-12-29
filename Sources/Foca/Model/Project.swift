import Foundation
import Synchronization

/// Uma gravação no disco: a pasta `<data>.foca` com os arquivos brutos e as edições.
/// A gravação escreve tudo menos `edits.json`; o editor só escreve `edits.json`.
struct Project: Hashable, Identifiable, Sendable {
    let folder: URL
    var id: URL { folder }
    var name: String { folder.deletingPathExtension().lastPathComponent }

    /// Tela capturada sem o cursor do sistema (o Foca redesenha o cursor). Áudio do sistema, se houver,
    /// é uma trilha deste arquivo.
    var screenURL: URL { folder.appending(path: "screen.mov") }
    /// Câmera, opcional. Começa no mesmo instante que `screen.mov`.
    var cameraURL: URL { folder.appending(path: "camera.mov") }
    /// Onde o rosto está na câmera ao longo da gravação (`FaceTrack`), achado uma vez e guardado; dá para apagar.
    var facesURL: URL { folder.appending(path: "faces.json") }
    /// Onde a tela ficou parada (`{"ranges":[{start,end}]}`, tempos da gravação), medido uma vez para a câmera
    /// automática e guardado; dá para apagar, volta a ser medido.
    var stillURL: URL { folder.appending(path: "still.json") }
    /// Microfone, opcional. Começa no mesmo instante que `screen.mov`.
    var microphoneURL: URL { folder.appending(path: "microphone.m4a") }
    /// O microfone sem o ruído de fundo, feito do `microphone.m4a` pelo `VoiceCleaner`; dá para apagar, volta a ser feito.
    var cleanMicrophoneURL: URL { folder.appending(path: "microphone-clean.m4a") }
    /// `[InputEvent]` com `t` relativo ao primeiro frame de `screen.mov`.
    var eventsURL: URL { folder.appending(path: "events.json") }
    /// Um `<id>.png` por formato de cursor visto na gravação (ver `RecordingInfo.cursors`).
    var cursorsFolder: URL { folder.appending(path: "cursors", directoryHint: .isDirectory) }
    /// Dublagens trazidas de fora (um agente com o ElevenLabs, por exemplo): `dubs/<idioma>.<m4a, mp3, wav…>`,
    /// alinhadas à gravação original (o segundo 0 é o começo de `screen.mov`).
    var dubsFolder: URL { folder.appending(path: "dubs", directoryHint: .isDirectory) }
    /// O papel de parede como estava na tela ao começar a gravar, para o fundo do vídeo: o dinâmico muda com a hora e com
    /// o modo escuro, e o arquivo dele só tem a versão de dia. Sem ele (gravação antiga), vale o papel de parede de agora.
    var desktopURL: URL { folder.appending(path: Self.desktopFileName) }
    static let desktopFileName = "desktop.heic"
    /// Arquivos trazidos para o projeto (músicas, efeitos), usados por `Edits.sounds`.
    var mediaFolder: URL { folder.appending(path: "media", directoryHint: .isDirectory) }
    /// Uma cópia de cada pacote de cursor que o vídeo usa (`CursorStyle.pack`): `media/cursors/<nome>/`.
    var cursorPacksFolder: URL { mediaFolder.appending(path: "cursors", directoryHint: .isDirectory) }
    /// Uma cópia de cada pacote de efeito de clique que o vídeo usa (`CursorStyle.clickPack`): `media/clicks/<nome>/`.
    var clickPacksFolder: URL { mediaFolder.appending(path: "clicks", directoryHint: .isDirectory) }
    var infoURL: URL { folder.appending(path: "recording.json") }
    /// Só existem enquanto grava (ou se o app cair): `PartialRecording` e os `InputEvent` crus, um por linha. Quando a
    /// gravação termina bem, somem; sem `recording.json` ao lado, são o que `RecordingSession.recoverInterrupted` usa.
    var partialInfoURL: URL { folder.appending(path: "recording.partial.json") }
    var partialEventsURL: URL { folder.appending(path: "events.partial.jsonl") }
    var editsURL: URL { folder.appending(path: "edits.json") }
    /// Título e "exportado": fora do edits.json, para não entrar no Desfazer do editor; fora do nome da pasta,
    /// que é a ordem da biblioteca, o nome no `foca` e a identidade da janela.
    var libraryURL: URL { folder.appending(path: "library.json") }

    /// Cria a pasta de uma gravação nova dentro de `library`.
    static func create(in library: URL = Library.folder, date: Date = .now) throws -> Project {
        let stamp = date.formatted(.iso8601.year().month().day().dateSeparator(.dash)
            .time(includingFractionalSeconds: false).timeSeparator(.omitted))
        var folder = library.appending(path: "\(stamp).foca", directoryHint: .isDirectory)
        var n = 2
        while FileManager.default.fileExists(atPath: folder.path) {
            folder = library.appending(path: "\(stamp) \(n).foca", directoryHint: .isDirectory)
            n += 1
        }
        let project = Project(folder: folder)
        try FileManager.default.createDirectory(at: project.cursorsFolder, withIntermediateDirectories: true)
        return project
    }

    func loadInfo() throws -> RecordingInfo {
        try JSONDecoder().decode(RecordingInfo.self, from: Data(contentsOf: infoURL))
    }

    func save(_ info: RecordingInfo) throws {
        try JSONEncoder.foca.encode(info).write(to: infoURL, options: .atomic)
    }

    func loadPartial() throws -> PartialRecording {
        try JSONDecoder().decode(PartialRecording.self, from: Data(contentsOf: partialInfoURL))
    }

    func save(_ partial: PartialRecording) throws {
        try JSONEncoder.foca.encode(partial).write(to: partialInfoURL, options: .atomic)
    }

    /// As linhas que dá para ler: a última pode ter ficado cortada pela queda.
    func loadPartialEvents() -> [InputEvent] {
        let lines = ((try? Data(contentsOf: partialEventsURL)) ?? Data()).split(separator: UInt8(ascii: "\n"))
        return lines.compactMap { try? JSONDecoder().decode(InputEvent.self, from: Data($0)) }
    }

    func loadEvents() throws -> [InputEvent] {
        try JSONDecoder().decode([InputEvent].self, from: Data(contentsOf: eventsURL))
    }

    func save(_ events: [InputEvent]) throws {
        try JSONEncoder().encode(events).write(to: eventsURL, options: .atomic)
    }

    /// As edições salvas; na primeira abertura, as iniciais (zoom automático já aplicado) com `background` (o papel de
    /// parede do Mac, que quem chama sabe ler), por cima o estilo escolhido para vídeos novos, se houver, e a última
    /// exportação escolhida (`lastExport`), a escolha mais recente da pessoa. Um edits.json que existe e não dá para ler é erro: voltar às iniciais faria a
    /// próxima edição gravar por cima do trabalho da pessoa.
    func loadEdits(info: RecordingInfo, events: [InputEvent], style: Style? = StyleBook.load().newVideoStyle,
                   lastExport: ExportSettings? = StyleBook.load().lastExport, background: Background? = nil) throws -> Edits {
        if FileManager.default.fileExists(atPath: editsURL.path) {
            do {
                var edits = try JSONDecoder().decode(Edits.self, from: Data(contentsOf: editsURL))
                edits.frame.background = own(edits.frame.background)
                // A câmera automática de antes dos trechos (ou ligada pelo comando `foca` sem medir): com a tela parada
                // já medida, todo mundo que lê (editor, comando, exportação) vê os mesmos trechos.
                if let still = loadStill() { edits.markStill(still) }
                return edits
            } catch {
                throw FocaError.message(String(localized: "Não foi possível ler edits.json (\(error.localizedDescription)). Corrija o arquivo ou apague-o para voltar às edições iniciais: \(editsURL.path)"))
            }
        }
        var edits = Edits.initial(info: info, events: events)
        if let background { edits.frame.background = background }
        // Sem conseguir copiar o fundo (disco cheio), a gravação ainda abre, com o arquivo do estilo.
        if let style { edits.apply((try? adopt(style, over: edits.frame.background)) ?? style, hasCamera: info.hasCamera) }
        if let lastExport { edits.export = lastExport.fitting(originalShortSide: min(info.originalSize.width, info.originalSize.height)) }
        // A qualidade inicial acompanha a captura, mesmo se o último MP4 foi de outro projeto.
        edits.export.maximumQuality = info.maximumQuality
        if let still = loadStill() { edits.markStill(still) }
        return edits
    }

    /// Onde a tela ficou parada (`still.json`, segundos da gravação), sem medir: nil se ainda não foi medida, se o arquivo
    /// não dá para ler ou se é de uma versão anterior da regra (aí quem mede faz de novo).
    func loadStill() -> [TimeRange]? {
        (try? Data(contentsOf: stillURL)).flatMap { try? JSONDecoder().decode(StillCache.self, from: $0) }
            .flatMap { $0.version == StillCache.current ? $0.ranges : nil }
    }

    /// O fundo adotado (`adopt`) é salvo com o caminho inteiro: numa pasta duplicada, copiada ou movida ele ainda aponta para a
    /// de antes. Vale o arquivo de mesmo nome na `media/` deste projeto, quando existe.
    private func own(_ background: Background) -> Background {
        func mine(_ url: URL) -> URL {
            let copy = mediaFolder.appending(path: url.lastPathComponent)
            return url.deletingLastPathComponent().lastPathComponent == "media" && FileManager.default.fileExists(atPath: copy.path) ? copy : url
        }
        return switch background {
        case .image(let url): .image(mine(url))
        case .video(let url): .video(mine(url))
        default: background
        }
    }

    /// A voz gravada: a sem ruído, se pedida e já pronta; senão a original. `normalized`: a dela normalizada (no mesmo volume), se já pronta.
    func microphone(denoised: Bool, normalized: Bool = false) -> URL {
        let voice = denoised && FileManager.default.fileExists(atPath: cleanMicrophoneURL.path) ? cleanMicrophoneURL : microphoneURL
        return normalized && FileManager.default.fileExists(atPath: normalizedURL(of: voice).path) ? normalizedURL(of: voice) : voice
    }

    /// A voz `voice` (`microphone.m4a` ou `microphone-clean.m4a`) no mesmo volume do começo ao fim, feita pelo
    /// `AudioNormalizer` ao lado dela (`microphone-normalized.m4a`, `microphone-clean-normalized.m4a`); dá para apagar, volta a ser feita.
    func normalizedURL(of voice: URL) -> URL { folder.appending(path: voice.deletingPathExtension().lastPathComponent + "-normalized.m4a") }

    /// O arquivo de cada idioma dublado.
    func dubs() -> [String: URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: dubsFolder, includingPropertiesForKeys: nil,
                                                                  options: .skipsHiddenFiles)) ?? []
        return Dictionary(files.map { ($0.deletingPathExtension().lastPathComponent, $0) }) { first, _ in first }
    }

    /// Copia `file` para `media/` e devolve o nome com que ficou; um nome repetido ganha um número.
    func addMedia(_ file: URL) throws -> String {
        try FileManager.default.createDirectory(at: mediaFolder, withIntermediateDirectories: true)
        let base = file.deletingPathExtension().lastPathComponent, ext = file.pathExtension
        var name = file.lastPathComponent, n = 2
        while FileManager.default.fileExists(atPath: mediaFolder.appending(path: name).path) {
            name = "\(base) \(n)" + (ext.isEmpty ? "" : ".\(ext)")
            n += 1
        }
        try FileManager.default.copyItem(at: file, to: mediaFolder.appending(path: name))
        return name
    }

    /// `file` dentro de `media/`: já lá, ele mesmo; um arquivo de mesmo nome e tamanho já copiado, o que existe (escolher a mesma
    /// peça duas vezes não gasta o disco duas vezes); senão, uma cópia. O fundo escolhido fica valendo sem o original.
    func adopt(_ file: URL) throws -> URL {
        let inside = folder.standardizedFileURL.path + "/"
        if file.standardizedFileURL.path.hasPrefix(inside) { return file }
        func size(_ url: URL) -> Int? { (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize }
        let same = mediaFolder.appending(path: file.lastPathComponent)
        if let have = size(same), have == size(file) { return same }
        return mediaFolder.appending(path: try addMedia(file))
    }

    /// O mesmo para o arquivo de um fundo; uma cor ou um degradê volta igual.
    func adopt(_ background: Background) throws -> Background {
        try background.file.map { background.replacingFile(try adopt($0)) } ?? background
    }

    /// Copia a pasta de um pacote de cursor para `cursorPacksFolder` (trocando a cópia de antes) e devolve o valor de
    /// `CursorStyle.pack`: a gravação continua igual em outro Mac e se o pacote sair da biblioteca.
    func adoptCursorPack(_ pack: URL) throws -> String { try adopt(pack, into: cursorPacksFolder) }

    /// O mesmo para um pacote de efeito de clique, em `clickPacksFolder`; devolve o valor de `CursorStyle.clickPack`.
    func adoptClickPack(_ pack: URL) throws -> String { try adopt(pack, into: clickPacksFolder) }

    private func adopt(_ pack: URL, into folder: URL) throws -> String {
        let copy = folder.appending(component: pack.lastPathComponent, directoryHint: .isDirectory)
        if copy.standardizedFileURL != pack.standardizedFileURL {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: copy.path) { try FileManager.default.removeItem(at: copy) }
            try FileManager.default.copyItem(at: pack, to: copy)
        }
        return pack.lastPathComponent
    }

    func save(_ edits: Edits) throws {
        try JSONEncoder.foca.encode(edits).write(to: editsURL, options: .atomic)
    }

    /// Quando o edits.json foi gravado pela última vez; nil sem o arquivo.
    func editsDate() -> Date? {
        try? FileManager.default.attributesOfItem(atPath: editsURL.path)[.modificationDate] as? Date
    }

    /// Um por vez lê e grava o edits.json: o editor e cada comando `foca`, que o agente roda vários ao mesmo tempo. Sem a
    /// trava, dois que leram a mesma versão gravavam um por cima do outro e uma mudança sumia.
    func lockingEdits<T>(_ body: () throws -> T) rethrows -> T {
        let fd = Darwin.open(folder.path, O_RDONLY)  // a trava é na pasta: nenhum arquivo novo nela
        if fd >= 0 { flock(fd, LOCK_EX) }
        defer { if fd >= 0 { flock(fd, LOCK_UN); Darwin.close(fd) } }
        return try body()
    }

    /// Sem arquivo, o padrão; um arquivo que existe e não dá para ler é erro, para não ser gravado por cima.
    func readEntry() throws -> LibraryEntry {
        guard FileManager.default.fileExists(atPath: libraryURL.path) else { return LibraryEntry() }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(LibraryEntry.self, from: Data(contentsOf: libraryURL))
        } catch {
            throw FocaError.message(String(localized: "Não foi possível ler library.json (\(error.localizedDescription)). Corrija o arquivo ou apague-o para perder só o título e a data de exportação: \(libraryURL.path)"))
        }
    }

    /// Para mostrar: ilegível vale como sem título.
    func loadEntry() -> LibraryEntry {
        (try? readEntry()) ?? LibraryEntry()
    }

    func dateText(info: RecordingInfo?) -> String {
        info?.createdAt.formatted(date: .abbreviated, time: .shortened) ?? name
    }

    func dateText() -> String { dateText(info: try? loadInfo()) }

    func displayTitle(info: RecordingInfo? = nil) -> String {
        loadEntry().title ?? (info.map(dateText(info:)) ?? dateText())
    }

    /// Lê, muda e grava de novo, mantendo os campos que não mudaram.
    func updateEntry(_ change: (inout LibraryEntry) -> Void) throws {
        var entry = try readEntry()
        change(&entry)
        let encoder = JSONEncoder.foca
        encoder.dateEncodingStrategy = .iso8601  // arquivo novo: data legível para quem abre à mão
        try encoder.encode(entry).write(to: libraryURL, options: .atomic)
    }
}

/// O que a biblioteca sabe de uma gravação além do `recording.json`, em `library.json`. Campo faltando = padrão.
struct LibraryEntry: Codable, Equatable, Sendable {
    var title: String?      // dado pela pessoa; sem ele, a biblioteca mostra a data
    var exportedAt: Date?   // última exportação terminada
}

/// Uma anotação explícita, separada dos cliques e teclas que o Mac entregou.
struct RecordingMark: Codable, Equatable, Sendable {
    var t: Double
    var text: String
}

/// O que a gravação sabe sobre si mesma. Escrito uma vez, quando a gravação termina.
struct RecordingInfo: Codable, Equatable, Sendable {
    var createdAt: Date
    var duration: Double         // segundos de `screen.mov`
    var pixelWidth: Int          // tamanho de `screen.mov`
    var pixelHeight: Int
    var pixelsPerPoint: Double   // 2 numa tela Retina; converte tamanhos em pontos (cursor) para pixels
    var hasSystemAudio: Bool
    var hasMicrophone: Bool
    var hasCamera: Bool
    var cursors: [CursorImage]
    /// A gravação traz o papel de parede (hoje a tela grava como está); false só nas versões antigas do Foca, em que
    /// `screen.mov` tem transparência onde ele estaria.
    var hasDesktop = true
    /// O que foi gravado: a tela inteira, uma janela ou só a câmera. nil nas gravações de antes (que podiam ser de uma área).
    var kind: Kind? = nil
    /// O monitor onde a janela estava, em pixels (a escala de `screen.mov`): é o tamanho do vídeo no Original. nil nas
    /// gravações de tela e nas de janela de antes, que seguem no tamanho da janela.
    var displayPixelWidth: Int? = nil
    var displayPixelHeight: Int? = nil
    var marks: [RecordingMark] = []
    var maximumQuality = false

    /// O tamanho do vídeo na proporção Original.
    var originalSize: CGSize {
        if let w = displayPixelWidth, let h = displayPixelHeight { return CGSize(width: w, height: h) }
        return CGSize(width: pixelWidth, height: pixelHeight)
    }

    /// `screen.mov` tem transparência: o lugar do papel de parede, numa tela, ou os cantos da janela.
    var hasAlpha: Bool { !hasDesktop || kind == .window }

    enum Kind: String, Codable, Sendable {
        case screen  // a tela inteira, como ela é: na edição muda só a proporção e o fundo
        case window  // uma janela: na edição dá para mudar o tamanho dela sobre o fundo
        case camera  // só a câmera: `screen.mov` repete os quadros de `camera.mov`, que é o vídeo; a tela não foi gravada
    }
}

// Numa extensão para o init memberwise continuar sintetizado.
extension RecordingInfo {
    // Campo que falta fica no padrão (`hasDesktop`; os opcionais ficam nil).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        duration = try c.decode(Double.self, forKey: .duration)
        pixelWidth = try c.decode(Int.self, forKey: .pixelWidth)
        pixelHeight = try c.decode(Int.self, forKey: .pixelHeight)
        pixelsPerPoint = try c.decode(Double.self, forKey: .pixelsPerPoint)
        hasSystemAudio = try c.decode(Bool.self, forKey: .hasSystemAudio)
        hasMicrophone = try c.decode(Bool.self, forKey: .hasMicrophone)
        hasCamera = try c.decode(Bool.self, forKey: .hasCamera)
        cursors = try c.decode([CursorImage].self, forKey: .cursors)
        hasDesktop = try c.decodeIfPresent(Bool.self, forKey: .hasDesktop) ?? true
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind)
        displayPixelWidth = try c.decodeIfPresent(Int.self, forKey: .displayPixelWidth)
        displayPixelHeight = try c.decodeIfPresent(Int.self, forKey: .displayPixelHeight)
        maximumQuality = try c.decodeIfPresent(Bool.self, forKey: .maximumQuality) ?? false
        marks = try c.decodeIfPresent([RecordingMark].self, forKey: .marks) ?? []
    }
}

/// Um formato de cursor do sistema, salvo em `cursors/<id>.png`.
struct CursorImage: Codable, Equatable, Sendable {
    var id: String
    var width: Double     // em pontos
    var height: Double
    var hotspotX: Double  // em pontos, a partir do canto superior esquerdo
    var hotspotY: Double
}

/// Onde as gravações ficam.
enum Library {
    /// A que a pessoa escolheu nos Ajustes; o App a diz ao abrir (o app e o comando `foca`), porque `Model` não lê preferências.
    private static let chosen = Mutex<URL?>(nil)

    static var folder: URL { chosen.withLock { $0 } ?? standardFolder }

    /// Filmes/Foca. O Foca Dev usa Filmes/Foca Dev (o Makefile põe `FocaLibraryName` no Info.plist dele): um build em teste nunca
    /// abre nem salva as gravações de verdade, que um app mais antigo poderia estragar ao salvar sem um ajuste novo.
    static var standardFolder: URL {
        FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0]
            .appending(path: Bundle.main.object(forInfoDictionaryKey: "FocaLibraryName") as? String ?? "Foca", directoryHint: .isDirectory)
    }

    /// Passa a usar `folder`; nil volta à padrão.
    static func use(_ folder: URL?) { chosen.withLock { $0 = folder } }

    /// O que acompanha as gravações numa troca de pasta: cada `.foca`, o `styles.json` (os estilos de vídeo), os `backgrounds` (os fundos
    /// da pessoa), os `captions` (os estilos de legenda dela), os `cursors` e os `clicks` (os pacotes de cursor e de efeito de clique dela).
    static func movables(in folder: URL) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension == "foca" || ["styles.json", "backgrounds", "captions", "cursors", "clicks"].contains($0.lastPathComponent) }
    }

    /// Leva as gravações e o `styles.json` de `old` para `new`. Se um item falhar, os já movidos voltam e `old` fica como estava.
    static func move(from old: URL, to new: URL) throws {
        let files = FileManager.default
        var moved: [URL] = []  // de onde cada um saiu
        do {
            try files.createDirectory(at: new, withIntermediateDirectories: true)
            for item in movables(in: old) {
                let destination = new.appending(path: item.lastPathComponent)
                guard !files.fileExists(atPath: destination.path) else {
                    throw FocaError.message(String(localized: "A pasta nova já tem “\(item.lastPathComponent)”. Escolha outra pasta ou tire esse item de lá."))
                }
                try files.moveItem(at: item, to: destination)
                moved.append(item)
            }
        } catch {
            let stuck = moved.reversed().filter { (try? files.moveItem(at: new.appending(path: $0.lastPathComponent), to: $0)) == nil }
            let reason = error is FocaError ? error.localizedDescription : String(localized: "Não foi possível mover as gravações: \(error.localizedDescription)")
            // Duas frases inteiras, para a tradução não depender de colar pedaços.
            throw FocaError.message(stuck.isEmpty ? String(localized: "\(reason) Nada foi mudado.") : String(localized: "\(reason) \(stuck.count) ficaram em \(new.path)."))
        }
    }

    /// Gravações completas (com `recording.json`), da mais nova para a mais antiga.
    static func projects(in folder: URL = folder) -> [Project] {
        folders(in: folder).filter { FileManager.default.fileExists(atPath: $0.infoURL.path) }
    }

    /// Gravações que caíram no meio: têm o manifesto parcial e não têm `recording.json`.
    static func interrupted(in folder: URL = folder) -> [Project] {
        folders(in: folder).filter {
            FileManager.default.fileExists(atPath: $0.partialInfoURL.path) && !FileManager.default.fileExists(atPath: $0.infoURL.path)
        }
    }

    private static func folders(in folder: URL) -> [Project] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        // Remonta a URL a partir de `folder`: o FileManager devolve /private/var no lugar de /var,
        // e o mesmo projeto teria duas identidades.
        return urls
            .filter { $0.pathExtension == "foca" }
            .map { Project(folder: folder.appending(path: $0.lastPathComponent, directoryHint: .isDirectory)) }
            .sorted { $0.name > $1.name }
    }

    static func markExported(_ project: Project, at date: Date = .now) throws {
        try project.updateEntry { $0.exportedAt = date }
    }

    /// Outra edição da mesma gravação: copia a pasta para `<nome> 2.foca` (fica ao lado da original na biblioteca), com o
    /// título "<título> cópia" e sem a data de exportação. No APFS a cópia divide os dados com a original e quase não gasta
    /// disco, porque os arquivos brutos nunca mudam.
    static func duplicate(_ project: Project) throws -> Project {
        let files = FileManager.default, library = project.folder.deletingLastPathComponent()
        var copy = project, n = 2
        repeat {
            copy = Project(folder: library.appending(path: "\(project.name) \(n).foca", directoryHint: .isDirectory))
            n += 1
        } while files.fileExists(atPath: copy.folder.path)
        // Copia com outro nome e só depois renomeia: uma cópia pela metade nunca aparece como gravação nem como interrompida.
        let partial = library.appending(path: ".\(UUID().uuidString).duplicando", directoryHint: .isDirectory)
        do {
            try project.lockingEdits { try files.copyItem(at: project.folder, to: partial) }
            let title = project.displayTitle()
            try Project(folder: partial).updateEntry {
                $0.title = String(localized: "\(title) cópia")
                $0.exportedAt = nil
            }
            try files.moveItem(at: partial, to: copy.folder)
        } catch {
            try? files.removeItem(at: partial)
            throw error
        }
        return copy
    }

    static func trash(_ project: Project) throws {
        try FileManager.default.trashItem(at: project.folder, resultingItemURL: nil)
    }

    /// Só o título muda; título vazio volta a mostrar a data.
    static func rename(_ project: Project, to title: String) throws {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        try project.updateEntry { $0.title = title.isEmpty ? nil : title }
    }
}

extension JSONEncoder {
    /// JSON legível, para arquivos que uma pessoa pode querer abrir.
    static var foca: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

/// O `still.json`: a tela parada medida uma vez por gravação. `version` muda quando a regra muda, para gravações antigas
/// medirem de novo. 2: o mouse fora da área não conta. 3: mexida curta sem clique, tecla nem som não tira a câmera.
struct StillCache: Codable {
    static let current = 3
    var ranges: [TimeRange]
    var version: Int? = StillCache.current  // sem o campo (a primeira regra), nil
}
