import XCTest
@testable import TOAChatControl

final class RemoteAccessControllerTests: XCTestCase {
    private var session: URLSession!

    override func setUp() {
        super.setUp()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        session = URLSession(configuration: configuration)
    }

    override func tearDown() {
        StubURLProtocol.handler = nil
        session = nil
        super.tearDown()
    }

    private func controller(_ runner: CommandRunning, cliPath: String? = "/fake/cli") -> RemoteAccessController {
        RemoteAccessController(runner: runner, cliPath: cliPath, configPath: "/fake/service.json", port: 49374)
    }

    private var config: ServiceConfig { ServiceConfig(port: 49374, hasRemote: true, password: "secret-value") }

    func testOpenRunsRemoteTrue() throws {
        let fake = FakeRunner()
        try controller(fake).open()
        XCTAssertEqual(fake.lastCall?.arguments, ["service", "set", "remote", "true"])
    }

    func testCloseRunsRemoteFalse() throws {
        let fake = FakeRunner()
        try controller(fake).close()
        XCTAssertEqual(fake.lastCall?.arguments, ["service", "set", "remote", "false"])
    }

    func testNeverTouchesPassword() throws {
        let fake = FakeRunner()
        try controller(fake).open()
        try controller(fake).close()
        XCTAssertFalse(fake.calls.contains { $0.arguments.contains("password") })
        XCTAssertFalse(fake.calls.contains { $0.arguments.contains("get") })
        XCTAssertFalse(fake.calls.contains { call in call.arguments.contains { $0 == "secret-value" } })
    }

    func testFailingCommandThrowsWithStderr() {
        let fake = FakeRunner(fallback: CommandResult(exitCode: 1, stdout: "", stderr: "boom"))
        XCTAssertThrowsError(try controller(fake).close()) { error in
            XCTAssertEqual(error as? RemoteAccessError, .commandFailed("boom"))
        }
    }

    func testMissingCLIThrows() {
        XCTAssertThrowsError(try controller(FakeRunner(), cliPath: nil).open()) { error in
            XCTAssertEqual(error as? RemoteAccessError, .cliUnavailable)
        }
    }

    func testIsOpenReflectsConfigFile() throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("remote-\(UUID().uuidString).json")
        try #"{"password":"x","remote":{"route":"abc"}}"#.write(to: temp, atomically: true, encoding: .utf8)
        let controller = RemoteAccessController(runner: FakeRunner(), cliPath: "/fake/cli", configPath: temp.path, port: 49374)
        XCTAssertTrue(try controller.isOpen())

        try #"{"password":"x","remoteAccepted":true}"#.write(to: temp, atomically: true, encoding: .utf8)
        XCTAssertFalse(try controller.isOpen())
        try? FileManager.default.removeItem(at: temp)
    }

    func testCurrentURLPicksHTTPSFromServiceInfo() async {
        StubURLProtocol.handler = { _ in
            (200, Data(#"{"version":"2.5.1","urls":["http://127.0.0.1:49374","https://tunnel.example"]}"#.utf8))
        }
        let url = await controller(FakeRunner()).currentURL(config: config, session: session)
        XCTAssertEqual(url, "https://tunnel.example")
    }

    func testCurrentURLReturnsNilWhenNoHTTPSURL() async {
        StubURLProtocol.handler = { _ in (200, Data(#"{"version":"2.5.1","urls":[]}"#.utf8)) }
        let url = await controller(FakeRunner()).currentURL(config: config, session: session)
        XCTAssertNil(url)
    }

    func testCurrentURLReturnsNilOnFailure() async {
        StubURLProtocol.handler = { _ in (401, Data()) }
        let url = await controller(FakeRunner()).currentURL(config: config, session: session)
        XCTAssertNil(url)
    }
}
