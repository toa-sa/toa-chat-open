import XCTest
@testable import TOAChat

final class ModelVisibilityTests: XCTestCase {
    private func model(_ id: String, provider: String) -> AgentModelInfo {
        AgentModelInfo(id: id, modelID: id, providerID: provider, name: id)
    }

    func testParseMissingOrCorruptReturnsNilAll() {
        XCTAssertNil(ModelVisibility.parse(Data("not json".utf8)))
        XCTAssertNil(ModelVisibility.parse(Data(#"{"version":2,"models":["a|b"]}"#.utf8)))
        XCTAssertNil(ModelVisibility.parse(Data(#"{"version":1,"models":"bad"}"#.utf8)))
        XCTAssertNil(ModelVisibility.parse(Data(#"{"version":1,"models":[123,"", "invalid"]}"#.utf8)))
    }

    func testParseValidEmptyMeansNoneAndSubsetKeepsValidKeys() {
        XCTAssertEqual(ModelVisibility.parseAllowlist(Data(#"{"version":1,"models":[]}"#.utf8)), [])
        let parsed = ModelVisibility.parseAllowlist(Data(#"{"version":1,"models":["splash|qwen4", 5, "venice|inkling-2-mini"]}"#.utf8))
        XCTAssertEqual(parsed, ["splash|qwen4", "venice|inkling-2-mini"])
    }

    func testNewModelNotInKnownIsVisibleAutomatically() {
        let rules = ModelVisibility.parse(Data(#"{"version":1,"models":["splash|old"],"known":["splash|old","openrouter|hidden"]}"#.utf8))
        let old = model("old", provider: "splash")
        let brandNew = model("brand-new", provider: "splash")
        let hidden = model("hidden", provider: "openrouter")
        XCTAssertTrue(ModelVisibility.allows(old, rules: rules))
        XCTAssertTrue(ModelVisibility.allows(brandNew, rules: rules))
        XCTAssertFalse(ModelVisibility.allows(hidden, rules: rules))
        let legacy = ModelVisibility.parse(Data(#"{"version":1,"models":["splash|old"]}"#.utf8))
        XCTAssertFalse(ModelVisibility.allows(brandNew, rules: legacy))
    }

    func testFilterAndAllowsUseProviderAndModelKey() {
        let models = [model("same", provider: "venice"), model("same", provider: "splash"), model("other", provider: "openrouter")]
        let rules = ModelVisibilityRules(visibleKeys: ["splash|same"], knownKeys: nil)
        XCTAssertEqual(ModelVisibility.filter(models: models, rules: rules).map { ModelVisibility.key(for: $0) }, ["splash|same"])
        XCTAssertFalse(ModelVisibility.allows(models[0], rules: rules))
        XCTAssertTrue(ModelVisibility.allows(models[1], rules: rules))
        XCTAssertEqual(ModelVisibility.filter(models: models, rules: nil).count, 3)
    }

    @MainActor
    func testSessionStoreVisibleModelsUsesRules() {
        let store = AgentSessionStore(client: StoreClientStub())
        store.models = [model("same", provider: "venice"), model("same", provider: "splash")]
        store.visibleModelRules = ModelVisibilityRules(visibleKeys: ["splash|same"], knownKeys: nil)
        XCTAssertEqual(store.visibleModels.map(\.providerID), ["splash"])
        store.visibleModelRules = ModelVisibilityRules(visibleKeys: [], knownKeys: nil)
        XCTAssertTrue(store.visibleModels.isEmpty)
        store.visibleModelRules = nil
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
        let rules = try await client.visibleModelRules()
        XCTAssertEqual(rules?.visibleKeys, ["splash|qwen4"])
        XCTAssertNil(rules?.knownKeys)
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
        let rules = try await client.visibleModelRules()
        XCTAssertNil(rules)
    }
}
