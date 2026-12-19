import XCTest
@testable import TOAChatControl

struct RecordedCall: Equatable {
    let executable: String
    let arguments: [String]
}

/// مشغّل أوامر بديل يحاكي خدمة الماك: يحدّث ملف الإعداد عند `service set remote …`.
final class ToggleRunner: CommandRunning, @unchecked Sendable {
    let configPath: String
    private(set) var calls: [RecordedCall] = []
    var failSetRemote = false

    init(configPath: String) {
        self.configPath = configPath
    }

    func run(_ executable: String, _ arguments: [String]) throws -> CommandResult {
        calls.append(RecordedCall(executable: executable, arguments: arguments))
        if arguments.count == 4, arguments[0] == "service", arguments[1] == "set", arguments[2] == "remote" {
            if failSetRemote {
                return CommandResult(exitCode: 1, stdout: "", stderr: "boom")
            }
            let open = arguments[3] == "true"
            let json = open
                ? #"{"password":"p","remote":{"route":"abc"}}"#
                : #"{"password":"p","remoteAccepted":true}"#
            try? json.write(toFile: configPath, atomically: true, encoding: .utf8)
            return CommandResult(exitCode: 0, stdout: "", stderr: "")
        }
        if arguments == ["status", "--json"] {
            let json = #"{"BackendState":"Running","CertDomains":["studio-mac.tailnet-example.ts.net"],"Self":{"DNSName":"studio-mac.tailnet-example.ts.net."}}"#
            return CommandResult(exitCode: 0, stdout: json, stderr: "")
        }
        if arguments == ["serve", "status"] {
            return CommandResult(exitCode: 0, stdout: "No serve config", stderr: "")
        }
        if arguments == ["-g"] {
            return CommandResult(exitCode: 0, stdout: " sleep                1", stderr: "")
        }
        return CommandResult(exitCode: 0, stdout: "", stderr: "")
    }
}

final class Box<Value> {
    var value: Value
    init(_ value: Value) { self.value = value }
}

final class FakeLaunchAtLogin: LaunchAtLoginControlling {
    var enabled: Bool
    init(enabled: Bool = false) { self.enabled = enabled }
    var isEnabled: Bool { enabled }
    func setEnabled(_ value: Bool) throws { enabled = value }
}

@MainActor
final class DashboardModelTests: XCTestCase {
    private var session: URLSession!
    private var configPath: String!

