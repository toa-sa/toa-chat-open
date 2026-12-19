import XCTest
@testable import TOAChatControl

final class TailscaleInfoTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let bundle = Bundle(for: TailscaleInfoTests.self)
        let url = try XCTUnwrap(bundle.url(forResource: name, withExtension: "json"))
        return try Data(contentsOf: url)
    }

    func testParsesRunningWithHTTPSDisabled() throws {
        let info = try XCTUnwrap(TailscaleStatusParser.parseStatus(try fixture("tailscale-status")))
        XCTAssertEqual(info.backend, .running)
        XCTAssertEqual(info.dnsName, "studio-mac.tailnet-example.ts.net")
        XCTAssertFalse(info.httpsEnabled)
        XCTAssertEqual(info.totalPeers, 5)
        XCTAssertEqual(info.onlinePeers, 3)
        XCTAssertEqual(info.exitNodeName, "home-router")
    }

    func testParsesStopped() {
        let data = Data(#"{"BackendState":"Stopped"}"#.utf8)
        XCTAssertEqual(TailscaleStatusParser.parseStatus(data)?.backend, .stopped)
    }

    func testNeedsLogin() {
        let data = Data(#"{"BackendState":"NeedsLogin"}"#.utf8)
        XCTAssertEqual(TailscaleStatusParser.parseStatus(data)?.backend, .needsLogin)
    }

    func testUnknownBackendStateIsPreserved() {
        let data = Data(#"{"BackendState":"NoState"}"#.utf8)
        XCTAssertEqual(TailscaleStatusParser.parseStatus(data)?.backend, .unknown("NoState"))
    }

    func testGarbageInputReturnsNil() {
        XCTAssertNil(TailscaleStatusParser.parseStatus(Data("ليس JSON".utf8)))
    }

    func testHTTPSEnabledWhenCertDomainsPresent() {
        let data = Data(#"{"BackendState":"Running","CertDomains":["studio-mac.tailnet-example.ts.net"],"Self":{"DNSName":"studio-mac.tailnet-example.ts.net."}}"#.utf8)
        let info = TailscaleStatusParser.parseStatus(data)
        XCTAssertEqual(info?.httpsEnabled, true)
        XCTAssertEqual(info?.dnsName, "studio-mac.tailnet-example.ts.net")
        XCTAssertEqual(info?.totalPeers, 0)
    }

    func testServeConfiguredDetection() {
        XCTAssertTrue(TailscaleStatusParser.parseServe("https://studio-mac.tailnet-example.ts.net (tailnet only)\n|-- / proxy http://127.0.0.1:49374"))
        XCTAssertFalse(TailscaleStatusParser.parseServe("No serve config"))
        XCTAssertFalse(TailscaleStatusParser.parseServe("   "))
    }

    func testReaderThrowsWhenCLIMissing() {
        let reader = TailscaleReader(runner: FakeRunner(), cliPath: nil)
        XCTAssertThrowsError(try reader.read())
    }

    func testReaderCombinesStatusAndServeOutput() throws {
        let runner = FakeRunner(results: [
            .init(exitCode: 0, stdout: #"{"BackendState":"Running","Self":{"DNSName":"studio-mac.tailnet-example.ts.net."}}"#, stderr: ""),
            .init(exitCode: 0, stdout: "https://studio-mac.tailnet-example.ts.net (tailnet only)", stderr: "")
        ])
        let info = try TailscaleReader(runner: runner, cliPath: "/fake/tailscale").read()
        XCTAssertEqual(info.backend, .running)
        XCTAssertTrue(info.serveConfigured)
    }

    func testReaderThrowsOnGarbageOutput() {
        let runner = FakeRunner(results: [.init(exitCode: 0, stdout: "ليس JSON", stderr: "")])
        XCTAssertThrowsError(try TailscaleReader(runner: runner, cliPath: "/fake/tailscale").read())
    }
}
