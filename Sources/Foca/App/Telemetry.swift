import Darwin
import Foundation
import PostHog
import Sentry
import Synchronization

/// Relatórios de falha e travamento (Sentry) e dados anônimos de uso (PostHog), só com o aceite da pessoa
/// (`SettingsKey.sharesUsage`). Único lugar que conhece os dois SDKs. Nada liga antes do "sim": o PostHog já faz um pedido
/// de rede no `setup`. Iniciado só pelo `AppDelegate`: o comando `foca` e os testes não mandam nada.
enum Telemetry {
    // Chaves públicas de envio (só deixam mandar, não ler); vazia, aquele SDK não liga.
    static let sentryDSN = "https://149432f8b03ac714a3850e44c70d5671@o4512562273255424.ingest.de.sentry.io/4512562275221584"
    static let postHogToken = "phc_pruZB9pNQ6nfsx47tcnm85DycfS6qdZTsopHA2yC8PNX"
    static let postHogHost = "https://eu.i.posthog.com"
    static let privacyURL = URL(string: "https://foca.rafaelcesar.com/privacy/")!

    /// Sem nenhuma chave, o Foca nem pergunta, e os Ajustes não mostram a seção.
    static var isConfigured: Bool { !sentryDSN.isEmpty || !postHogToken.isEmpty }

    /// A escolha da pessoa; nil: nunca perguntado.
    static func sharesUsage(defaults: UserDefaults = .standard) -> Bool? {
        defaults.object(forKey: SettingsKey.sharesUsage) as? Bool
    }

    /// O que o Foca está fazendo, no contexto de cada falha.
    enum Activity: String, CaseIterable, Sendable { case idle, recording, editing, exporting }

    /// Gravação vence exportação, que vence edição.
    static func activity(recording: Bool, exporting: Bool, editing: Bool) -> Activity {
        recording ? .recording : exporting ? .exporting : editing ? .editing : .idle
    }

    /// O uso de CPU do processo em %, entre duas amostras (passa de 100 com mais de um núcleo ocupado).
    static func cpuPercent(used: TimeInterval, elapsed: TimeInterval) -> Double {
        elapsed > 0 ? max(0, used / elapsed * 100) : 0
    }

    /// Troca a pasta pessoal (a atual e qualquer /Users/<nome>) por "~": o nome da conta não sai do Mac.
    static func scrubbed(_ text: String, home: String = NSHomeDirectory()) -> String {
        let withoutHome = home.count > 1 ? text.replacingOccurrences(of: home, with: "~") : text
        return withoutHome.replacing(/\/Users\/[^\/\s]+/, with: "~")
    }

    // MARK: Ligar e desligar

    private struct State {
        var on = false
        var activity = Activity.idle
        var timer: DispatchSourceTimer?
        var lastSample = (cpu: 0.0, at: 0.0)
    }
    private static let state = Mutex(State())

    private static var channel: String { UpdateChannel(info: Bundle.main.infoDictionary)?.rawValue ?? "local" }

