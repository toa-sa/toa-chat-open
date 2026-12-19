import XCTest
@testable import TOAChat

private final class StoreTestClient: AgentServerClientProtocol, @unchecked Sendable {
    var sessionsError: Error?
    var sessionsResult: [AgentSessionSummary] = []
    var messagesError: Error?
    var messagesResult: [AgentMessage] = []
    var messagesDelayNanoseconds: UInt64 = 0
    var permissionsError: Error?
    var formsError: Error?
    var createdSession: AgentSessionSummary?
    var switchedModels: [AgentModelRef] = []

    func serverInfo() async throws -> AgentServerInfo { AgentServerInfo(version: "2.5.1", urls: nil) }
    func projects() async throws -> [AgentProject] { [] }
    func sessions(limit: Int, cursor: String?, project: String?) async throws -> (items: [AgentSessionSummary], next: String?) {
        if let sessionsError { throw sessionsError }
        return (sessionsResult, nil)
    }
    func messages(sessionID: String, limit: Int) async throws -> [AgentMessage] { messagesResult }
    func allMessages(sessionID: String) async throws -> [AgentMessage] {
        if messagesDelayNanoseconds > 0 { try? await Task.sleep(nanoseconds: messagesDelayNanoseconds) }
        if let messagesError { throw messagesError }
        return messagesResult
    }
    func createSession(directory: String) async throws -> AgentSessionSummary {
        if let createdSession { return createdSession }
        throw AgentClientError.network
    }
    func sendPrompt(sessionID: String, text: String) async throws {}
    func interrupt(sessionID: String) async throws {}
    func permissions(sessionID: String) async throws -> [AgentPermissionRequest] {
        if let permissionsError { throw permissionsError }
        return []
    }
    func replyPermission(sessionID: String, requestID: String, decision: String) async throws {}
    func forms(sessionID: String) async throws -> [AgentFormInfo] {
        if let formsError { throw formsError }
        return []
    }
    func replyForm(sessionID: String, formID: String, answer: [String: AgentFormValue]) async throws {}
    func cancelForm(sessionID: String, formID: String) async throws {}
    func models(directory: String) async throws -> [AgentModelInfo] { [] }
    func defaultModel(directory: String) async throws -> AgentModelInfo? { nil }
    func agents(directory: String) async throws -> [AgentAgentInfo] { [] }
    func switchModel(sessionID: String, model: AgentModelRef) async throws {
        switchedModels.append(model)
    }
    func importSession(_ payload: AgentImportPayload) async throws -> AgentSessionSummary { throw AgentClientError.network }
    func events() -> AsyncThrowingStream<AgentStreamEvent, Error> {
        AsyncThrowingStream { continuation in continuation.finish() }
    }
}

@MainActor
final class AgentSessionStoreTests: XCTestCase {
    private func sampleSession(id: String = "s1") -> AgentSessionSummary {
        AgentSessionSummary(id: id, projectID: nil, title: "جلسة", agent: nil, model: nil, time: nil, location: nil)
    }

    func testSilentSessionRefreshDoesNotShowModalError() async {
        let client = StoreTestClient()
        client.sessionsError = AgentClientError.network
        let store = AgentSessionStore(client: client)

        await store.reloadSessions(silent: true)

        XCTAssertNil(store.errorMessage)
        XCTAssertTrue(store.sessionsLoadFailed)
        XCTAssertFalse(store.isLoadingSessions)
    }

    func testUserSessionRefreshStillReportsError() async {
        let client = StoreTestClient()
        client.sessionsError = AgentClientError.network
        let store = AgentSessionStore(client: client)

        await store.reloadSessions()

        XCTAssertEqual(store.errorMessage, AgentClientError.network.errorDescription)
        XCTAssertTrue(store.sessionsLoadFailed)
    }

    func testSuccessfulReloadClearsFailureAndSetsSyncDate() async {
        let client = StoreTestClient()
        client.sessionsError = AgentClientError.network
        let store = AgentSessionStore(client: client)
        await store.reloadSessions(silent: true)
        XCTAssertTrue(store.sessionsLoadFailed)

        client.sessionsError = nil
        client.sessionsResult = [sampleSession()]
        await store.reloadSessions(silent: true)

        XCTAssertFalse(store.sessionsLoadFailed)
        XCTAssertEqual(store.sessions.map(\.id), ["s1"])
        XCTAssertNotNil(store.lastSync)
    }

    func testCreateSessionMatchesProviderWhenModelIDsDuplicate() async {
        let client = StoreTestClient()
        client.createdSession = AgentSessionSummary(id: "ses_new", projectID: "p", title: "جديدة", agent: nil, model: nil, time: nil, location: nil)
        let store = AgentSessionStore(client: client)
        store.models = [
            AgentModelInfo(id: "same", modelID: "same", providerID: "first", name: "First"),
            AgentModelInfo(id: "same", modelID: "same", providerID: "splash", name: "Local")
        ]
        let project = AgentProject(id: "p", canonical: "/tmp/demo", name: "Demo")

        let created = await store.createSession(project: project, modelID: "same", providerID: "splash", variant: "low")

        XCTAssertNotNil(created)
        XCTAssertEqual(client.switchedModels.last?.providerID, "splash")
        XCTAssertEqual(client.switchedModels.last?.id, "same")
        XCTAssertEqual(client.switchedModels.last?.variant, "low")
    }

    func testOpenSessionCancellationDoesNotShowError() async {
        let client = StoreTestClient()
        client.messagesError = CancellationError()
        let store = AgentSessionStore(client: client)

        await store.openSession("s1")

        XCTAssertNil(store.errorMessage)
        XCTAssertFalse(store.loadingSessionIDs.contains("s1"))
    }

    func testOpenSessionShowsLoadingUntilMessagesArrive() async {
        let client = StoreTestClient()
        client.messagesDelayNanoseconds = 250_000_000
        client.messagesResult = [AgentMessage(id: "m1", type: "assistant", createdAt: Date(), text: "مرحبا", parts: [], agent: nil, model: nil, finish: nil, errorText: nil)]
        let store = AgentSessionStore(client: client)

        let task = Task { await store.openSession("s1") }
        await Task.yield()
        XCTAssertTrue(store.loadingSessionIDs.contains("s1"))

        await task.value

        XCTAssertFalse(store.loadingSessionIDs.contains("s1"))
        XCTAssertEqual(store.runtime.messages["s1"]?.map(\.id), ["m1"])
        XCTAssertNil(store.errorMessage)
    }
}


private final class CancelledURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.cancelled))
    }
    override func stopLoading() {}
}

final class AgentClientCancellationTests: XCTestCase {
    func testCancelledRequestIsNotReportedAsOffline() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CancelledURLProtocol.self]
        let client = try AgentServerClient(
            baseURL: URL(string: "https://agent.example.invalid")!,
            password: "secret",
            session: URLSession(configuration: configuration)
        )
        do {
            _ = try await client.serverInfo()
            XCTFail("must throw cancellation")
        } catch is CancellationError {
            // expected
        } catch {
            XCTFail("cancellation must not become \(error)")
        }
    }
}
