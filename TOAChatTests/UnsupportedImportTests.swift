import XCTest
@testable import TOAChat

private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let handler = Self.handler else { client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse)); return }
        let (status, data) = handler(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class UnsupportedImportTests: XCTestCase {
    func testImport404MapsToUnsupportedFeatureMessage() async throws {
        StubURLProtocol.handler = { _ in (404, Data("{}".utf8)) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = try AgentServerClient(baseURL: URL(string: "https://agent.example.invalid")!, password: "secret", session: URLSession(configuration: configuration))
        let payload = AgentImportPayload(
            info: AgentImportSessionInfo(
                id: "ses_import_test", projectID: "p", agent: nil, model: nil, cost: 0,
                tokens: AgentImportTokens(input: 0, output: 0, reasoning: 0, cache: AgentImportCache(read: 0, write: 0)),
                time: AgentImportTime(created: 1, updated: 2), title: "اختبار",
                location: AgentLocation(directory: "/Users/me/project")
            ),
            messages: [], location: AgentLocation(directory: "/Users/me/project")
        )
        do {
            _ = try await client.importSession(payload)
            XCTFail("must throw")
        } catch let error as AgentClientError {
            guard case .unsupportedFeature(let message) = error else { return XCTFail("unexpected error") }
            XCTAssertTrue(message.contains("غير مدعوم"))
        }
    }
}
