import XCTest
@testable import TOAChatControl

final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let (status, data) = handler(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class ServiceProbeTests: XCTestCase {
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

    private var config: ServiceConfig { ServiceConfig(port: 49374, hasRemote: false, password: "p") }

    func testRequestTargetsLocalInfoEndpoint() {
        let request = ServiceProbe.makeRequest(config: config)
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:49374/api/info")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Basic "), true)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
    }

    func testRequestUsesCustomPort() {
        let request = ServiceProbe.makeRequest(config: ServiceConfig(port: 5050, hasRemote: false, password: "p"))
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:5050/api/info")
    }

    func testRunningParsesVersion() async {
        StubURLProtocol.handler = { _ in (200, Data(#"{"version":"2.5.1"}"#.utf8)) }
        let health = await ServiceProbe.probe(config: config, session: session)
        XCTAssertEqual(health, .running(version: "2.5.1"))
    }

    func testUnauthorized() async {
        StubURLProtocol.handler = { _ in (401, Data()) }
        let health = await ServiceProbe.probe(config: config, session: session)
        XCTAssertEqual(health, .unauthorized)
    }

    func testServerErrorIsUnreachable() async {
        StubURLProtocol.handler = { _ in (500, Data()) }
        let health = await ServiceProbe.probe(config: config, session: session)
        XCTAssertEqual(health, .unreachable)
    }

    func testTransportFailureIsUnreachable() async {
        StubURLProtocol.handler = nil
        let health = await ServiceProbe.probe(config: config, session: session)
        XCTAssertEqual(health, .unreachable)
    }

    func testUnexpectedBodyWithoutVersionStillReportsRunning() async {
        StubURLProtocol.handler = { _ in (200, Data("{}".utf8)) }
        let health = await ServiceProbe.probe(config: config, session: session)
        XCTAssertEqual(health, .running(version: ""))
    }
}