    override func setUp() {
        super.setUp()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        session = URLSession(configuration: configuration)
        configPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("dash-\(UUID().uuidString).json").path
        try? #"{"password":"p","remoteAccepted":true}"#.write(toFile: configPath, atomically: true, encoding: .utf8)
        StubURLProtocol.handler = { _ in
            (200, Data(#"{"version":"2.5.1","urls":["https://new-url.example"]}"#.utf8))
        }
    }

    override func tearDown() {
        StubURLProtocol.handler = nil
        session = nil
        if let configPath { try? FileManager.default.removeItem(atPath: configPath) }
        super.tearDown()
    }

    private func makeModel(
        runner: ToggleRunner,
        cliPath: String? = "/fake/cli",
        tailscaleCLIPath: String? = "/fake/tailscale",
        now: @escaping () -> Date = { Date(timeIntervalSince1970: 5000) },
        copied: Box<String> = Box(""),
        notified: Box<[String]> = Box([]),
        defaults: UserDefaults? = nil,
        launchAtLogin: LaunchAtLoginControlling = FakeLaunchAtLogin()
    ) -> DashboardModel {
        let suite = defaults ?? UserDefaults(suiteName: "dashboard-tests-\(UUID().uuidString)")!
        return DashboardModel(
            runner: runner,
            cliPath: cliPath,
            tailscaleCLIPath: tailscaleCLIPath,
            configPath: runner.configPath,
            port: 49374,
            session: session,
            sleepGuard: IOPMSleepGuard(),
            now: now,
            copyToPasteboard: { copied.value = $0 },
            notifyUser: { notified.value.append($0) },
            defaults: suite,
            launchAtLogin: launchAtLogin
        )
    }

    func testOpenTunnelStartsTimerAndConfirmNoticePresent() async {
        let runner = ToggleRunner(configPath: configPath)
        let fixedNow = Date(timeIntervalSince1970: 1000)
        let model = makeModel(runner: runner, now: { fixedNow })

        await model.openTunnel(minutes: 60)

        XCTAssertTrue(model.tunnelOpen)
        XCTAssertEqual(model.autoCloseTimer?.deadline, fixedNow.addingTimeInterval(3600))
        XCTAssertTrue(model.confirmRestartNotice.contains("يعيد"))
    }

    func testOpenTunnelRefreshesURLFromProbe() async {
        let runner = ToggleRunner(configPath: configPath)
        let model = makeModel(runner: runner)

        await model.openTunnel(minutes: 60)

        XCTAssertEqual(model.tunnelURL, "https://new-url.example")
        XCTAssertEqual(model.serviceHealth, .running(version: "2.5.1"))
    }

    func testRefreshSetsUnreachableWhenProbeFails() async {
        let runner = ToggleRunner(configPath: configPath)
        let model = makeModel(runner: runner)
        StubURLProtocol.handler = nil

        await model.refresh()

        XCTAssertEqual(model.serviceHealth, .unreachable)
        XCTAssertEqual(model.summary.level, .bad)
    }

    func testCloseTunnelClearsURL() async {
        let runner = ToggleRunner(configPath: configPath)
        let model = makeModel(runner: runner)
        await model.openTunnel(minutes: 60)
        XCTAssertEqual(model.tunnelURL, "https://new-url.example")

        await model.closeTunnel()

        XCTAssertFalse(model.tunnelOpen)
        XCTAssertNil(model.tunnelURL)
        XCTAssertNil(model.autoCloseTimer)
    }

    func testCopyPhoneURLPrefersTailscaleWhenTunnelClosed() {
        let runner = ToggleRunner(configPath: configPath)
        let copied = Box("")
        let model = makeModel(runner: runner, copied: copied)
        model.tailscale = TailscaleInfo(
            backend: .running,
            dnsName: "studio-mac.tailnet-example.ts.net",
            httpsEnabled: true,
            onlinePeers: 1,
            totalPeers: 1,
            exitNodeName: nil,
            serveConfigured: true
        )
        model.tunnelOpen = false

        XCTAssertEqual(model.phoneURL, "https://studio-mac.tailnet-example.ts.net")
        model.copyPhoneURL()
        XCTAssertEqual(copied.value, "https://studio-mac.tailnet-example.ts.net")
    }

    func testPhoneURLUsesTunnelWhenOpen() {
        let runner = ToggleRunner(configPath: configPath)
        let model = makeModel(runner: runner)
        model.tunnelOpen = true
        model.tunnelURL = "https://tunnel.example"
        XCTAssertEqual(model.phoneURL, "https://tunnel.example")
    }

    func testPhoneURLPrefersLocalAddressWhenTunnelClosed() {
        let runner = ToggleRunner(configPath: configPath)
        let model = makeModel(runner: runner)
        model.tunnelOpen = false
        model.localAddress = "192.168.1.50"
        XCTAssertEqual(model.localURL, "http://192.168.1.50:49374")
        XCTAssertEqual(model.phoneURL, "http://192.168.1.50:49374")
    }

    func testServeAndRestartBuildExpectedCommands() async {
        let runner = ToggleRunner(configPath: configPath)
        let model = makeModel(runner: runner)

        await model.prepareServe()
        XCTAssertTrue(runner.calls.contains(RecordedCall(executable: "/fake/tailscale", arguments: ["serve", "--bg", "49374"])))

        await model.restartService()
        XCTAssertTrue(runner.calls.contains(RecordedCall(executable: "/fake/cli", arguments: ["service", "restart"])))
    }

    func testRestartNoticeIsNonEmptyAndArabic() {
        let runner = ToggleRunner(configPath: configPath)
        let model = makeModel(runner: runner)
        XCTAssertTrue(model.confirmRestartNotice.contains("يعيد"))
    }

    func testAutoCloseRunsWhenTimerExpires() async {
        let runner = ToggleRunner(configPath: configPath)
        let clock = Box(Date(timeIntervalSince1970: 1000))
        let model = makeModel(runner: runner, now: { clock.value })
        await model.openTunnel(minutes: 60)
        XCTAssertTrue(model.tunnelOpen)

        clock.value = clock.value.addingTimeInterval(3601)
        await model.tick()

        XCTAssertFalse(model.tunnelOpen)
        XCTAssertNil(model.tunnelURL)
        XCTAssertTrue(runner.calls.contains(RecordedCall(executable: "/fake/cli", arguments: ["service", "set", "remote", "false"])))
    }

    func testTickDoesNothingBeforeExpiry() async {
        let runner = ToggleRunner(configPath: configPath)
        let clock = Box(Date(timeIntervalSince1970: 1000))
        let model = makeModel(runner: runner, now: { clock.value })
        await model.openTunnel(minutes: 60)
        clock.value = clock.value.addingTimeInterval(1800)
        let callsBefore = runner.calls.count

        await model.tick()

        XCTAssertTrue(model.tunnelOpen)
        XCTAssertEqual(runner.calls.count, callsBefore)
    }

    func testMissingCLIRecordsErrorAndDoesNotOpen() async {
        let runner = ToggleRunner(configPath: configPath)
        let model = makeModel(runner: runner, cliPath: nil)

        await model.openTunnel(minutes: 60)

        XCTAssertFalse(model.tunnelOpen)
        XCTAssertNotNil(model.lastError)
        XCTAssertNil(model.autoCloseTimer)
    }

    func testSetSleepGuardToggles() {
        let runner = ToggleRunner(configPath: configPath)
        let model = makeModel(runner: runner)
        XCTAssertTrue(model.sleepSuspended)

        model.setSleepGuard(false)
        XCTAssertFalse(model.sleepSuspended)

        model.setSleepGuard(true)
        XCTAssertTrue(model.sleepSuspended)
    }

    func testOpenTunnelWithoutAutoCloseHasNoTimer() async {
        let runner = ToggleRunner(configPath: configPath)
        let model = makeModel(runner: runner)
        model.setAutoCloseMinutes(0)

        await model.openTunnel()

        XCTAssertTrue(model.tunnelOpen)
        XCTAssertNil(model.autoCloseTimer)
    }

    func testOpenTunnelUsesChosenDuration() async {
        let runner = ToggleRunner(configPath: configPath)
        let fixedNow = Date(timeIntervalSince1970: 2000)
        let model = makeModel(runner: runner, now: { fixedNow })
        model.setAutoCloseMinutes(240)

        await model.openTunnel()

        XCTAssertEqual(model.autoCloseTimer?.deadline, fixedNow.addingTimeInterval(240 * 60))
    }

    func testChangingAutoCloseResetsActiveTimer() async {
        let runner = ToggleRunner(configPath: configPath)
        let clock = Box(Date(timeIntervalSince1970: 3000))
        let model = makeModel(runner: runner, now: { clock.value })
        await model.openTunnel(minutes: 60)
        clock.value = clock.value.addingTimeInterval(100)

        model.setAutoCloseMinutes(240)

        XCTAssertEqual(model.autoCloseTimer?.deadline, clock.value.addingTimeInterval(240 * 60))
    }

    func testTunnelOpenedOutsideDashboardGetsNoAutoCloseTimer() async {
        try? #"{"password":"p","remote":{"route":"abc"}}"#.write(toFile: configPath, atomically: true, encoding: .utf8)
        let runner = ToggleRunner(configPath: configPath)
        let model = makeModel(runner: runner)

        await model.refresh()

        XCTAssertTrue(model.tunnelOpen)
        XCTAssertNil(model.autoCloseTimer)
    }

    func testAutoCloseNotifiesUser() async {
        let runner = ToggleRunner(configPath: configPath)
        let clock = Box(Date(timeIntervalSince1970: 1000))
        let notified = Box<[String]>([])
        let model = makeModel(runner: runner, now: { clock.value }, notified: notified)
        await model.openTunnel(minutes: 60)
        clock.value = clock.value.addingTimeInterval(3601)

        await model.tick()

        XCTAssertEqual(notified.value.count, 1)
        XCTAssertEqual(notified.value.first, "تم إغلاق OpenTunnel تلقائيًا بعد انتهاء المدة.")
        XCTAssertEqual(model.lastNotice, "تم إغلاق OpenTunnel تلقائيًا بعد انتهاء المدة.")
    }

    func testLaunchAtLoginToggle() {
        let runner = ToggleRunner(configPath: configPath)
        let fake = FakeLaunchAtLogin()
        let model = makeModel(runner: runner, launchAtLogin: fake)
        XCTAssertFalse(model.launchAtLoginEnabled)

        model.setLaunchAtLogin(true)
        XCTAssertTrue(model.launchAtLoginEnabled)
        XCTAssertTrue(fake.enabled)

        model.setLaunchAtLogin(false)
        XCTAssertFalse(model.launchAtLoginEnabled)
    }

    func testCommandFailureMessageIsArabicNotRaw() async {
        let runner = ToggleRunner(configPath: configPath)
        runner.failSetRemote = true
        let model = makeModel(runner: runner)

        await model.openTunnel(minutes: 60)

        XCTAssertFalse(model.tunnelOpen)
        let message = model.lastError ?? ""
        XCTAssertFalse(message.contains("boom"))
        XCTAssertTrue(message.contains("تعذّر"))
        XCTAssertFalse(model.isBusy)
    }

    func testRefreshingWithOpenTunnelKeepsDashboardTimer() async {
        let runner = ToggleRunner(configPath: configPath)
        let model = makeModel(runner: runner)
        await model.openTunnel(minutes: 60)
        XCTAssertNotNil(model.autoCloseTimer)

        await model.refresh()

        XCTAssertTrue(model.tunnelOpen)
        XCTAssertNotNil(model.autoCloseTimer)
    }
}
