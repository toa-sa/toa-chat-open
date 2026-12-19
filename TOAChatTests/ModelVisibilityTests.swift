import XCTest
@testable import TOAChat

final class ModelVisibilityTests: XCTestCase {
    private func model(_ id: String, provider: String) -> AgentModelInfo {
        AgentModelInfo(id: id, modelID: id, providerID: provider, name: id)
    }

    func testParseMissingOrCorruptReturnsNilAll() {
        XCTAssertNil(ModelVisibility.parseAllowlist(Data("not json".utf8)))
        XCTAssertNil(ModelVisibility.parseAllowlist(Data(#"{"version":2,"models":["a|b"]}"#.utf8)))
        XCTAssertNil(ModelVisibility.parseAllowlist(Data(#"{"version":1,"models":"bad"}"#.utf8)))
        XCTAssertNil(ModelVisibility.parseAllowlist(Data(#"{"version":1,"models":[123,"", "invalid"]}"#.utf8)))
    }

    func testParseValidEmptyMeansNoneAndSubsetKeepsValidKeys() {
        XCTAssertEqual(ModelVisibility.parseAllowlist(Data(#"{"version":1,"models":[]}"#.utf8)), [])
        let parsed = ModelVisibility.parseAllowlist(Data(#"{"version":1,"models":["splash|qwen4", 5, "venice|inkling-2-mini"]}"#.utf8))
        XCTAssertEqual(parsed, ["splash|qwen4", "venice|inkling-2-mini"])
    }

    func testFilterAndAllowsUseProviderAndModelKey() {
        let models = [model("same", provider: "venice"), model("same", provider: "splash"), model("other", provider: "openrouter")]
        let keys: Set<String> = ["splash|same"]
        XCTAssertEqual(ModelVisibility.filter(models: models, keys: keys).map { ModelVisibility.key(for: $0) }, ["splash|same"])
        XCTAssertFalse(ModelVisibility.allows(models[0], keys: keys))
        XCTAssertTrue(ModelVisibility.allows(models[1], keys: keys))
        XCTAssertEqual(ModelVisibility.filter(models: models, keys: nil).count, 3)
    }

    @MainActor
    func testSessionStoreVisibleModelsUsesAllowlist() {
        let store = AgentSessionStore(client: StoreClientStub())
        store.models = [model("same", provider: "venice"), model("same", provider: "splash")]
        store.visibleModelKeys = ["splash|same"]
        XCTAssertEqual(store.visibleModels.map(\.providerID), ["splash"])
        store.visibleModelKeys = []
        XCTAssertTrue(store.visibleModels.isEmpty)
        store.visibleModelKeys = nil
        XCTAssertEqual(store.visibleModels.count, 2)
    }
}

private final class StoreClientStub: AgentServerClientProtocol, @unchecked Sendable {
    func serverInfo() async throws -> AgentServerInfo { AgentServerInfo(version: "2.5.1", urls: nil) }
    func projects() async throws -> [AgentProject] { [] }
    func sessions(limit: Int, cursor: String?, project: String?) async throws -> (items: [AgentSessionSummary], next: String?) { ([], nil) }
    func messages(sessionID: String, limit: Int) async throws -> [AgentMessage] { [] }
    func createSession(directory: String) async throws -> AgentSessionSummary { throw AgentClientError.network }
    func sendPrompt(sessionID: String, text: String) async throws {}
    func interrupt(sessionID: String) async throws {}
    func permissions(sessionID: String) async throws -> [AgentPermissionRequest] { [] }
    func replyPermission(sessionID: String, requestID: String, decision: String) async throws {}
    func forms(sessionID: String) async throws -> [AgentFormInfo] { [] }
    func replyForm(sessionID: String, formID: String, answer: [String: AgentFormValue]) async throws {}
    func cancelForm(sessionID: String, formID: String) async throws {}
    func models(directory: String) async throws -> [AgentModelInfo] { [] }
    func defaultModel(directory: String) async throws -> AgentModelInfo? { nil }
    func agents(directory: String) async throws -> [AgentAgentInfo] { [] }
    func switchModel(sessionID: String, model: AgentModelRef) async throws {}
    func importSession(_ payload: AgentImportPayload) async throws -> AgentSessionSummary { throw AgentClientError.network }
    func events() -> AsyncThrowingStream<AgentStreamEvent, Error> { AsyncThrowingStream { $0.finish() } }
}

private final class VisibleModelsURLProtocol: URLProtocol, @unchecked Sendable {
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

final class AgentVisibleModelKeysTests: XCTestCase {
    func testVisibleModelKeysReadsAllowlistFromConfigDirectory() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [VisibleModelsURLProtocol.self]
        let session = URLSession(configuration: configuration)
        VisibleModelsURLProtocol.handler = { request in
            let url = request.url!
            let path = url.path
            if path == "/api/project" {
                return (200, Data(#"[{"id":"p","canonical":"/Users/demo/proj","name":"Proj"}]"#.utf8))
            }
            if path == "/api/fs/read/visible-models.json" {
                let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
                XCTAssertEqual(components?.queryItems?.first(where: { $0.name == "location[directory]" })?.value, "/Users/demo/.config/\(AgentServerClient.protocolUsername)")
                return (200, Data(#"{"version":1,"models":["splash|qwen4"]}"#.utf8))
            }
            return (404, Data())
        }
        let client = try AgentServerClient(baseURL: URL(string: "https://agent.example.invalid")!, password: "secret", session: session)
        let keys = try await client.visibleModelKeys()
        XCTAssertEqual(keys, ["splash|qwen4"])
    }

    func testVisibleModelKeysMissingFileMeansAll() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [VisibleModelsURLProtocol.self]
        let session = URLSession(configuration: configuration)
        VisibleModelsURLProtocol.handler = { request in
            if request.url!.path == "/api/project" {
                return (200, Data(#"[{"id":"p","canonical":"/Users/demo/proj","name":"Proj"}]"#.utf8))
            }
            return (404, Data())
        }
        let client = try AgentServerClient(baseURL: URL(string: "https://agent.example.invalid")!, password: "secret", session: session)
        let keys = try await client.visibleModelKeys()
        XCTAssertNil(keys)
    }
}
