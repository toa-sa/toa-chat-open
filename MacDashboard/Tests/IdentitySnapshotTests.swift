import XCTest
import SwiftUI
import AppKit
@testable import TOAChatControl

private final class SnapSleepGuard: SleepHolding {
    var isHolding = false
    func start() throws { isHolding = true }
    func stop() { isHolding = false }
}

private final class SnapURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, data) = Self.handler?(request) ?? (500, Data())
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

/// لقطات مرجعية للوحة الماك والورقة تُكتب في مجلد مؤقت وقت الاختبار، بلا أي مسار جهاز محفوظ في الكود.
@MainActor
final class IdentitySnapshotTests: XCTestCase {
    private var snapshotDirectory: URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("toa-chat-mac-snapshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func renderPNG<V: View>(_ view: V, size: CGSize) throws -> Data {
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(0.9))
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        window.orderOut(nil)
        return try XCTUnwrap(rep.representation(using: .png, properties: [:]))
    }

    private func save(_ data: Data, as name: String) throws {
        try data.write(to: snapshotDirectory.appendingPathComponent(name))
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SnapURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private func makeConfig(_ json: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("svc-\(UUID().uuidString).json")
        try json.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func makeModel(configPath: String, session: URLSession, runner: FakeRunner = FakeRunner(), tailscaleCLIPath: String? = nil) -> DashboardModel {
        let suite = "snapshot-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return DashboardModel(
            runner: runner,
            cliPath: nil,
            tailscaleCLIPath: tailscaleCLIPath,
            localAddressProvider: { "192.168.1.50" },
            configPath: configPath,
            port: 49374,
            session: session,
            sleepGuard: SnapSleepGuard(),
            defaults: defaults,
            launchAtLogin: FakeLaunchAtLogin()
        )
    }

    func testRenderIdentityScreens() throws {
        XCTAssertTrue(DashboardFonts.register())
        print("TOA_SNAPSHOTS=\(snapshotDirectory.path)")

        let session = makeSession()
        let normalConfig = try makeConfig(#"{"port":49374,"password":"secret"}"#)
        defer { try? FileManager.default.removeItem(at: normalConfig) }
        SnapURLProtocol.handler = { request in
            if request.url?.path == "/api/info" {
                return (200, Data(#"{"version":"2.5.1"}"#.utf8))
            }
            return (404, Data())
        }
        let normalPower = CommandResult(exitCode: 0, stdout: " sleep 1 (prevented by powerd)", stderr: "")
        let normalModel = makeModel(configPath: normalConfig.path, session: session, runner: FakeRunner(results: [normalPower]))
        let dashboard = try renderPNG(DashboardView(model: normalModel), size: CGSize(width: 1000, height: 700))
        try save(dashboard, as: "mac_identity.png")

        let openConfig = try makeConfig(#"{"port":49374,"password":"secret","remote":{"route":"abc"}}"#)
        defer { try? FileManager.default.removeItem(at: openConfig) }
        SnapURLProtocol.handler = { request in
            if request.url?.path == "/api/info" {
                return (200, Data(#"{"version":"2.5.1","urls":["https://demo-tunnel.example"]}"#.utf8))
            }
            return (404, Data())
        }
        let tailscaleStatus = #"{"BackendState":"Running","CertDomains":["studio-mac.tailnet-example.ts.net"],"Self":{"DNSName":"studio-mac.tailnet-example.ts.net."}}"#
        let openRunner = FakeRunner(results: [
            CommandResult(exitCode: 0, stdout: tailscaleStatus, stderr: ""),
            CommandResult(exitCode: 0, stdout: "https://studio-mac.tailnet-example.ts.net", stderr: ""),
            normalPower
        ])
        let openModel = makeModel(configPath: openConfig.path, session: session, runner: openRunner, tailscaleCLIPath: "/fake/tailscale")
        openModel.autoCloseTimer = AutoCloseTimer(deadline: Date().addingTimeInterval(12 * 60))
        openModel.lastNotice = "OpenTunnel مفتوح. انسخ الرابط الجديد للجوال."
        let openDashboard = try renderPNG(DashboardView(model: openModel), size: CGSize(width: 1000, height: 700))
        try save(openDashboard, as: "mac_identity_open.png")

        let missingConfig = FileManager.default.temporaryDirectory.appendingPathComponent("missing-\(UUID().uuidString).json")
        let errorModel = makeModel(configPath: missingConfig.path, session: session)
        errorModel.lastError = "تعذّر تنفيذ الأمر. أعد المحاولة."
        let errorDashboard = try renderPNG(DashboardView(model: errorModel), size: CGSize(width: 1000, height: 700))
        try save(errorDashboard, as: "mac_identity_error.png")

        let sheetConfig = try makeConfig(#"{"port":49374,"password":"secret"}"#)
        defer { try? FileManager.default.removeItem(at: sheetConfig) }
        let localOne = #"{"id":"local-alpha","providerID":"splash","name":"Model Alpha (Local)","limit":{"context":131072}}"#
        let localTwo = #"{"id":"local-beta","providerID":"splash","name":"Model Beta (Local)","limit":{"context":65536}}"#
        let hostedOne = #"{"id":"hosted-gamma","providerID":"venice","name":"Model Gamma","limit":{"context":32768}}"#
        SnapURLProtocol.handler = { request in
            let url = request.url!
            if url.path == "/api/project" {
                return (200, Data(#"[{"id":"p1","canonical":"/Users/demo/Default Project","name":"Default Project"}]"#.utf8))
            }
            if url.path == "/api/model" {
                return (200, Data("{\"data\":[\(localOne),\(localTwo),\(hostedOne)]}".utf8))
            }
            return (404, Data())
        }
        let sheetModel = makeModel(configPath: sheetConfig.path, session: session)
        let sheet = try renderPNG(
            VisibleModelsSheet(model: sheetModel, configPath: sheetConfig.path, session: session),
            size: CGSize(width: 680, height: 610)
        )
        try save(sheet, as: "mac_identity_sheet.png")

        SnapURLProtocol.handler = { request in
            let url = request.url!
            if url.path == "/api/project" {
                return (200, Data(#"[{"id":"p1","canonical":"/Users/demo/Default Project","name":"Default Project"},{"id":"p2","canonical":"/Users/demo/Other Project","name":"Other Project"}]"#.utf8))
            }
            if url.path == "/api/model" {
                if url.query?.contains("Default") == true {
                    return (200, Data("{\"data\":[\(localOne),\(hostedOne)]}".utf8))
                }
                return (500, Data())
            }
            return (404, Data())
        }
        let warningSheet = try renderPNG(
            VisibleModelsSheet(model: sheetModel, configPath: sheetConfig.path, session: session),
            size: CGSize(width: 680, height: 610)
        )
        try save(warningSheet, as: "mac_identity_sheet_warning.png")
    }

    func testRenderManyLocalEndpointsCard() throws {
        XCTAssertTrue(DashboardFonts.register())
        let suite = "snapshot-many-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let entries = [
            LocalEndpointEntry(subnetPrefix: "192.168.8", name: "البيت", ip: "192.168.8.223"),
            LocalEndpointEntry(subnetPrefix: "192.168.7", name: "المتنقل", ip: "192.168.7.190"),
            LocalEndpointEntry(subnetPrefix: "192.168.0", name: "شبكة المكتب", ip: "192.168.0.223"),
            LocalEndpointEntry(subnetPrefix: "10.10.0", name: "شبكة الضيوف الطويلة جدًا", ip: "10.10.0.55"),
            LocalEndpointEntry(subnetPrefix: "172.16.4", name: "شبكة الاحتياط", ip: "172.16.4.20")
        ]
        if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: LocalEndpointDirectory.defaultsKey) }
        let config = try makeConfig(#"{"port":49374,"password":"secret"}"#)
        defer { try? FileManager.default.removeItem(at: config) }
        SnapURLProtocol.handler = { request in
            if request.url?.path == "/api/info" { return (200, Data(#"{"version":"2.5.1"}"#.utf8)) }
            return (404, Data())
        }
        let model = DashboardModel(
            runner: FakeRunner(),
            cliPath: nil,
            tailscaleCLIPath: nil,
            localAddressProvider: { "192.168.0.223" },
            configPath: config.path,
            port: 49374,
            session: makeSession(),
            sleepGuard: SnapSleepGuard(),
            defaults: defaults,
            launchAtLogin: FakeLaunchAtLogin()
        )
        model.serviceHealth = .running(version: "2.5.1")
        model.localAddress = "192.168.0.223"
        model.localEndpoints = entries
        model.tailscale = TailscaleInfo(backend: .running, dnsName: "studio-mac.tailnet-example.ts.net", httpsEnabled: true, onlinePeers: 1, totalPeers: 1, exitNodeName: nil, serveConfigured: false)
        let image = try renderPNG(DashboardView(model: model), size: CGSize(width: 1000, height: 700))
        try save(image, as: "mac_identity_many_endpoints.png")
    }
}
