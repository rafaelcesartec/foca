import CryptoKit
import Foundation
import Observation
import Security

/// De onde este app se atualiza, pela chave `FocaUpdates` que o Makefile põe no app montado.
enum UpdateChannel: String, Sendable {
    case stable  // o Foca: a Release `latest`, ou a lista com as de pré-lançamento no canal de teste
    case aurora  // a Foca (Aurora): o build da `main`, sempre no mesmo endereço

    /// Sem a chave (o build local do `make run`), nil: nunca procura, porque trocar o build em teste por um publicado o apagaria.
    init?(info: [String: Any]?) {
        guard let raw = info?["FocaUpdates"] as? String else { return nil }
        self.init(rawValue: raw)
    }

    /// Na Aurora conta o build (`CFBundleVersion`, que só cresce): a versão se repete por vários builds. No estável, a versão.
    func isNewer(version: String, build: Int, than current: (version: String, build: Int)) -> Bool {
        self == .aurora ? build > current.build : Release.isNewer(version, than: current.version)
    }
}

/// Uma Release do GitHub e as contas puras da atualização: versão e soma de verificação.
struct Release: Equatable, Sendable {
    let version: String  // "1.2.0", sem o "v"
    /// Só na Aurora: o número do build e o SHA-256 do zip, que vêm no `FocaAurora.json`.
    private(set) var build: Int?
    private(set) var sha256: String?

    /// As Releases do repositório do código: os Foca instalados procuram atualização aqui.
    static let repository = "rafaelcesartec/foca"
    static let latest = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    /// O canal de teste lê a lista: a `latest` nunca devolve uma Release de pré-lançamento.
    // shortcut: só as 100 primeiras Releases (o máximo por página), paginar quando o repositório passar disso.
    static let all = URL(string: "https://api.github.com/repos/\(repository)/releases?per_page=100")!
    /// A Aurora fica numa Release fixa, de tag `aurora-latest` (`aurora` é o nome da branch): o `make aurora-publish` troca os arquivos dela.
    static let aurora = URL(string: "https://github.com/\(repository)/releases/download/aurora-latest/FocaAurora.json")!

    private struct Payload: Decodable { let tag_name: String }

    private static func decode<T: Decodable>(_ type: T.Type, from json: Data) throws -> T {
        try JSONDecoder().decode(type, from: json)
    }

    private init(_ payload: Payload) {
        version = payload.tag_name.hasPrefix("v") ? String(payload.tag_name.dropFirst()) : payload.tag_name
    }

    /// Lê a resposta de `releases/latest`; só a tag (`vX.Y.Z`) interessa.
    init(json: Data) throws { self.init(try Self.decode(Payload.self, from: json)) }

    private struct AuroraPayload: Decodable { let build: Int; let version: String; let sha256: String }

    /// Lê o `FocaAurora.json`: `{"build": 312, "version": "0.2.5", "commit": "…", "date": <segundos Unix>, "sha256": "…"}`.
    init(aurora json: Data) throws {
        let payload = try JSONDecoder().decode(AuroraPayload.self, from: json)
        (version, build, sha256) = (payload.version, payload.build, payload.sha256)
    }

    /// A maior versão da lista de `releases`, com as de pré-lançamento; lista vazia é erro.
    // Pela versão e não pela ordem da lista: a ordem do GitHub não é a das versões.
    // Só as tags `v<número>`: a Release da Aurora mora no mesmo repositório e não é versão do Foca.
    static func newest(json: Data) throws -> Release {
        guard let newest = try decode([Payload].self, from: json)
            .filter({ $0.tag_name.hasPrefix("v") && $0.tag_name.dropFirst().first?.isNumber == true })
            .map(Release.init).max(by: { isNewer($1.version, than: $0.version) })
        else { throw URLError(.badServerResponse) }
        return newest
    }

    /// Como aparece para a pessoa e é lembrada ao pular: na Aurora, com o build, que muda quando a versão não muda.
    var name: String { build.map { "\(version) (\($0))" } ?? version }

    /// Um arquivo da Release (`Foca.zip`, `Foca.zip.sha256`).
    func asset(_ name: String) -> URL {
        URL(string: "https://github.com/\(Self.repository)/releases/download/v\(version)/\(name)")!
    }

    /// O zip que atualiza o app.
    var zip: URL { build == nil ? asset("Foca.zip") : Self.aurora.deletingLastPathComponent().appending(path: "FocaAurora.zip") }

    /// `1.10.0` é maior que `1.9.2`; o `v` é ignorado e o que falta vale 0.
    /// shortcut: sufixo como `-beta` é ignorado; a Release "latest" do GitHub nunca é pré-lançamento, melhorar se isso mudar.
    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ version: String) -> [Int] {
            version.drop { $0 == "v" || $0 == "V" }.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        }
        let (x, y) = (parts(a), parts(b))
        for i in 0..<max(x.count, y.count) {
            let (l, r) = (i < x.count ? x[i] : 0, i < y.count ? y[i] : 0)
            if l != r { return l > r }
        }
        return false
    }

    /// O SHA-256 do arquivo em hexadecimal, lido aos poucos (o zip tem dezenas de MB).
    static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// `expected` é o conteúdo do `.sha256`: o hash, com ou sem o nome do arquivo depois.
    static func checksumMatches(file: URL, expected: String) throws -> Bool {
        guard let wanted = expected.split(whereSeparator: \.isWhitespace).first?.lowercased() else { return false }
        return try sha256(of: file) == wanted
    }
}

