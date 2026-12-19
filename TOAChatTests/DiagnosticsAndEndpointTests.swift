import XCTest
@testable import TOAChat

final class DiagnosticsAndEndpointTests: XCTestCase {
    private func makeMessage(id: String, type: String, parts: [AgentContentPart] = [], text: String? = nil) -> AgentMessage {
        AgentMessage(id: id, type: type, createdAt: Date(timeIntervalSince1970: 0), text: text, parts: parts, agent: nil, model: nil, finish: nil, errorText: nil)
    }

    func testTurnGroupingMergesConsecutiveAssistantMessages() {
        let messages = [
            makeMessage(id: "u1", type: "user", text: "مرحبا"),
            makeMessage(id: "a1", type: "assistant", parts: [.reasoning("فكر"), .tool(AgentToolPart(id: "t1", name: "shell", status: "completed", inputSummary: "ls", output: "x"))]),
            makeMessage(id: "a2", type: "assistant", parts: [.reasoning("فكر أكثر"), .text("النتيجة")]),
            makeMessage(id: "u2", type: "user", text: "شكرًا"),
            makeMessage(id: "a3", type: "assistant", parts: [.reasoning("جواب"), .text("العفو")])
        ]
        let turns = AgentTurnGrouping.turns(from: messages)
        XCTAssertEqual(turns.count, 4)
        XCTAssertEqual(turns[0].id, "user-u1")
        if case .assistant(let id, let grouped) = turns[1] {
            XCTAssertEqual(id, "a1")
            XCTAssertEqual(grouped.map(\.id), ["a1", "a2"])
        } else { XCTFail("expected assistant turn") }
        XCTAssertEqual(turns[2].id, "user-u2")
        if case .assistant(_, let grouped) = turns[3] {
            XCTAssertEqual(grouped.map(\.id), ["a3"])
        } else { XCTFail("expected assistant turn") }
    }

    func testTurnGroupingSkipsIdleAndEmptyAssistantMessages() {
        let messages = [
            makeMessage(id: "a1", type: "assistant", parts: [.text("نص")]),
            makeMessage(id: "idle1", type: "idle"),
            makeMessage(id: "empty1", type: "assistant")
        ]
        let turns = AgentTurnGrouping.turns(from: messages)
        XCTAssertEqual(turns.count, 1)
        if case .assistant(_, let grouped) = turns[0] {
            XCTAssertEqual(grouped.map(\.id), ["a1"])
        } else { XCTFail("expected assistant turn") }
    }

    func testEndpointMigratesFromDefaultsToKeychain() {
        let suite = "toachat.endpoint.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let keychain = FakeKeychainForProviders()
        defaults.set("https://legacy.example.invalid", forKey: AppSettings.agentServerURLKey)
        let loaded = AgentEndpointStore.load(keychain: keychain, defaults: defaults)
        XCTAssertEqual(loaded, "https://legacy.example.invalid")
        XCTAssertNil(defaults.string(forKey: AppSettings.agentServerURLKey))
        XCTAssertEqual(try? keychain.getString(KeychainKey.agentServerURL), "https://legacy.example.invalid")
        AgentEndpointStore.save("https://new.example.invalid", keychain: keychain, defaults: defaults)
        XCTAssertEqual(AgentEndpointStore.load(keychain: keychain, defaults: defaults), "https://new.example.invalid")
        AgentEndpointStore.clear(keychain: keychain, defaults: defaults)
        XCTAssertEqual(AgentEndpointStore.load(keychain: keychain, defaults: defaults), "")
        defaults.removePersistentDomain(forName: suite)
    }

    func testSavingEndpointPostsChangeNotification() {
        let suite = "toachat.endpoint.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let keychain = FakeKeychainForProviders()
        let posted = expectation(forNotification: AppSettings.agentEndpointDidChange, object: nil, handler: nil)
        posted.expectedFulfillmentCount = 2
        AgentEndpointStore.save("https://new.example.invalid", keychain: keychain, defaults: defaults)
        AgentEndpointStore.clear(keychain: keychain, defaults: defaults)
        wait(for: [posted], timeout: 2)
        defaults.removePersistentDomain(forName: suite)
    }

