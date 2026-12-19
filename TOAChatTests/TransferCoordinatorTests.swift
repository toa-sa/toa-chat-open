import XCTest
import SwiftData
@testable import TOAChat

private final class MockTransferClient: AgentServerClientProtocol, @unchecked Sendable {
    var model = AgentModelInfo(id: "model-x", modelID: "model-x", providerID: "prov", name: "Model X", variants: [
        AgentModelVariant(id: "none"), AgentModelVariant(id: "low"), AgentModelVariant(id: "high"), AgentModelVariant(id: "max")
    ])
    var importError: AgentClientError?
    var deleteError: AgentClientError?
    var existingMessages: [AgentMessage] = []
    var messagesBySession: [String: [AgentMessage]] = [:]
    var importedPayloads: [AgentImportPayload] = []
    var deletedSessionIDs: [String] = []
    var importCalls = 0
    var visibleModelRulesResult: ModelVisibilityRules?

    func serverInfo() async throws -> AgentServerInfo { AgentServerInfo(version: "2.5.1", urls: []) }
    func projects() async throws -> [AgentProject] { [] }
    func sessions(limit: Int, cursor: String?, project: String?) async throws -> (items: [AgentSessionSummary], next: String?) { ([], nil) }
    func messages(sessionID: String, limit: Int) async throws -> [AgentMessage] {
        if let list = messagesBySession[sessionID] { return list }
        if !existingMessages.isEmpty { return existingMessages }
        throw AgentClientError.notFound
    }
    func deleteSession(sessionID: String) async throws {
        if let deleteError { throw deleteError }
        deletedSessionIDs.append(sessionID)
        messagesBySession[sessionID] = nil
    }
    func createSession(directory: String) async throws -> AgentSessionSummary { throw AgentClientError.server(500) }
    func sendPrompt(sessionID: String, text: String) async throws {}
    func interrupt(sessionID: String) async throws {}
    func permissions(sessionID: String) async throws -> [AgentPermissionRequest] { [] }
    func replyPermission(sessionID: String, requestID: String, decision: String) async throws {}
    func forms(sessionID: String) async throws -> [AgentFormInfo] { [] }
    func replyForm(sessionID: String, formID: String, answer: [String: AgentFormValue]) async throws {}
    func cancelForm(sessionID: String, formID: String) async throws {}
    func models(directory: String) async throws -> [AgentModelInfo] { [model] }
    func visibleModelRules() async throws -> ModelVisibilityRules? { visibleModelRulesResult }
    func defaultModel(directory: String) async throws -> AgentModelInfo? { model }
    func agents(directory: String) async throws -> [AgentAgentInfo] { [AgentAgentInfo(id: "build", name: "Build", mode: "primary", hidden: false)] }
    func switchModel(sessionID: String, model: AgentModelRef) async throws {}
    func importSession(_ payload: AgentImportPayload) async throws -> AgentSessionSummary {
        importCalls += 1
        importedPayloads.append(payload)
        if let importError { throw importError }
        messagesBySession[payload.info.id] = payload.messages.map { message in
            if message.type == "user" {
                return AgentMessage(id: message.id, type: "user", createdAt: Date(timeIntervalSince1970: message.time.created / 1000), text: message.text, parts: [], agent: nil, model: nil, finish: nil, errorText: nil)
            }
            let parts: [AgentContentPart] = (message.content ?? []).map { content in
                content.type == "reasoning" ? .reasoning(content.text) : .text(content.text)
            }
            return AgentMessage(id: message.id, type: "assistant", createdAt: Date(timeIntervalSince1970: message.time.created / 1000), text: nil, parts: parts, agent: message.agent, model: message.model, finish: message.finish, errorText: nil)
        }
        return AgentSessionSummary(id: payload.info.id, projectID: payload.info.projectID, title: payload.info.title, agent: "build", model: nil, time: AgentTime(created: 0, updated: 1, completed: nil, ran: nil), location: payload.location)
    }
    func events() -> AsyncThrowingStream<AgentStreamEvent, Error> { AsyncThrowingStream { $0.finish() } }
}