/// Procura Releases novas e instala a escolhida, sem Sparkle: o que protege é o SHA-256 e a conferência da assinatura (o
/// identificador e o time do Developer ID) antes de trocar o app.
@MainActor @Observable
final class Updater {
    enum Phase: Equatable {
        case available
        case downloading(Double)
        case waiting  // baixada; espera a gravação ou a exportação terminar para trocar o app
        case installing
    }

    /// A versão nova à espera da pessoa; nil sem botão a mostrar.
    private(set) var release: Release?
    private(set) var phase = Phase.available
    /// Gravando, contando ou exportando: o app não pode ser trocado agora. Quem monta o `Updater` diz.
    @ObservationIgnored var isBusy: @MainActor () -> Bool = { false }
    /// Achou versão nova na primeira procura da execução ou a pedido (`manual`): quem monta o `Updater` pergunta à pessoa.
    /// Nas procuras seguintes não chama: aí só o botão aparece, sem interromper quem está usando.
    @ObservationIgnored var found: @MainActor (_ manual: Bool) -> Void = { _ in }
    @ObservationIgnored private var hasChecked = false
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var working = false

    /// nil fora de um app montado para distribuir (testes, `swift run`, `make run`), onde não há o que atualizar.
    nonisolated private static let channel = UpdateChannel(info: Bundle.main.infoDictionary)
    nonisolated private static let current = version(of: Bundle.main.infoDictionary)

    nonisolated private static func version(of info: [String: Any]?) -> (version: String, build: Int) {
        (info?["CFBundleShortVersionString"] as? String ?? "", Int(info?["CFBundleVersion"] as? String ?? "") ?? 0)
    }

