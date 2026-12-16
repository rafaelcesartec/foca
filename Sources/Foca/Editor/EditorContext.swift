import Foundation

/// Ponte com o editor aberto: o `foca context` pergunta por notificação distribuída onde está a agulha e o que está
/// selecionado, para o agente entender "este zoom" sem a pessoa dizer o segundo. Cada editor aberto responde. Com uma
/// ação (`foca seek`, `foca select`), só o editor da gravação pedida age e responde; `open` vai para o app.
enum EditorContext {
    // Os dois apps podem estar abertos. O comando do Dev só conversa com o editor do Dev.
    private static let prefix = Bundle.main.bundleIdentifier == "app.foca.Foca.dev" ? "app.foca.dev" : "app.foca"
    static let request = Notification.Name("\(prefix).context.request")
    static let reply = Notification.Name("\(prefix).context.reply")
    static let open = Notification.Name("\(prefix).open.request")  // o app abre a gravação `folder` no editor

    /// O item do edits.json no caminho `path`, no formato que o `foca context` devolve (`keep[1]`, `zoom[3]`,
    /// `sounds[0]`, `captions.tracks["pt-BR"][5]` no idioma mostrado); nil se não existe.
    static func selection(_ path: String, in edits: Edits) -> EditorSelection? {
        guard path.hasSuffix("]"), let open = path.lastIndex(of: "["),
              let i = Int(path[path.index(after: open)..<path.index(before: path.endIndex)]) else { return nil }
        let array = String(path[..<open])
        let item: EditorSelection? = switch array {
        case "keep": .clip(i)
        case "zoom": .zoom(i)
        case "sounds": .media(.audio, i)
        default: edits.captions.map { array == "captions.tracks[\"\($0.language)\"]" } == true ? .caption(i) : nil
        }
        return item.flatMap { describe($0, in: edits) != nil ? $0 : nil }
    }

    /// Se o caminho `path` é a pasta `folder` (links simbólicos, "/./" e a barra no fim não contam).
    static func same(_ folder: URL, _ path: String) -> Bool {
        folder.standardizedFileURL.resolvingSymlinksInPath().path == URL(filePath: path).standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// O que um editor responde. A agulha em tempo da gravação, como no edits.json; a seleção traz o caminho e o
    /// valor dela no edits.json, para o agente mudar ali mesmo.
    static func describe(_ project: Project, edits: Edits, selection: EditorSelection?, editedTime: Double,
                         playing: Bool, focusedAt: Date) -> [String: Any] {
        var context: [String: Any] = [
            "recording": project.name, "folder": project.folder.path, "editsFile": project.editsURL.path,
            "playhead": Timeline(keep: edits.keep).sourceTime(editedTime), "playheadEdited": editedTime,
            "playing": playing, "focusedAt": focusedAt.timeIntervalSince1970,
            // A faixa da gravação: o que cada trecho escolheu à mão está no `sources` dele, em keep[i].
            "shown": edits.shown.map(\.rawValue).sorted(), "autoCamera": edits.autoCamera, "zoomScale": edits.zoomScale,
        ]
        if let selected = selection.flatMap({ describe($0, in: edits) }) { context["selection"] = selected }
        return context
    }

    private static func describe(_ selection: EditorSelection, in edits: Edits) -> [String: Any]? {
        switch selection {
        case .clip(let i): item(edits.keep, i, "keep")
        case .zoom(let i): item(edits.zoom, i, "zoom")
        case .media(let kind, let i): item(edits[keyPath: kind.clips], i, "sounds")
        case .caption(let i): edits.captions.flatMap { item($0.tracks[$0.language], i, "captions.tracks[\"\($0.language)\"]") }
        }
    }

    private static func item<T: Encodable>(_ array: [T]?, _ i: Int, _ path: String) -> [String: Any]? {
        guard let array, array.indices.contains(i), let data = try? JSONEncoder().encode(array[i]),
              let value = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return ["path": "\(path)[\(i)]", "value": value]
    }

    /// Pergunta aos editores abertos (ou ao app, com `open`) e junta as respostas que chegam em `timeout`; o usado
    /// por último vem primeiro. `info`: a ação e a gravação, num pedido que não é só o contexto.
    @MainActor
    static func ask(_ name: Notification.Name = request, _ info: [String: String] = [:],
                    timeout: Duration = .milliseconds(500)) async -> [[String: Any]] {
        let center = DistributedNotificationCenter.default()
        let token = UUID().uuidString
        let replies = Replies()
        let observer = center.addObserver(forName: reply, object: token, queue: .main) { note in
            let text = note.userInfo?["context"] as? String
            MainActor.assumeIsolated { text.map { replies.texts.append($0) } }
        }
        defer { center.removeObserver(observer) }
        center.postNotificationName(name, object: token, userInfo: info.isEmpty ? nil : info, deliverImmediately: true)
        // Espera sem prender o thread principal: é por ele que as respostas chegam.
        try? await Task.sleep(for: timeout)
        return replies.texts
            .compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
            .sorted { ($0["focusedAt"] as? Double ?? 0) > ($1["focusedAt"] as? Double ?? 0) }
    }

    @MainActor private final class Replies { var texts: [String] = [] }
}

extension EditorModel {
    /// Responde ao `foca context` enquanto a janela está aberta; devolve o observador para tirar ao fechar.
    func answerContextRequests() -> NSObjectProtocol {
        // O app fora de foco segura notificações distribuídas; o pedido vem com deliverImmediately e passa.
        DistributedNotificationCenter.default().addObserver(forName: EditorContext.request, object: nil, queue: .main) {
            [weak self] note in
            guard let token = note.object as? String else { return }
            let info = note.userInfo as? [String: String] ?? [:]
            MainActor.assumeIsolated { self?.replyContext(to: token, info) }
        }
    }

    private func replyContext(to token: String, _ info: [String: String]) {
        var error: String?
        if let action = info["action"] {
            guard let folder = info["folder"], EditorContext.same(project.folder, folder) else { return }  // é para outro editor
            error = perform(action, info)
        }
        var context = EditorContext.describe(project, edits: edits, selection: selection, editedTime: clock.time,
                                             playing: clock.isPlaying, focusedAt: focusedAt)
        context["error"] = error
        context["handled"] = info["action"]  // o comando sabe que este editor entendeu o pedido
        guard let data = try? JSONSerialization.data(withJSONObject: context) else { return }
        DistributedNotificationCenter.default().postNotificationName(
            EditorContext.reply, object: token, userInfo: ["context": String(decoding: data, as: UTF8.self)],
            deliverImmediately: true)
    }

    /// Faz o que o agente pediu no editor aberto; devolve o erro em português, se houver.
    private func perform(_ action: String, _ info: [String: String]) -> String? {
        switch action {
        case "seek":
            guard let t = info["time"].flatMap(Double.init) else { return "Diga o segundo da gravação." }
            let edited = Timeline(keep: edits.keep).editedTimeOrSplice(t)  // cortado: a emenda onde ele estaria
            if clock.isPlaying, info["play"] == nil { togglePlay() }
            seek(to: edited)
            if info["play"] != nil, !clock.isPlaying { togglePlay() }
        case "select":
            guard let item = info["path"].flatMap({ EditorContext.selection($0, in: edits) }) else {
                return "Item não encontrado: \(info["path"] ?? ""). Veja os caminhos em foca edits."
            }
            selection = item
        default:
            return "Ação desconhecida: \(action)."
        }
        return nil
    }
}
