import AppKit
import Foundation
import Observation
import ServiceManagement

/// التحكم بخيار «تشغيل عند بدء تشغيل الماك». قابل للاستبدال في الاختبارات.
protocol LaunchAtLoginControlling: AnyObject {
    var isEnabled: Bool { get }
    func setEnabled(_ enabled: Bool) throws
}

final class SMAppLaunchAtLogin: LaunchAtLoginControlling {
    var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
        } else {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
        }
    }
}

/// نموذج اللوحة: يجمع الحالات ويدير الإجراءات. كل التبعيات محقونة عشان يُختبر بلا أوامر ولا شبكة حقيقية.
@MainActor
@Observable
final class DashboardModel {
    static let autoCloseOptions = [30, 60, 240, 720, 0]
    static let autoCloseDefaultsKey = "toachat.dashboard.autoCloseMinutes"

    var serviceHealth: ServiceHealth = .unreachable
    var tailscale: TailscaleInfo?
    var tunnelOpen = false
    var tunnelURL: String?
    var localAddress: String?
    var localEndpoints: [LocalEndpointEntry] = []
    var autoCloseTimer: AutoCloseTimer?
    var sleepSuspended = false
    var power: PowerInfo?
    var lastError: String?
    var lastNotice: String?
    private(set) var isBusy = false
    private(set) var isRefreshing = false
    var lastRefreshedAt: Date?
    private(set) var autoCloseMinutes: Int
    private(set) var launchAtLoginEnabled = false

    let confirmRestartNotice = "تشغيل هذا الخيار يعيد تشغيل خدمة الماك لحظيًا، وأي جلسة شغالة تنقطع. متابعة؟"

    @ObservationIgnored private let runner: CommandRunning
    @ObservationIgnored private let cliPath: String?
    @ObservationIgnored private let tailscaleCLIPath: String?
    @ObservationIgnored private let localAddressProvider: () -> String?
    @ObservationIgnored private let configPath: String
    @ObservationIgnored private let port: Int
    @ObservationIgnored private let session: URLSession
    @ObservationIgnored private let sleepGuard: SleepHolding
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let copyToPasteboard: (String) -> Void
    @ObservationIgnored private let notifyUser: (String) -> Void
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let launchAtLogin: LaunchAtLoginControlling
    @ObservationIgnored private let fileManager: FileManager

    init(
        runner: CommandRunning = ProcessRunner(),
        cliPath: String? = ServiceTool.cliPath(),
        tailscaleCLIPath: String? = TailscaleTool.cliPath(),
        localAddressProvider: @escaping () -> String? = { LocalNetworkAddress.currentIPv4() },
        configPath: String = ServiceTool.configPath,
        port: Int = ServiceTool.defaultPort,
        session: URLSession = .shared,
        sleepGuard: SleepHolding = IOPMSleepGuard(),
        now: @escaping () -> Date = Date.init,
        copyToPasteboard: @escaping (String) -> Void = { text in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        },
        notifyUser: @escaping (String) -> Void = { _ in
            NSSound(named: NSSound.Name("Glass"))?.play()
            NSApp.requestUserAttention(.informationalRequest)
        },
        defaults: UserDefaults = .standard,
        launchAtLogin: LaunchAtLoginControlling = SMAppLaunchAtLogin(),
        fileManager: FileManager = .default
    ) {
        self.runner = runner
        self.cliPath = cliPath
        self.tailscaleCLIPath = tailscaleCLIPath
        self.localAddressProvider = localAddressProvider
        self.configPath = configPath
        self.port = port
        self.session = session
        self.sleepGuard = sleepGuard
        self.now = now
        self.copyToPasteboard = copyToPasteboard
        self.notifyUser = notifyUser
        self.defaults = defaults
        self.launchAtLogin = launchAtLogin
        self.fileManager = fileManager
        if let stored = defaults.object(forKey: Self.autoCloseDefaultsKey) as? Int {
            self.autoCloseMinutes = stored
        } else {
            self.autoCloseMinutes = 720
        }
        try? sleepGuard.start()
        sleepSuspended = sleepGuard.isHolding
        launchAtLoginEnabled = launchAtLogin.isEnabled
        localEndpoints = LocalEndpointDirectory.load(defaults: defaults)
    }

