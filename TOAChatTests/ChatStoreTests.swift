import XCTest
import SwiftData
@testable import TOAChat

private final class FakeKeychain: KeychainStore {
    var values: [String: Data] = [:]
    func set(_ data: Data, for key: String) throws { values[key] = data }
    func get(_ key: String) throws -> Data? { values[key] }
    func delete(_ key: String) throws { values[key] = nil }
}

private struct FakeDirectClient: DirectChatClient {
    let events: [ChatStreamEvent]
    func fetchModels(baseURL: URL, apiKey: String) async throws -> [RemoteModel] { [] }
    func stream(baseURL: URL, apiKey: String, model: String, messages: [DirectPromptMessage], webSearch: Bool, reasoningLevel: String) -> AsyncThrowingStream<ChatStreamEvent, Error> {
        AsyncThrowingStream { c in
            for e in events { c.yield(e) }
            c.finish()
        }
    }
}

@MainActor
final class ChatStoreTests: XCTestCase {
    private func context() throws -> ModelContext {
        let schema = Schema([ProviderConfig.self, ChatThread.self, ChatMessage.self, TransferSettings.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        return ModelContext(container)
    }

    func testTitleTruncatesLocallyAtWordBoundary() {
        let long = String(repeating: "كلمة ", count: 20)
        let title = ChatStore.title(from: long)
        XCTAssertLessThanOrEqual(title.count, 40)
        XCTAssertFalse(title.hasSuffix(" "))
    }

    @MainActor func testHistoryStartsWithArabicLanguageInstructionByDefault() throws {
        let ctx = try context()
        let t = ChatThread(title: "t", providerID: UUID(), providerNameSnapshot: "P", baseURLSnapshot: "https://example.invalid/v1", modelID: "m", modelNameSnapshot: "M")
        ctx.insert(t)
        t.messages.append(ChatMessage(role: .user, text: "مرحبا"))
        try ctx.save()
        let history = ChatStore.buildHistory(thread: t, excluding: UUID(), includeLanguageInstruction: true)
        XCTAssertEqual(history.first?.role, "system")
        XCTAssertTrue(history.first?.content.contains("العربية") == true)
        XCTAssertTrue(history.first?.content.contains("الإنجليزية") == true)
        XCTAssertTrue(history.first?.content.contains("صراحةً") == true)
        XCTAssertEqual(history.last?.role, "user")
    }

    func testRetryReplacesLastAssistantInsteadOfAppending() async throws {
        let ctx = try context()
        let store = ChatStore(context: ctx, client: FakeDirectClient(events: [.textDelta("رد أول")]), keychain: FakeKeychain())
        let thread = ChatThread(title: "", providerID: UUID(), providerNameSnapshot: "P", baseURLSnapshot: "https://example.invalid/v1", modelID: "m", modelNameSnapshot: "M")
        ctx.insert(thread)
        try ctx.save()
        store.send(thread: thread, text: "سؤال")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(thread.messages.filter { $0.role == .assistant }.count, 1)
        store.retryLast(thread: thread)
        try await Task.sleep(for: .milliseconds(200))
        let assistants = thread.orderedMessages.filter { $0.role == .assistant }
        XCTAssertEqual(assistants.count, 1)
        XCTAssertEqual(assistants.first?.text, "رد أول")
    }

    func testTransferredThreadRejectsNewMessagesAndRetries() async throws {
        let ctx = try context()
        let store = ChatStore(context: ctx, client: FakeDirectClient(events: [.textDelta("رد جديد")]), keychain: FakeKeychain())
        let thread = ChatThread(title: "", providerID: UUID(), providerNameSnapshot: "P", baseURLSnapshot: "https://example.invalid/v1", modelID: "m", modelNameSnapshot: "M")
        ctx.insert(thread)
        thread.messages.append(ChatMessage(role: .user, text: "سؤال"))
        thread.messages.append(ChatMessage(role: .assistant, text: "جواب", status: .done))
        thread.transferState = .transferred
        try ctx.save()
        let before = thread.messages.count
        store.send(thread: thread, text: "رسالة جديدة")
        store.retryLast(thread: thread)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(thread.messages.count, before)
    }
}