    func testEndpointsStoredPerModeAndSwitchable() {
        let suite = "toachat.endpoint.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let keychain = FakeKeychainForProviders()
        AgentEndpointStore.save("https://mac.tailb4ad8a.ts.net", mode: .tailscale, keychain: keychain, defaults: defaults)
        AgentEndpointStore.save("https://tunnel.example.invalid", mode: .openTunnel, keychain: keychain, defaults: defaults)
        XCTAssertEqual(AgentEndpointStore.load(mode: .tailscale, keychain: keychain), "https://mac.tailb4ad8a.ts.net")
        XCTAssertEqual(AgentEndpointStore.load(mode: .openTunnel, keychain: keychain), "https://tunnel.example.invalid")
        AgentEndpointStore.setActiveMode(.tailscale, defaults: defaults)
        XCTAssertEqual(AgentEndpointStore.activeMode(keychain: keychain, defaults: defaults), .tailscale)
        XCTAssertEqual(AgentEndpointStore.load(keychain: keychain, defaults: defaults), "https://mac.tailb4ad8a.ts.net")
        AgentEndpointStore.setActiveMode(.openTunnel, defaults: defaults)
        XCTAssertEqual(AgentEndpointStore.load(keychain: keychain, defaults: defaults), "https://tunnel.example.invalid")
        AgentEndpointStore.clear(keychain: keychain, defaults: defaults)
        XCTAssertEqual(AgentEndpointStore.load(keychain: keychain, defaults: defaults), "")
        defaults.removePersistentDomain(forName: suite)
    }

    func testLegacyTailscaleURLMigratesToTailscaleMode() {
        let suite = "toachat.endpoint.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let keychain = FakeKeychainForProviders()
        try? keychain.setString("https://mac.tailb4ad8a.ts.net", for: KeychainKey.agentServerURL)
        XCTAssertEqual(AgentEndpointStore.load(keychain: keychain, defaults: defaults), "https://mac.tailb4ad8a.ts.net")
        XCTAssertEqual(AgentEndpointStore.activeMode(keychain: keychain, defaults: defaults), .tailscale)
        XCTAssertEqual(AgentEndpointStore.load(mode: .tailscale, keychain: keychain), "https://mac.tailb4ad8a.ts.net")
        XCTAssertEqual(AgentEndpointStore.load(mode: .openTunnel, keychain: keychain), "")
        AgentEndpointStore.clear(keychain: keychain, defaults: defaults)
        defaults.removePersistentDomain(forName: suite)
    }

    func testHasPublicOpenTunnelDetection() {
        XCTAssertTrue(AgentSessionStore.hasPublicOpenTunnel(
            urls: ["http://127.0.0.1:49374", "https://abc.opentunnel.example"],
            activeHost: "mac.tailb4ad8a.ts.net"
        ))
        XCTAssertFalse(AgentSessionStore.hasPublicOpenTunnel(
            urls: ["http://127.0.0.1:49374", "https://abc.opentunnel.example"],
            activeHost: "abc.opentunnel.example"
        ))
        XCTAssertFalse(AgentSessionStore.hasPublicOpenTunnel(
            urls: ["http://127.0.0.1:49374"],
            activeHost: "mac.tailb4ad8a.ts.net"
        ))
        XCTAssertFalse(AgentSessionStore.hasPublicOpenTunnel(urls: nil, activeHost: "mac.tailb4ad8a.ts.net"))
    }

    func testNetworkHintsMentionActivePath() {
        XCTAssertTrue(AgentEndpointMode.tailscale.networkFailureHint.contains("Tailscale"))
        XCTAssertTrue(AgentEndpointMode.tailscale.networkFailureHint.contains("OpenTunnel"))
        XCTAssertTrue(AgentEndpointMode.openTunnel.networkFailureHint.contains("OpenTunnel"))
        XCTAssertTrue(AgentEndpointMode.openTunnel.networkFailureHint.contains("لوحة الاتصال"))
    }