    private var controller: RemoteAccessController {
        RemoteAccessController(runner: runner, cliPath: cliPath, configPath: configPath, port: port)
    }

    var summary: (level: HealthLevel, text: String) {
        HealthSummary.evaluate(
            service: serviceHealth,
            tailscale: tailscale,
            tunnelOpen: tunnelOpen,
            sleepSuspended: sleepSuspended,
            power: power,
            localAvailable: localAddress != nil
        )
    }

    var menuBarIconName: String {
        switch summary.level {
        case .ok: return "checkmark.circle"
        case .warn: return "exclamationmark.triangle"
        case .bad: return "xmark.circle"
        }
    }

    /// عنوان الماك المحلي على الشبكة.
    var localURL: String? {
        guard let localAddress, !localAddress.isEmpty else { return nil }
        return "http://\(localAddress):\(port)"
    }

    var localPort: Int {
        readConfig()?.port ?? port
    }

    func url(for endpoint: LocalEndpointEntry) -> String {
        endpoint.url(port: localPort)
    }

    /// الرابط الجاهز للجوال: رابط النفق لما يكون مفتوح، وإلا العنوان المحلي، وإلا رابط Tailscale.
    var phoneURL: String? {
        if tunnelOpen, let tunnelURL { return tunnelURL }
        if let localURL { return localURL }
        if let dnsName = tailscale?.dnsName, !dnsName.isEmpty { return "https://\(dnsName)" }
        return nil
    }

    func copyPhoneURL() {
        guard let phoneURL else { return }
        copyToPasteboard(phoneURL)
    }

    func dismissError() {
        lastError = nil
    }

    func dismissNotice() {
        lastNotice = nil
    }

    func setAutoCloseMinutes(_ minutes: Int) {
        autoCloseMinutes = minutes
        defaults.set(minutes, forKey: Self.autoCloseDefaultsKey)
        if tunnelOpen {
            if minutes > 0 {
                autoCloseTimer = .starting(minutes: minutes, now: now())
            } else {
                autoCloseTimer = nil
            }
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        lastError = nil
        do {
            try launchAtLogin.setEnabled(enabled)
            launchAtLoginEnabled = launchAtLogin.isEnabled
        } catch {
            launchAtLoginEnabled = launchAtLogin.isEnabled
            lastError = "تعذّر تحديث خيار التشغيل مع بداية الماك."
        }
    }

    private func readConfig() -> ServiceConfig? {
        try? ServiceConfigReader.read(fromFile: configPath, fileManager: fileManager)
    }

    private func describe(_ error: Error) -> String {
        switch error {
        case RemoteAccessError.cliUnavailable:
            return "أداة خدمة الماك غير موجودة على هذا الجهاز."
        case RemoteAccessError.commandFailed:
            return "تعذّر تنفيذ الأمر على خدمة الماك. أعد المحاولة."
        default:
            return "تعذّر تنفيذ الأمر. أعد المحاولة."
        }
    }

    private func runAsync(_ executable: String, _ arguments: [String]) async throws -> CommandResult {
        let runner = self.runner
        return try await Task.detached(priority: .userInitiated) {
            try runner.run(executable, arguments)
        }.value
    }

    private func loadTailscale() async -> TailscaleInfo? {
        let runner = self.runner
        let cliPath = self.tailscaleCLIPath
        return await Task.detached(priority: .userInitiated) {
            try? TailscaleReader(runner: runner, cliPath: cliPath).read()
        }.value
    }

    private func loadPower() async -> PowerInfo? {
        let runner = self.runner
        return await Task.detached(priority: .userInitiated) {
            try? PowerInfoReader.read(runner: runner)
        }.value
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await refreshNow()
    }

    private func refreshNow() async {
        if let config = readConfig() {
            serviceHealth = await ServiceProbe.probe(config: config, session: session)
            tunnelOpen = config.hasRemote
            if tunnelOpen {
                tunnelURL = await controller.currentURL(config: config, session: session)
            } else {
                tunnelURL = nil
                autoCloseTimer = nil
            }
        } else {
            serviceHealth = .unreachable
            tunnelOpen = false
            tunnelURL = nil
            autoCloseTimer = nil
        }
        tailscale = await loadTailscale()
        localAddress = localAddressProvider()
        if let ip = localAddress {
            localEndpoints = LocalEndpointDirectory.record(ip: ip, defaults: defaults)
        } else {
            localEndpoints = LocalEndpointDirectory.load(defaults: defaults)
        }
        power = await loadPower()
        sleepSuspended = sleepGuard.isHolding
        launchAtLoginEnabled = launchAtLogin.isEnabled
        lastRefreshedAt = now()
    }

    func openTunnel(minutes: Int? = nil) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        lastError = nil
        do {
            try await controller.openAsync()
            tunnelOpen = true
            let chosen = minutes ?? autoCloseMinutes
            autoCloseTimer = chosen > 0 ? .starting(minutes: chosen, now: now()) : nil
            lastNotice = "OpenTunnel مفتوح. انسخ الرابط الجديد للجوال."
            await refreshNow()
            if tunnelOpen, tunnelURL == nil {
                for _ in 0..<8 {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    if let config = readConfig(),
                       let url = await controller.currentURL(config: config, session: session) {
                        tunnelURL = url
                        break
                    }
                }
            }
        } catch {
            lastError = describe(error)
        }
    }

