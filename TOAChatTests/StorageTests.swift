import XCTest
import SwiftData
@testable import TOAChat

@MainActor
final class StorageTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        let schema = Schema([ProviderConfig.self, ChatThread.self, ChatMessage.self, TransferSettings.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        return ModelContext(container)
    }

    func testThreadDefaultsAndTransferFieldsRoundTrip() throws {
        let ctx = try makeContext()
        let thread = ChatThread(title: "تجربة", providerID: UUID(), providerNameSnapshot: "OpenRouter", baseURLSnapshot: "https://example.invalid/v1", modelID: "m", modelNameSnapshot: "M")
        ctx.insert(thread)
        let msg = ChatMessage(role: .user, text: "مرحبا")
        thread.messages.append(msg)
        try ctx.save()
        let fetched = try ctx.fetch(FetchDescriptor<ChatThread>())
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched[0].transferState, .local)
        XCTAssertEqual(fetched[0].transferExcluded, false)
        XCTAssertEqual(fetched[0].messages.count, 1)
        let settings = try ctx.fetch(FetchDescriptor<TransferSettings>())
        XCTAssertTrue(settings.isEmpty)
    }

    func testCascadeDeletesMessages() throws {
        let ctx = try makeContext()
        let thread = ChatThread(title: "حذف", providerID: UUID(), providerNameSnapshot: "P", baseURLSnapshot: "https://example.invalid/v1", modelID: "m", modelNameSnapshot: "M")
        ctx.insert(thread)
        thread.messages.append(ChatMessage(role: .assistant, text: "رد"))
        try ctx.save()
        ctx.delete(thread)
        try ctx.save()
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<ChatMessage>()).count, 0)
    }

    func testTransferSettingsDefaults() throws {
        let ctx = try makeContext()
        let s = TransferSettings()
        ctx.insert(s)
        try ctx.save()
        XCTAssertTrue(s.autoTransfer)
        XCTAssertFalse(s.hasConfirmedConsent)
        XCTAssertNil(s.targetProjectID)
    }

    @MainActor func testPersistedThreadMessagesSurviveContainerReopen() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("toachat-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("test.store")
        let schema = Schema([ProviderConfig.self, ChatThread.self, ChatMessage.self, TransferSettings.self])
        let config = ModelConfiguration(schema: schema, url: url)
        do {
            let container = try ModelContainer(for: schema, configurations: [config])
            let ctx = ModelContext(container)
            let t = ChatThread(title: "قديمة", providerID: UUID(), providerNameSnapshot: "P", baseURLSnapshot: "https://example.invalid/v1", modelID: "m", modelNameSnapshot: "M")
            ctx.insert(t)
            t.messages.append(ChatMessage(role: .user, text: "سؤال قديم"))
            t.messages.append(ChatMessage(role: .assistant, text: "جواب قديم"))
            try ctx.save()
        }
        let reopened = try ModelContainer(for: schema, configurations: [config])
        let ctx2 = ModelContext(reopened)
        let threads = try ctx2.fetch(FetchDescriptor<ChatThread>())
        XCTAssertEqual(threads.count, 1)
        XCTAssertEqual(threads.first?.title, "قديمة")
        XCTAssertEqual(threads.first?.orderedMessages.count, 2)
        XCTAssertEqual(threads.first?.orderedMessages.last?.text, "جواب قديم")
    }

    func testKeychainKeyNames() {
        let id = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        XCTAssertEqual(KeychainKey.provider(id), "provider.11111111-1111-1111-1111-111111111111")
        XCTAssertEqual(KeychainKey.agentPassword, "agent.server.password")
    }
}