    /// Ao abrir o app: escuta os `Usage` (e os modais, para pausar o detector de travamento), liga se a pessoa já aceitou e conta a abertura. `quiet`: abriu sem janela.
    static func launch(quiet: Bool) {
        NotificationCenter.default.addObserver(forName: Usage.notification, object: nil, queue: nil) { note in
            if let report = note.object as? Usage.Report { record(report) }
        }
        NotificationCenter.default.addObserver(forName: Usage.modalNotification, object: nil, queue: nil) { note in
            guard !sentryDSN.isEmpty, state.withLock({ $0.on }) else { return }
            note.object as? Bool == true ? SentrySDK.pauseAppHangTracking() : SentrySDK.resumeAppHangTracking()
        }
        if sharesUsage() == true { start() }
        Usage.appOpened.post(["quiet": .flag(quiet)])
        // Só para conferir o envio de ponta a ponta no build local: FOCA_TELEMETRY_TEST=hang trava o app 5 s, =crash o derruba.
        if channel == "local", let test = ProcessInfo.processInfo.environment["FOCA_TELEMETRY_TEST"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                if test == "hang" { Thread.sleep(forTimeInterval: 5) }
                if test == "crash" { fatalError("FOCA_TELEMETRY_TEST=crash") }
            }
        }
    }

    /// A escolha do alerta ou dos Ajustes: guarda e liga ou desliga os dois na hora.
    static func setSharesUsage(_ on: Bool, defaults: UserDefaults = .standard) {
        defaults.set(on, forKey: SettingsKey.sharesUsage)
        on ? start() : stop()
    }

    static func setActivity(_ activity: Activity) {
        state.withLock { $0.activity = activity }
    }

    private static func start() {
        guard isConfigured, state.withLock({ s in defer { s.on = true }; return !s.on }) else { return }
        if !sentryDSN.isEmpty {
            startSentry()
            if Usage.isModalOpen { SentrySDK.pauseAppHangTracking() }  // o alerta de gravação recuperada abre antes do Sentry
            startSampler()
        }
        if !postHogToken.isEmpty { startPostHog() }
    }

    /// Desliga os dois e apaga o que eles guardaram no disco.
    private static func stop() {
        let (wasOn, timer) = state.withLock { s in
            defer { s.on = false; s.timer = nil }
            return (s.on, s.timer)
        }
        timer?.cancel()
        // Recusar no alerta chega aqui sem nenhum SDK ligado: só fecha o que foi aberto.
        if wasOn, !sentryDSN.isEmpty { SentrySDK.close() }
        if !postHogToken.isEmpty {
            if wasOn { PostHogSDK.shared.close() }
            try? FileManager.default.removeItem(at: support.appending(path: postHogToken))
            // O PostHog guarda a versão vista mesmo sem mandar o evento de instalação.
            for key in ["PHGVersionKey", "PHGBuildKeyV2"] { UserDefaults.standard.removeObject(forKey: key) }
        }
        try? FileManager.default.removeItem(at: support.appending(path: "Telemetry"))
    }

    /// A pasta do Foca no Application Support, onde o PostHog guarda a fila (numa subpasta com o token).
    static var support: URL {
        URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "app.foca.Foca", directoryHint: .isDirectory)
    }

    // MARK: Acontecimentos

    private static func record(_ report: Usage.Report) {
        guard state.withLock({ $0.on }) else { return }
        let properties = report.properties.mapValues(\.plain)
        if !sentryDSN.isEmpty {
            let crumb = Breadcrumb(level: .info, category: "uso")
            crumb.message = report.event.rawValue
            for (key, value) in properties { crumb.setData(value: value, key: key) }
            SentrySDK.addBreadcrumb(crumb)
            if let error = report.error, !error.expected {
                // Montado à mão: o `capture(error:)` levaria a descrição, que pode ter caminho.
                let event = Event(level: .error)
                event.exceptions = [Exception(value: "code \(error.code)", type: error.domain)]
                SentrySDK.capture(event: event)
            }
        }
        if !postHogToken.isEmpty {
            var sent = properties
            if let error = report.error {
                sent["error_domain"] = error.domain
                sent["error_code"] = error.code
            }
            PostHogSDK.shared.capture(report.event.rawValue, properties: sent)
        }
    }

    // MARK: Sentry

    private static func startSentry() {
        let channel = channel
        let cache = support.appending(path: "Telemetry/sentry", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        SentrySDK.start { o in
            o.dsn = sentryDSN
            o.environment = channel
            o.cacheDirectoryPath = cache.path
            o.shutdownTimeInterval = 0
            o.enableCrashHandler = true
            o.enableAppHangTracking = true
            o.appHangTimeoutInterval = 2
            o.attachStacktrace = true
            o.maxBreadcrumbs = 50
            o.enableSwizzling = false
            // Ligado, faria o Foca cair nas exceções do AppKit que hoje ele engole.
            o.enableUncaughtNSExceptionReporting = false
            o.sendDefaultPii = false
            o.enableAutoSessionTracking = false
            o.sendClientReports = false
            o.enableAutoBreadcrumbTracking = false
            o.enableNetworkBreadcrumbs = false
            o.enableNetworkTracking = false
            o.enableCaptureFailedRequests = false
            o.enableAutoPerformanceTracing = false
            o.enableFileIOTracing = false
            o.enableDataSwizzling = false
            o.enableCoreDataTracing = false
            o.enableMetricKit = false
            o.enableWatchdogTerminationTracking = false
            o.enableLogs = false
            o.enableSpotlight = false
            o.beforeSend = { cleaned($0) }
        }
    }

    /// Tira do evento o que identifica a pessoa ou o Mac, e o nome da conta dos caminhos.
    private static func cleaned(_ event: Event) -> Event {
        event.user = nil
        event.serverName = nil
        event.request = nil
        if var context = event.context {
            context["culture"] = nil
            context["user info"] = nil
            context["app"]?["device_app_hash"] = nil
            context["device"]?["locale"] = nil
            event.context = context
        }
        event.debugMeta?.forEach { $0.codeFile = $0.codeFile.map { scrubbed($0) } }
        let stacktraces = [event.stacktrace] + (event.threads ?? []).map(\.stacktrace) + (event.exceptions ?? []).map(\.stacktrace)
        stacktraces.compactMap { $0 }.flatMap(\.frames).forEach { $0.package = $0.package.map { scrubbed($0) } }
        event.exceptions?.forEach { $0.value = $0.value.map { scrubbed($0) } }
        return event
    }

    /// A cada 5 s, o estado do Mac e do Foca vai para o contexto `foca` de uma falha. Fora da main: se ela travar, a amostra segue.
    private static func startSampler() {
        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        timer.schedule(deadline: .now(), repeating: 5)
        timer.setEventHandler { sample() }
        state.withLock {
            $0.timer = timer
            $0.lastSample = (cpuSeconds(), ProcessInfo.processInfo.systemUptime)
        }
        timer.resume()
    }

    private static func sample() {
        let used = cpuSeconds(), now = ProcessInfo.processInfo.systemUptime
        let (cpu, activity) = state.withLock { s in
            defer { s.lastSample = (used, now) }
            return (cpuPercent(used: used - s.lastSample.cpu, elapsed: now - s.lastSample.at), s.activity)
        }
        var load = [0.0, 0, 0]
        getloadavg(&load, 3)
        let context: [String: Any] = [
            "cpu_percent": cpu.rounded(),
            "memory_mb": Relaunch.footprint / 1_048_576,
            "system_load": load[0] / Double(ProcessInfo.processInfo.activeProcessorCount),
            "memory_pressure": sysctlInt("kern.memorystatus_vm_pressure_level"),  // 1 normal, 2 atenção, 4 crítica
            "memory_free_percent": sysctlInt("kern.memorystatus_level"),
            "thermal_state": ProcessInfo.processInfo.thermalState.rawValue,
            "activity": activity.rawValue,
        ]
        SentrySDK.configureScope { $0.setContext(value: context, key: "foca") }
    }

    private static func cpuSeconds() -> TimeInterval {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }

    private static func sysctlInt(_ name: String) -> Int {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname(name, &value, &size, nil, 0) == 0 ? Int(value) : -1
    }

    // MARK: PostHog

    // O idioma do Mac sai também, como o `device.locale` do Sentry.
    private static let removedProperties = ["$timezone", "$screen_width", "$screen_height", "$network_wifi", "$network_cellular", "$locale"]

    private static func startPostHog() {
        let config = PostHogConfig(projectToken: postHogToken, host: postHogHost)
        config.personProfiles = .never
        config.disableGeoIp = true
        config.preloadFeatureFlags = false
        config.sendFeatureFlagEvent = false
        config.setDefaultPersonProperties = false
        config.captureApplicationLifecycleEvents = false
        config.captureScreenViews = false
        config.enableSwizzling = false
        config.capturePushNotificationOpened = false
        config.capturePushNotificationSubscriptions = false
        config.flushAt = 5
        config.setBeforeSend { event in
            for key in removedProperties { event.properties[key] = nil }
            return event
        }
        PostHogSDK.shared.setup(config)
        PostHogSDK.shared.register(["channel": channel])
    }
}