    func closeTunnel() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        await performClose(autoClosed: false)
    }

    private func performClose(autoClosed: Bool) async {
        lastError = nil
        do {
            try await controller.closeAsync()
            tunnelOpen = false
            tunnelURL = nil
            autoCloseTimer = nil
            if autoClosed {
                let message = "تم إغلاق OpenTunnel تلقائيًا بعد انتهاء المدة."
                lastNotice = message
                notifyUser(message)
            } else {
                lastNotice = "تم إيقاف OpenTunnel."
            }
            await refreshNow()
        } catch {
            lastError = describe(error)
        }
    }

    func tick() async {
        guard tunnelOpen, let autoCloseTimer, autoCloseTimer.isExpired(now: now()), !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        await performClose(autoClosed: true)
    }

    func setSleepGuard(_ on: Bool) {
        if on {
            try? sleepGuard.start()
        } else {
            sleepGuard.stop()
        }
        sleepSuspended = sleepGuard.isHolding
    }

    func prepareServe() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        lastError = nil
        guard let tailscaleCLIPath else {
            lastError = "أداة Tailscale غير موجودة على هذا الجهاز."
            return
        }
        let portString = String(readConfig()?.port ?? port)
        do {
            let result = try await runAsync(tailscaleCLIPath, ["serve", "--bg", portString])
            if result.exitCode != 0 {
                lastError = "تعذّر تجهيز Tailscale Serve. تأكد من تفعيل HTTPS Certificates من لوحة Tailscale."
            } else {
                lastNotice = "تم تجهيز Tailscale Serve."
            }
            await refreshNow()
        } catch {
            lastError = describe(error)
        }
    }

    func restartService() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        lastError = nil
        guard let cliPath else {
            lastError = "أداة خدمة الماك غير موجودة على هذا الجهاز."
            return
        }
        do {
            let result = try await runAsync(cliPath, ["service", "restart"])
            if result.exitCode != 0 {
                lastError = "تعذّر إعادة تشغيل خدمة الماك."
            } else {
                lastNotice = "تم طلب إعادة تشغيل خدمة الماك."
            }
            await refreshNow()
        } catch {
            lastError = describe(error)
        }
    }
}
