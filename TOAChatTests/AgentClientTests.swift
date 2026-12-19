import XCTest
@testable import TOAChat

private final class PaginationURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var requests: [URLRequest] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requests.append(request)
        let components = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)
        let cursor = components?.queryItems?.first(where: { $0.name == "cursor" })?.value
        let body: String
        if cursor == "older" {
            body = #"{"data":[{"id":"m1","type":"assistant","time":{"created":1000},"content":[{"type":"text","text":"الأقدم"}]}],"cursor":{"previous":null,"next":null}}"#
        } else {
            body = #"{"data":[{"id":"m3","type":"assistant","time":{"created":3000},"content":[{"type":"text","text":"الأحدث"}]},{"id":"m2","type":"user","time":{"created":2000},"text":"سؤال"}],"cursor":{"previous":null,"next":"older"}}"#
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class AgentClientTests: XCTestCase {
    func testRequestUsesBasicAuthAndEncodesDirectory() throws {
        let req = try AgentServerClient.makeRequest(
            baseURL: URL(string: "https://agent.example.invalid")!,
            password: "secret",
            method: "GET",
            path: "/api/model",
            query: [URLQueryItem(name: "location[directory]", value: "/Users/me/My Project")]
        )
        XCTAssertTrue(req.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Basic ") == true)
        let url = req.url!.absoluteString
        XCTAssertTrue(url.contains("location%5Bdirectory%5D=") || url.contains("location.directory="))
        XCTAssertTrue(url.contains("My%20Project"))
    }

    func testPromptBodyUsesMsgPrefixedID() throws {
        let req = try AgentServerClient.makeRequest(
            baseURL: URL(string: "https://agent.example.invalid")!,
            password: "secret",
            method: "POST",
            path: "/api/session/ses_1/prompt",
            body: ["id": "msg_" + UUID().uuidString.lowercased(), "text": "مرحبا"]
        )
        let body = try JSONSerialization.jsonObject(with: req.httpBody!) as! [String: Any]
        XCTAssertTrue((body["id"] as! String).hasPrefix("msg_"))
    }

    func testServerInfoDecodes() throws {
        let json = #"{"version":"2.5.1","pid":1,"urls":["https://x.invalid"],"paths":{"tmp":"/tmp"}}"#
        let info = try JSONDecoder().decode(AgentServerInfo.self, from: Data(json.utf8))
        XCTAssertEqual(info.version, "2.5.1")
    }

    func testStreamParserHandlesTextAndPermissionEvents() {
        let text = #"{"type":"session.text.delta","data":{"sessionID":"s1","assistantMessageID":"m1","ordinal":0,"delta":"مرحبا"}}"#
        let permission = #"{"type":"permission.asked","data":{"id":"p1","sessionID":"s1","action":"shell","resources":["ls"]}}"#
        XCTAssertEqual(AgentEventParser.parse(text), .textDelta(sessionID: "s1", messageID: "m1", ordinal: 0, delta: "مرحبا"))
        let p = AgentEventParser.parse(permission)
        if case .permissionAsked(let req) = p {
            XCTAssertEqual(req.id, "p1"); XCTAssertEqual(req.action, "shell"); XCTAssertEqual(req.resources, ["ls"])
        } else { XCTFail("expected permissionAsked") }
        if case .unknown = AgentEventParser.parse(#"{"type":"new.event","data":{}}"#) {} else { XCTFail("unknown must be ignored") }
    }

    func testCompatibleVersionRange() {
        XCTAssertTrue(AgentServerClient.isCompatibleVersion("2.5.1"))
        XCTAssertTrue(AgentServerClient.isCompatibleVersion("2.5.2"))
        XCTAssertTrue(AgentServerClient.isCompatibleVersion("2.6.0"))
        XCTAssertFalse(AgentServerClient.isCompatibleVersion("2.4.9"))
        XCTAssertFalse(AgentServerClient.isCompatibleVersion("3.0.0"))
        XCTAssertFalse(AgentServerClient.isCompatibleVersion(""))
    }

    func testRejectsPlainHTTPForPublicHosts() {
        XCTAssertFalse(AgentServerClient.isAllowedServerURL(URL(string: "http://example.invalid")!))
        XCTAssertTrue(AgentServerClient.isAllowedServerURL(URL(string: "https://example.invalid")!))
        XCTAssertEqual(AgentServerClient.supportedVersion, "2.5.1")
    }

    func testAllMessagesFollowsNextCursorUntilComplete() async throws {
        PaginationURLProtocol.requests = []
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PaginationURLProtocol.self]
        let client = try AgentServerClient(baseURL: URL(string: "https://agent.example.invalid")!, password: "secret", session: URLSession(configuration: configuration))
        let messages = try await client.allMessages(sessionID: "ses_long")
        XCTAssertEqual(messages.map(\.id), ["m1", "m2", "m3"])
        XCTAssertEqual(PaginationURLProtocol.requests.count, 2)
        let firstCursor = URLComponents(url: PaginationURLProtocol.requests[0].url!, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "cursor" })
        XCTAssertNil(firstCursor)
        let secondCursor = URLComponents(url: PaginationURLProtocol.requests[1].url!, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "cursor" })?.value
        XCTAssertEqual(secondCursor, "older")
    }
}