    func testDiagnosticsSanitizesSecrets() {
        let raw = "GET https://secret.opentunnel.xyz/api?token=abc password=hunter2 Authorization: Bearer abcdef1234567890"
        let clean = DiagnosticsLog.sanitize(raw)
        XCTAssertFalse(clean.contains("secret.opentunnel.xyz"))
        XCTAssertFalse(clean.contains("hunter2"))
        XCTAssertFalse(clean.contains("abcdef1234567890"))
        XCTAssertTrue(clean.contains("[رابط مخفي]"))
    }
    func testLocalEndpointStoredAlongsideTailscaleAndOpenTunnel() {
        let suite = "toachat.endpoint.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let keychain = FakeKeychainForProviders()
        AgentEndpointStore.save("http://192.168.1.50:49374", mode: .local, keychain: keychain, defaults: defaults)
        AgentEndpointStore.save("https://mac.tailb4ad8a.ts.net", mode: .tailscale, keychain: keychain, defaults: defaults)
        AgentEndpointStore.save("https://tunnel.example.invalid", mode: .openTunnel, keychain: keychain, defaults: defaults)
        XCTAssertEqual(AgentEndpointStore.load(mode: .local, keychain: keychain), "http://192.168.1.50:49374")
        XCTAssertEqual(AgentEndpointStore.load(mode: .tailscale, keychain: keychain), "https://mac.tailb4ad8a.ts.net")
        XCTAssertEqual(AgentEndpointStore.load(mode: .openTunnel, keychain: keychain), "https://tunnel.example.invalid")
        XCTAssertEqual(AgentEndpointStore.inferredMode(for: "http://192.168.1.50:49374"), .local)
        XCTAssertEqual(AgentEndpointStore.inferredMode(for: "http://10.0.0.5:49374"), .local)
        XCTAssertEqual(AgentEndpointStore.inferredMode(for: "https://mac.tailb4ad8a.ts.net"), .tailscale)
        XCTAssertEqual(AgentEndpointStore.inferredMode(for: "https://abc.opentunnel.example"), .openTunnel)
        AgentEndpointStore.clear(keychain: keychain, defaults: defaults)
        XCTAssertEqual(AgentEndpointStore.load(keychain: keychain, defaults: defaults), "")
        defaults.removePersistentDomain(forName: suite)
    }

    func testAllowedServerURLRulesForLocalAndPublicHosts() {
        XCTAssertTrue(AgentServerClient.isAllowedServerURL(URL(string: "http://192.168.1.50:49374")!))
        XCTAssertTrue(AgentServerClient.isAllowedServerURL(URL(string: "http://10.1.2.3:49374")!))
        XCTAssertTrue(AgentServerClient.isAllowedServerURL(URL(string: "http://172.16.4.2:49374")!))
        XCTAssertTrue(AgentServerClient.isAllowedServerURL(URL(string: "http://192.168.1.50:49374")!))
        XCTAssertTrue(AgentServerClient.isAllowedServerURL(URL(string: "http://mac.local:49374")!))
        XCTAssertTrue(AgentServerClient.isAllowedServerURL(URL(string: "https://example.invalid")!))
        XCTAssertFalse(AgentServerClient.isAllowedServerURL(URL(string: "http://example.invalid")!))
        XCTAssertFalse(AgentServerClient.isAllowedServerURL(URL(string: "http://8.8.8.8:49374")!))
        XCTAssertFalse(AgentServerClient.isAllowedServerURL(URL(string: "ftp://192.168.1.50:49374")!))
        XCTAssertTrue(LocalAddressRules.isLocalHost("192.168.1.50"))
        XCTAssertTrue(LocalAddressRules.isLocalHost("172.31.0.1"))
        XCTAssertFalse(LocalAddressRules.isLocalHost("172.32.0.1"))
        XCTAssertFalse(LocalAddressRules.isLocalHost("192.169.1.1"))
        XCTAssertFalse(LocalAddressRules.isLocalHost("example.invalid"))
        XCTAssertTrue(AgentEndpointMode.local.networkFailureHint.contains("الشبكة المحلية"))
    }
}
