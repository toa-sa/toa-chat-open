import XCTest
@testable import TOAChatControl

final class AutoCloseTimerTests: XCTestCase {
    func testRemainingAndExpiry() {
        let now = Date(timeIntervalSince1970: 1000)
        let timer = AutoCloseTimer.starting(minutes: 60, now: now)
        XCTAssertEqual(timer.remaining(now: Date(timeIntervalSince1970: 1000 + 1800)), 1800, accuracy: 0.1)
        XCTAssertFalse(timer.isExpired(now: Date(timeIntervalSince1970: 1000 + 3599)))
        XCTAssertTrue(timer.isExpired(now: Date(timeIntervalSince1970: 1000 + 3601)))
    }

    func testRemainingNeverGoesNegative() {
        let now = Date(timeIntervalSince1970: 1000)
        let timer = AutoCloseTimer.starting(minutes: 30, now: now)
        XCTAssertEqual(timer.remaining(now: Date(timeIntervalSince1970: 1000 + 9999)), 0)
    }

    func testFormatUsesLatinDigits() {
        XCTAssertEqual(AutoCloseTimer.format(3600), "60:00")
        XCTAssertEqual(AutoCloseTimer.format(59.4), "1:00")
        XCTAssertEqual(AutoCloseTimer.format(0), "0:00")
    }
}

final class HealthSummaryTests: XCTestCase {
    private func runningTailscale() -> TailscaleInfo {
        TailscaleInfo(backend: .running, dnsName: "studio-mac.tailnet-example.ts.net", httpsEnabled: true,
                      onlinePeers: 3, totalPeers: 5, exitNodeName: "home-router", serveConfigured: true)
    }

    func testBadWhenServiceUnreachable() {
        let result = HealthSummary.evaluate(service: .unreachable, tailscale: runningTailscale(),
                                            tunnelOpen: false, sleepSuspended: true, power: nil)
        XCTAssertEqual(result.level, .bad)
        XCTAssertTrue(result.text.contains("ما ترد"))
    }

    func testBadWhenUnauthorized() {
        let result = HealthSummary.evaluate(service: .unauthorized, tailscale: runningTailscale(),
                                            tunnelOpen: false, sleepSuspended: true, power: nil)
        XCTAssertEqual(result.level, .bad)
        XCTAssertTrue(result.text.contains("كلمة السر"))
    }

    func testWarnWhenTunnelOpen() {
        let result = HealthSummary.evaluate(service: .running(version: "2.5.1"), tailscale: runningTailscale(),
                                            tunnelOpen: true, sleepSuspended: true, power: nil)
        XCTAssertEqual(result.level, .warn)
        XCTAssertTrue(result.text.contains("مفتوح"))
    }

    func testWarnBothTailscaleAndTunnelOpenTogether() {
        let result = HealthSummary.evaluate(service: .running(version: "2.5.1"), tailscale: runningTailscale(),
                                            tunnelOpen: true, sleepSuspended: true, power: nil)
        XCTAssertEqual(result.level, .warn)
        XCTAssertTrue(result.text.contains("Tailscale"))
        XCTAssertTrue(result.text.contains("OpenTunnel"))
    }

    func testWarnWhenTailscaleStopped() {
        let stopped = TailscaleInfo(backend: .stopped, dnsName: nil, httpsEnabled: false,
                                    onlinePeers: 0, totalPeers: 0, exitNodeName: nil, serveConfigured: false)
        let result = HealthSummary.evaluate(service: .running(version: "2.5.1"), tailscale: stopped,
                                            tunnelOpen: false, sleepSuspended: true, power: nil)
        XCTAssertEqual(result.level, .warn)
        XCTAssertTrue(result.text.contains("Tailscale"))
    }

    func testWarnWhenNeedsLogin() {
        let needsLogin = TailscaleInfo(backend: .needsLogin, dnsName: nil, httpsEnabled: false,
                                       onlinePeers: 0, totalPeers: 0, exitNodeName: nil, serveConfigured: false)
        XCTAssertEqual(HealthSummary.evaluate(service: .running(version: "2.5.1"), tailscale: needsLogin,
                                              tunnelOpen: false, sleepSuspended: true, power: nil).level, .warn)
    }