    /// Ao abrir e depois uma vez a cada 24 h.
    func start() {
        // O build local não se atualiza; com `SettingsKey.fakeUpdate` ele mostra o botão e a pergunta, para conferir a interface.
        if Self.channel == nil, let fake = UserDefaults.standard.string(forKey: SettingsKey.fakeUpdate) {
            release = try? Release(json: Data(#"{"tag_name":"\#(fake)"}"#.utf8))
            found(false)
        }
        guard Self.channel != nil, loop == nil else { return }
        loop = Task {
            while !Task.isCancelled {
                await check()
                try? await Task.sleep(for: .seconds(24 * 3600))
            }
        }
    }

    /// O botão de atualizar (barra lateral do Início e painel do ícone): o rótulo e, ao lado, a versão que vem ou o quanto
    /// já baixou. nil sem versão nova.
    var button: (title: LocalizedStringResource, detail: String)? {
        guard let release else { return nil }
        return switch phase {
        case .available: ("Atualizar", release.name)
        case .downloading(let fraction): ("Baixando…", fraction.formatted(.percent.precision(.fractionLength(0))))
        case .waiting: ("Instala ao terminar", "")
        case .installing: ("Instalando…", "")
        }
    }

    /// A pergunta "quer atualizar?" cabe agora: sempre que a pessoa mandou procurar; sozinha, uma vez por execução, com
    /// uma janela aberta e sem gravar nem exportar.
    nonisolated static func asks(manual: Bool, asked: Bool, hasWindow: Bool, busy: Bool) -> Bool {
        manual || (!asked && hasWindow && !busy)
    }

    /// `manual`: a pessoa pediu (menu do app); então responde também "está atualizado" e erro.
    func check(manual: Bool = false) async {
        guard let channel = Self.channel, !working else { return }
        let first = !hasChecked
        hasChecked = true
        do {
            let testChannel = UserDefaults.standard.bool(forKey: SettingsKey.testChannel)
            let url = channel == .aurora ? Release.aurora : testChannel ? Release.all : Release.latest
            // Sem cache: o FocaAurora.json muda no mesmo endereço.
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            if channel == .stable { request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept") }  // só a API do GitHub
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let latest = try channel == .aurora ? Release(aurora: data) : testChannel ? Release.newest(json: data) : Release(json: data)
            if channel.isNewer(version: latest.version, build: latest.build ?? 0, than: Self.current) {
                release = latest
                phase = .available
                if manual || first { found(manual) }
            } else if manual {
                Dialogs.info("Você já está com a versão mais recente do Foca.", title: "Foca está atualizado")
            }
        } catch {
            // Sem rede ou com o GitHub fora do ar, a checagem automática fica quieta.
            if manual { Dialogs.error(FocaError.message(String(localized: "Confira a conexão e tente de novo.")), title: "Não foi possível procurar atualizações") }
        }
    }

    func update() {
        guard let release, !working else { return }
        working = true
        Task {
            defer { working = false }
            do {
                try await install(release)
            } catch {
                phase = .available  // o botão volta a "Atualizar": outro clique tenta de novo
                // Nunca no meio de uma gravação; fora da Task, que seguraria o resto do MainActor até a resposta.
                guard !isBusy() else { return }
                RunLoop.main.perform { MainActor.assumeIsolated { Dialogs.error(error, title: "Não foi possível atualizar o Foca") } }
            }
        }
    }

    // MARK: Instalação direta

    private func install(_ release: Release) async throws {
        let app = Bundle.main.bundleURL
        let folder = app.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: folder.path) else {
            throw FocaError.message(String(localized: "O Foca não consegue se atualizar em \(folder.path), sem permissão para escrever lá. Baixe a versão nova em foca.rafaelcesar.com."))
        }
        // Na mesma pasta de volume do app: trocar vira só renomear. Some no fim, deu certo ou não.
        let work = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let zip = work.appending(path: "Foca.zip")
        var sum = release.sha256
        do {
            if sum == nil { sum = String(decoding: try await URLSession.shared.data(from: release.asset("Foca.zip.sha256")).0, as: UTF8.self) }
            phase = .downloading(0)
            try await download(release.zip, to: zip)
        } catch {
            throw FocaError.message(String(localized: "Não foi possível baixar a atualização. Confira a conexão e tente de novo."))
        }
        let fresh = try await Self.unpack(zip, checksum: sum ?? "", into: work)
        try await waitUntilIdle()
        phase = .installing
        do {
            // Move o atual para uma pasta temporária e o novo para o lugar; se algo falha, o atual volta.
            _ = try FileManager.default.replaceItemAt(app, withItemAt: fresh)
        } catch {
            throw FocaError.message(String(localized: "Não foi possível trocar o Foca pela versão nova. Baixe a versão nova em foca.rafaelcesar.com."))
        }
        Relaunch.now(quiet: false)
    }

    private func waitUntilIdle() async throws {
        guard isBusy() else { return }
        phase = .waiting
        while isBusy() { try await Task.sleep(for: .seconds(2)) }
    }

    /// Baixa para `file` mostrando o progresso no botão.
    private func download(_ url: URL, to file: URL) async throws {
        var observation: NSKeyValueObservation?
        defer { observation?.invalidate() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let task = URLSession.shared.downloadTask(with: url) { temporary, response, error in
                do {
                    if let error { throw error }
                    guard let temporary, (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                    try FileManager.default.moveItem(at: temporary, to: file)  // o URLSession apaga o temporário ao voltar
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
            observation = task.progress.observe(\.fractionCompleted) { progress, _ in
                let fraction = progress.fractionCompleted
                Task { @MainActor in
                    // Chega uma chamada por pedaço baixado: só mostra a cada 1%.
                    if case .downloading(let shown) = self.phase, fraction - shown >= 0.01 { self.phase = .downloading(fraction) }
                }
            }
            task.resume()
        }
    }

    /// Confere a soma, descompacta e só devolve o app novo se a assinatura vale, o identificador é o deste app e a versão
    /// (na Aurora, o build) é maior.
    nonisolated private static func unpack(_ zip: URL, checksum: String, into work: URL) async throws -> URL {
        let invalid = FocaError.message(String(localized: "A atualização baixada não passou na verificação e foi descartada."))
        guard try Release.checksumMatches(file: zip, expected: checksum) else { throw invalid }
        let folder = work.appending(path: "novo")
        guard try await run("/usr/bin/ditto", ["-x", "-k", zip.path, folder.path]) == 0 else { throw invalid }
        // O app de dentro do zip pelo tipo, não pelo nome ("Foca.app", "Foca (Aurora).app"): vale também com o app renomeado.
        let fresh = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first { $0.pathExtension == "app" }
        let bundle = fresh.flatMap(Bundle.init(url:))
        let new = version(of: bundle?.infoDictionary)
        guard let fresh, let channel, let id = Bundle.main.bundleIdentifier, bundle?.bundleIdentifier == id,
              channel.isNewer(version: new.version, build: new.build, than: current),
              hasValidSignature(fresh, identifier: id) else { throw invalid }
        return fresh
    }

    /// A assinatura está íntegra em todas as arquiteturas e nos códigos de dentro, é do identificador do Foca e foi feita
    /// pelo certificado do time do Foca: só o identificador qualquer um assina, sem certificado, com o SHA-256 batendo.
    nonisolated static func hasValidSignature(_ app: URL, identifier: String) -> Bool {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        let rule = "identifier \"\(identifier)\" and anchor apple generic and certificate leaf[subject.OU] = \"\(teamID)\""
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess
        else { return false }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }

    /// O time do Developer ID que assina o Foca e a Aurora (`make release` e `make aurora`).
    nonisolated static let teamID = "S49SZJJ32D"

    /// Roda um programa e devolve o código de saída.
    nonisolated private static func run(_ tool: String, _ arguments: [String], environment: [String: String] = [:]) async throws -> Int32 {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(filePath: tool)
            process.arguments = arguments
            process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }
}