@MainActor
final class TransferCoordinatorTests: XCTestCase {
    private let project = AgentProject(id: "prj", canonical: "/Users/me/proj", name: "Proj")

    private func setup() throws -> (ModelContext, ChatThread) {
        let schema = Schema([ProviderConfig.self, ChatThread.self, ChatMessage.self, TransferSettings.self])
        let ctx = ModelContext(try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]))
        let t = ChatThread(title: "محادثة", providerID: UUID(), providerNameSnapshot: "P", baseURLSnapshot: "https://example.invalid/v1", modelID: "m", modelNameSnapshot: "M")
        ctx.insert(t)
        t.messages.append(ChatMessage(role: .user, text: "سؤال"))
        t.messages.append(ChatMessage(role: .assistant, text: "جواب", status: .done))
        try ctx.save()
        return (ctx, t)
    }

    func testTransferUsesOnlyVisibleModels() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        client.visibleModelRulesResult = ModelVisibilityRules(visibleKeys: ["other|model-y"], knownKeys: nil)
        let coordinator = TransferCoordinator(context: ctx, client: client)
        coordinator.confirmConsent(project: project, autoTransfer: true)
        await coordinator.enqueueEligible()
        XCTAssertEqual(thread.transferState, .failed)
        XCTAssertEqual(thread.transferError, "لا توجد موديلات ظاهرة من إعدادات الماك.")
        XCTAssertEqual(client.importCalls, 0)
    }

    func testTransferSucceedsWithVisibleModel() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        client.visibleModelRulesResult = ModelVisibilityRules(visibleKeys: ["prov|model-x"], knownKeys: nil)
        let coordinator = TransferCoordinator(context: ctx, client: client)
        coordinator.confirmConsent(project: project, autoTransfer: true)
        await coordinator.enqueueEligible()
        XCTAssertEqual(thread.transferState, .transferred)
        XCTAssertEqual(client.importCalls, 1)
    }

    func testConsentRequiredBeforeAutoTransfer() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        let coordinator = TransferCoordinator(context: ctx, client: client)
        await coordinator.enqueueEligible()
        XCTAssertEqual(thread.transferState, .local)
        XCTAssertEqual(client.importCalls, 0)
    }

    func testSuccessfulTransferMarksThreadAndStoresSession() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        let coordinator = TransferCoordinator(context: ctx, client: client)
        coordinator.confirmConsent(project: project, autoTransfer: true)
        await coordinator.enqueueEligible()
        XCTAssertEqual(client.importCalls, 1)
        XCTAssertEqual(thread.transferState, .transferred)
        XCTAssertTrue(thread.importedSessionID?.hasPrefix("ses_import_") == true)
        XCTAssertEqual(thread.attemptCount, 1)
        // إعادة التشغيل لا تنقل مرة ثانية
        await coordinator.enqueueEligible()
        XCTAssertEqual(client.importCalls, 1)
    }

    func testConflictWithMatchingExistingSessionMarksTransferred() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        client.importError = .conflict("Session already exists")
        client.existingMessages = [
            AgentMessage(id: "u", type: "user", createdAt: Date(timeIntervalSince1970: 1), text: "سؤال", parts: [], agent: nil, model: nil, finish: nil, errorText: nil),
            AgentMessage(id: "a", type: "assistant", createdAt: Date(timeIntervalSince1970: 2), text: nil, parts: [.text("جواب")], agent: nil, model: nil, finish: nil, errorText: nil)
        ]
        let coordinator = TransferCoordinator(context: ctx, client: client)
        coordinator.confirmConsent(project: project, autoTransfer: true)
        await coordinator.enqueueEligible()
        XCTAssertEqual(thread.transferState, .transferred)
    }

    func testConflictWithDifferentExistingSessionFailsThread() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        client.importError = .conflict("Session already exists")
        client.existingMessages = [
            AgentMessage(id: "u", type: "user", createdAt: Date(timeIntervalSince1970: 1), text: "سؤال", parts: [], agent: nil, model: nil, finish: nil, errorText: nil),
            AgentMessage(id: "a", type: "assistant", createdAt: Date(timeIntervalSince1970: 2), text: nil, parts: [.text("جواب مختلف")], agent: nil, model: nil, finish: nil, errorText: nil)
        ]
        let coordinator = TransferCoordinator(context: ctx, client: client)
        coordinator.confirmConsent(project: project, autoTransfer: true)
        await coordinator.enqueueEligible()
        XCTAssertEqual(thread.transferState, .failed)
        XCTAssertNotNil(thread.transferError)
    }

    func testConnectionErrorPausesQueueWithoutFailingThread() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        client.importError = .network
        let coordinator = TransferCoordinator(context: ctx, client: client)
        coordinator.confirmConsent(project: project, autoTransfer: true)
        await coordinator.enqueueEligible()
        XCTAssertEqual(thread.transferState, .pendingTransfer)
    }

    func testRetryAfterNetworkFailureSucceeds() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        client.importError = .network
        let coordinator = TransferCoordinator(context: ctx, client: client)
        coordinator.confirmConsent(project: project, autoTransfer: true)
        await coordinator.enqueueEligible()
        XCTAssertEqual(thread.transferState, .pendingTransfer)
        client.importError = nil
        await coordinator.enqueueEligible()
        XCTAssertEqual(thread.transferState, .transferred)
        XCTAssertEqual(client.importCalls, 2)
    }

    func testPayloadServerErrorMarksThreadFailed() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        client.importError = .server(400)
        let coordinator = TransferCoordinator(context: ctx, client: client)
        coordinator.confirmConsent(project: project, autoTransfer: true)
        await coordinator.enqueueEligible()
        XCTAssertEqual(thread.transferState, .failed)
    }

    func testExcludedThreadIsNotTransferred() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        let coordinator = TransferCoordinator(context: ctx, client: client)
        coordinator.confirmConsent(project: project, autoTransfer: true)
        coordinator.setExcluded(threadID: thread.id, excluded: true)
        await coordinator.enqueueEligible()
        XCTAssertEqual(client.importCalls, 0)
        XCTAssertEqual(thread.transferState, .local)
    }

    func testActiveChatIsNotTransferredUntilClosed() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        let registry = ActiveChatRegistry()
        let coordinator = TransferCoordinator(context: ctx, client: client, activeChats: registry)
        coordinator.confirmConsent(project: project, autoTransfer: true)
        registry.enter(thread.id)
        await coordinator.enqueueEligible()
        XCTAssertEqual(client.importCalls, 0)
        XCTAssertEqual(thread.transferState, .local)
        registry.leave(thread.id)
        await coordinator.enqueueEligible()
        XCTAssertEqual(client.importCalls, 1)
        XCTAssertEqual(thread.transferState, .transferred)
    }

    func testTransferPreservesSelectedReasoningLevel() async throws {
        let (ctx, thread) = try setup()
        ReasoningStore.setLevel("high", for: thread.id)
        defer { ReasoningStore.setLevel("default", for: thread.id) }
        let client = MockTransferClient()
        let coordinator = TransferCoordinator(context: ctx, client: client, activeChats: ActiveChatRegistry())
        coordinator.confirmConsent(project: project, autoTransfer: true)
        await coordinator.enqueueEligible()
        XCTAssertEqual(client.importedPayloads.first?.info.model?.variant, "high")
        XCTAssertEqual(ReasoningStore.level(for: thread.id), "high")
    }

    func testTransferNormalizesLegacyUnsupportedReasoningLevel() async throws {
        let (ctx, thread) = try setup()
        ReasoningStore.setLevel("medium", for: thread.id)
        defer { ReasoningStore.setLevel("default", for: thread.id) }
        let client = MockTransferClient()
        let coordinator = TransferCoordinator(context: ctx, client: client, activeChats: ActiveChatRegistry())
        coordinator.confirmConsent(project: project, autoTransfer: true)
        await coordinator.enqueueEligible()
        XCTAssertEqual(client.importedPayloads.first?.info.model?.variant, "default")
        XCTAssertEqual(ReasoningStore.level(for: thread.id), "default")
    }

    func testRepairReplacesIncompleteSessionWithFullConversation() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        let oldID = "ses_import_old"
        let oldToken = UUID()
        let oldHash = TransferPayloadBuilder.contentHash(thread)
        thread.transferToken = oldToken
        thread.transferState = .transferred
        thread.importedSessionID = oldID
        thread.snapshotMessageCount = thread.messages.count
        thread.snapshotHash = oldHash
        thread.messages.append(ChatMessage(role: .user, text: "سؤال ثاني"))
        thread.messages.append(ChatMessage(role: .assistant, text: "جواب ثاني", reasoning: "تفكير ثانٍ", status: .done))
        try ctx.save()
        client.messagesBySession[oldID] = [
            AgentMessage(id: "u1", type: "user", createdAt: Date(timeIntervalSince1970: 1), text: "سؤال", parts: [], agent: nil, model: nil, finish: nil, errorText: nil),
            AgentMessage(id: "a1", type: "assistant", createdAt: Date(timeIntervalSince1970: 2), text: nil, parts: [.text("جواب")], agent: nil, model: nil, finish: nil, errorText: nil)
        ]
        ReasoningStore.setLevel("high", for: thread.id)
        defer { ReasoningStore.setLevel("default", for: thread.id) }
        let coordinator = TransferCoordinator(context: ctx, client: client, activeChats: ActiveChatRegistry())
        coordinator.confirmConsent(project: project, autoTransfer: true)
        await coordinator.enqueueEligible()
        XCTAssertEqual(client.deletedSessionIDs, [oldID])
        XCTAssertEqual(client.importCalls, 1)
        XCTAssertEqual(thread.transferState, .transferred)
        XCTAssertNotEqual(thread.importedSessionID, oldID)
        let payload = try XCTUnwrap(client.importedPayloads.first)
        XCTAssertEqual(TransferPayloadBuilder.payloadTexts(payload), ["سؤال", "جواب", "سؤال ثاني", "تفكير ثانٍ", "جواب ثاني"])
        XCTAssertEqual(payload.info.model?.variant, "high")
    }

    func testRepairLeavesSessionAloneWhenMacSessionWasContinued() async throws {
        let (ctx, thread) = try setup()
        let client = MockTransferClient()
        let oldID = "ses_import_old"
        thread.transferState = .transferred
        thread.importedSessionID = oldID
        thread.snapshotMessageCount = thread.messages.count
        thread.snapshotHash = TransferPayloadBuilder.contentHash(thread)
        thread.messages.append(ChatMessage(role: .user, text: "سؤال محلي إضافي"))
        try ctx.save()
        client.messagesBySession[oldID] = [
            AgentMessage(id: "u1", type: "user", createdAt: Date(timeIntervalSince1970: 1), text: "سؤال", parts: [], agent: nil, model: nil, finish: nil, errorText: nil),
            AgentMessage(id: "a1", type: "assistant", createdAt: Date(timeIntervalSince1970: 2), text: nil, parts: [.text("جواب")], agent: nil, model: nil, finish: nil, errorText: nil),
            AgentMessage(id: "a2", type: "assistant", createdAt: Date(timeIntervalSince1970: 3), text: nil, parts: [.text("متابعة على الماك")], agent: nil, model: nil, finish: nil, errorText: nil)
        ]
        let coordinator = TransferCoordinator(context: ctx, client: client, activeChats: ActiveChatRegistry())
        coordinator.confirmConsent(project: project, autoTransfer: true)
        await coordinator.enqueueEligible()
        XCTAssertTrue(client.deletedSessionIDs.isEmpty)
        XCTAssertEqual(client.importCalls, 0)
        XCTAssertEqual(thread.importedSessionID, oldID)
    }
}