    func testWarnWhenUnknownBackendDoesNotCrash() {
        let weird = TailscaleInfo(backend: .unknown("NoState"), dnsName: nil, httpsEnabled: false,
                                  onlinePeers: 0, totalPeers: 0, exitNodeName: nil, serveConfigured: false)
        let result = HealthSummary.evaluate(service: .running(version: "2.5.1"), tailscale: weird,
                                            tunnelOpen: false, sleepSuspended: true, power: nil)
        XCTAssertEqual(result.level, .warn)
        XCTAssertTrue(result.text.contains("NoState"))
    }

    func testWarnWhenMacWillSleep() {
        let result = HealthSummary.evaluate(service: .running(version: "2.5.1"), tailscale: runningTailscale(),
                                            tunnelOpen: false, sleepSuspended: false,
                                            power: PowerInfo(sleepMinutes: 1, preventedBy: []))
        XCTAssertEqual(result.level, .warn)
        XCTAssertTrue(result.text.contains("ينام"))
    }

    func testNoSleepWarningWhenSomebodyElseHoldsItAwake() {
        let result = HealthSummary.evaluate(service: .running(version: "2.5.1"), tailscale: runningTailscale(),
                                            tunnelOpen: false, sleepSuspended: false,
                                            power: PowerInfo(sleepMinutes: 1, preventedBy: ["powerd"]))
        XCTAssertEqual(result.level, .ok)
    }

    func testWarnWhenHTTPSDisabled() {
        let noHTTPS = TailscaleInfo(backend: .running, dnsName: "studio-mac.tailnet-example.ts.net", httpsEnabled: false,
                                    onlinePeers: 1, totalPeers: 1, exitNodeName: nil, serveConfigured: false)
        let result = HealthSummary.evaluate(service: .running(version: "2.5.1"), tailscale: noHTTPS,
                                            tunnelOpen: false, sleepSuspended: true, power: nil)
        XCTAssertEqual(result.level, .warn)
        XCTAssertTrue(result.text.contains("HTTPS"))
    }

    func testOkWhenEverythingHealthy() {
        let result = HealthSummary.evaluate(service: .running(version: "2.5.1"), tailscale: runningTailscale(),
                                            tunnelOpen: false, sleepSuspended: true,
                                            power: PowerInfo(sleepMinutes: 1, preventedBy: ["powerd"]))
        XCTAssertEqual(result.level, .ok)
    }

    func testOkWhenTailscaleUnreadableButTunnelClosedAndServiceUp() {
        let result = HealthSummary.evaluate(service: .running(version: "2.5.1"), tailscale: nil,
                                            tunnelOpen: false, sleepSuspended: true, power: nil)
        XCTAssertEqual(result.level, .ok)
    }
}

final class LocalNetworkAddressTests: XCTestCase {
    func testPicksPrivateLANAddressPreferring192() {
        XCTAssertEqual(LocalNetworkAddress.pickIPv4(from: ["127.0.0.1", "10.0.0.4", "192.168.1.50"]), "192.168.1.50")
        XCTAssertEqual(LocalNetworkAddress.pickIPv4(from: ["169.254.1.2", "10.0.0.4"]), "10.0.0.4")
        XCTAssertNil(LocalNetworkAddress.pickIPv4(from: ["127.0.0.1", "8.8.8.8"]))
        XCTAssertTrue(LocalNetworkAddress.isPrivateIPv4("172.16.5.2"))
        XCTAssertFalse(LocalNetworkAddress.isPrivateIPv4("172.32.5.2"))
    }

    func testLocalAvailableSuppressesTailscaleStoppedWarning() {
        let stopped = TailscaleInfo(backend: .stopped, dnsName: nil, httpsEnabled: false,
                                    onlinePeers: 0, totalPeers: 0, exitNodeName: nil, serveConfigured: false)
        let result = HealthSummary.evaluate(service: .running(version: "2.5.1"), tailscale: stopped,
                                            tunnelOpen: false, sleepSuspended: true, power: nil, localAvailable: true)
        XCTAssertEqual(result.level, .ok)
    }
}
