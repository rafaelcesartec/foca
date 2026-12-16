import AppKit
import Security

/// Um pedido por conexão local. Só o comando escreve o PNG no caminho escolhido pela pessoa.
enum AppChannel {
    @MainActor
    static func send(_ args: [String]) async throws -> [String: Any] {
        let bundle = Bundle.main
        guard bundle.bundleURL.pathExtension == "app", let identifier = bundle.bundleIdentifier else {
            throw FocaError.message("Use o comando do Foca instalado ou foca-dev.")
        }
        let pid: pid_t
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: identifier).first(where: {
            $0.processIdentifier != getpid() && $0.bundleURL == bundle.bundleURL && !$0.isTerminated
        }) {
            pid = app.processIdentifier
        } else {
            let options = NSWorkspace.OpenConfiguration()
            options.activates = false
            options.arguments = [Relaunch.argument]
            pid = try await NSWorkspace.shared.openApplication(at: bundle.bundleURL, configuration: options).processIdentifier
        }
        let data = try await request(args, pid: pid)
        guard let reply = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw FocaError.message("Resposta inválida do Foca.")
        }
        if let message = reply["error"] as? String { throw FocaError.message(message) }
        return reply
    }

    private static func request(_ args: [String], pid: pid_t) async throws -> Data {
        let deadline = ContinuousClock.now + .seconds(5)
        while true {
            let file = try socketFile()
            let result = try address(pid) { connect(file.fileDescriptor, $0, $1) }
            if result == 0 {
                try verify(file.fileDescriptor)
                try write(JSONEncoder().encode(args), to: file)
                return try read(file, limit: 256 * 1024 * 1024)
            }
            guard (errno == ENOENT || errno == ECONNREFUSED), ContinuousClock.now < deadline else {
                throw FocaError.message("O Foca não respondeu. Confira se o app aberto é da mesma versão do comando.")
            }
            try await Task.sleep(for: .milliseconds(80))
        }
    }

    @MainActor
    static func listen(model: AppModel) throws -> DispatchSourceRead {
        let file = try socketFile()
        let fd = file.fileDescriptor
        let path = socketPath(getpid())
        if (try? FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType) == .typeSocket {
            unlink(path)
        }
        guard try address(getpid(), { bind(fd, $0, $1) }) == 0,
              chmod(path, 0o600) == 0, Darwin.listen(fd, 8) == 0, fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else {
            throw FocaError.message("Não foi possível abrir o canal do Foca.")
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setCancelHandler { try? file.close(); unlink(path) }
        source.setEventHandler { [weak model] in
            let client = accept(fd, nil, nil)
            guard client >= 0 else { return }
            Task.detached {
                let peer = FileHandle(fileDescriptor: client, closeOnDealloc: true)
                do {
                    // accept herda O_NONBLOCK. Só a escuta deve voltar antes de chegar o pedido.
                    guard fcntl(client, F_SETFL, 0) == 0 else { return }
                    try verify(client)
                    let args = try JSONDecoder().decode([String].self, from: read(peer, limit: 16384))
                    guard let model else { return }
                    let data = try await response(args, model: model)
                    try write(data, to: peer)
                } catch {
                    try? peer.close()
                }
            }
        }
        atexit { unlink(AppChannel.socketPath(getpid())) }
        source.resume()
        return source
    }

    @MainActor
    private static func response(_ args: [String], model: AppModel) async throws -> Data {
        let reply: [String: Any]
        do {
            let rest = Array(args.dropFirst())
            switch args.first {
            case "record": reply = try await RecordCommand(rest).run(on: model)
            case "project": reply = try await ProjectCommand(rest).run(on: model)
            case "styles": reply = try StyleCommand.run(rest)
            case "settings": reply = try await SettingsCommand.run(rest, on: model)
            default: throw FocaError.message("Comando do app desconhecido.")
            }
        } catch is CancellationError { reply = ["error": "A contagem foi cancelada."] }
        catch { reply = ["error": error.localizedDescription] }
        return try PropertyListSerialization.data(fromPropertyList: reply, format: .binary, options: 0)
    }

    private static func socketPath(_ pid: pid_t) -> String {
        // O agente pode usar um TMPDIR diferente do app.
        var bytes = [CChar](repeating: 0, count: Int(PATH_MAX))
        _ = confstr(_CS_DARWIN_USER_TEMP_DIR, &bytes, bytes.count)
        return String(decoding: bytes.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self) + "foca-\(pid).sock"
    }

    private static func address(_ pid: pid_t, _ action: (UnsafePointer<sockaddr>, socklen_t) -> Int32) throws -> Int32 {
        var address = sockaddr_un()
        let path = Array(socketPath(pid).utf8) + [0]
        guard path.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw FocaError.message("Caminho do canal muito longo.") }
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { action($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    private static func socketFile() throws -> FileHandle {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw FocaError.message("Não foi possível criar o canal do Foca.") }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    /// O token identifica a instância do processo. O hash assinado distingue inclusive Foca e Foca Dev.
    private static func verify(_ fd: Int32) throws {
        var uid: uid_t = 0, gid: gid_t = 0
        var token = audit_token_t()
        var size = socklen_t(MemoryLayout.size(ofValue: token))
        var peer: SecCode?, own: SecCode?
        var timeout = timeval(tv_sec: 40, tv_usec: 0)
        var enabled: Int32 = 1
        guard setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout.size(ofValue: enabled))) == 0,
              setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0,
              setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0,
              getpeereid(fd, &uid, &gid) == 0, uid == geteuid(),
              getsockopt(fd, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &size) == 0,
              SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributeAudit: Data(bytes: &token, count: Int(size))] as CFDictionary,
                                             [], &peer) == errSecSuccess, let peer,
              SecCodeCopySelf([], &own) == errSecSuccess, let own,
              SecCodeCheckValidity(peer, [], nil) == errSecSuccess,
              let hash = signature(own), signature(peer) == hash else {
            throw FocaError.message("O comando e o app precisam ser da mesma instalação do Foca.")
        }
    }

    private static func signature(_ code: SecCode) -> Data? {
        var info: CFDictionary?
        var binary: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &binary) == errSecSuccess, let binary,
              SecCodeCopySigningInformation(binary, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoUnique as String] as? Data
    }

    private static func write(_ data: Data, to file: FileHandle) throws {
        try file.write(contentsOf: data)
        shutdown(file.fileDescriptor, SHUT_WR)
    }

    private static func read(_ file: FileHandle, limit: Int) throws -> Data {
        var data = Data()
        while let part = try file.read(upToCount: 65536), !part.isEmpty {
            guard data.count + part.count <= limit else { throw FocaError.message("Mensagem do comando grande demais.") }
            data.append(part)
        }
        guard !data.isEmpty else { throw FocaError.message("Sem resposta do Foca. Confira o resultado antes de repetir.") }
        return data
    }
}
