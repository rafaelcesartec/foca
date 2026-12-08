import Foundation

/// O que o Foca conta, com o aceite da pessoa (lista fixa). Qualquer camada avisa com `Usage.x.post(…)`, sem conhecer quem
/// envia: o App escuta `Usage.notification` e só manda adiante se a pessoa aceitou.
enum Usage: String, CaseIterable, Sendable {
    case appOpened = "app_opened"
    case recordingStarted = "recording_started"
    case recordingFinished = "recording_finished"
    case recordingFailed = "recording_failed"
    case editorOpened = "editor_opened"
    case exportStarted = "export_started"
    case exportFinished = "export_finished"
    case exportFailed = "export_failed"
    case captionsGenerated = "captions_generated"
    case silencesCut = "silences_cut"
    case inspectorTabOpened = "inspector_tab_opened"

    static let notification = Notification.Name("app.foca.usage")

    /// Só número, sim/não ou o nome de um caso de enum: texto solto (nome de arquivo, o que a pessoa digitou) não tem como entrar.
    struct Value: Sendable {
        /// Double, Bool ou String (o `rawValue` do caso).
        let plain: any Sendable
        private init(_ plain: any Sendable) { self.plain = plain }

        static func number(_ value: Double) -> Value { Value(value) }
        static func flag(_ value: Bool) -> Value { Value(value) }
        static func name<E: RawRepresentable & CaseIterable>(_ value: E) -> Value where E.RawValue == String { Value(value.rawValue) }
    }

    /// O que chega a quem envia: o erro já sem a descrição, que pode ter caminho ou nome de arquivo.
    struct Report: Sendable {
        let event: Usage
        let properties: [String: Value]
        let error: (domain: String, code: Int)?
    }

    func report(_ properties: [String: Value] = [:], error: Error? = nil) -> Report {
        let ns = error.map { $0 as NSError }
        return Report(event: self, properties: properties, error: ns.map { ($0.domain, $0.code) })
    }

    static let modalNotification = Notification.Name("app.foca.modal")

    /// Roda um alerta ou painel modal avisando o App ao abrir (`true`) e ao fechar (`false`), para ele pausar o detector de
    /// travamento: aberto de dentro de uma Task, o modal segura a fila principal até a resposta, e ler o alerta viraria travamento.
    static func modal<T>(_ run: () -> T) -> T {
        NotificationCenter.default.post(name: modalNotification, object: true)
        defer { NotificationCenter.default.post(name: modalNotification, object: false) }
        return run()
    }

    func post(_ properties: [String: Value] = [:], error: Error? = nil) {
        NotificationCenter.default.post(name: Self.notification, object: report(properties, error: error))
    }
}
