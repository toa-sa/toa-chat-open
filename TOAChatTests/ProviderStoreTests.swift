import XCTest
import SwiftData
@testable import TOAChat

@MainActor
final class ProviderStoreTests: XCTestCase {
    private func context() throws -> ModelContext {
        let schema = Schema([ProviderConfig.self, ChatThread.self, ChatMessage.self, TransferSettings.self])
        return ModelContext(try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]))
    }

    func testBaseURLValidationRequiresHTTPSExceptLoopback() {
        XCTAssertTrue(ProviderStore.isValidBaseURL("https://openrouter.ai/api/v1"))
        XCTAssertFalse(ProviderStore.isValidBaseURL("http://example.com/v1"))
        XCTAssertTrue(ProviderStore.isValidBaseURL("http://127.0.0.1:8080/v1"))
        XCTAssertFalse(ProviderStore.isValidBaseURL("not a url"))
    }

    func testBuiltInsHaveLockedBaseURLs() {
        XCTAssertEqual(ProviderStore.builtInOpenRouterURL, "https://openrouter.ai/api/v1")
        XCTAssertEqual(ProviderStore.builtInVeniceURL, "https://api.venice.ai/api/v1")
    }

    func testDeleteBlockedWhileThreadStreamingAndHistoryReadOnlyOtherwise() throws {
        let ctx = try context()
        let store = ProviderStore(context: ctx, keychain: FakeKeychainForProviders(), client: FakeProviderClient())
        let p = ProviderConfig(name: "OpenRouter", baseURL: ProviderStore.builtInOpenRouterURL, defaultModelID: "m", isBuiltIn: true)
        ctx.insert(p)
        let t = ChatThread(title: "t", providerID: p.id, providerNameSnapshot: p.name, baseURLSnapshot: p.baseURL, modelID: "m", modelNameSnapshot: "M")
        ctx.insert(t)
        t.messages.append(ChatMessage(role: .assistant, text: "", status: .streaming))
        try ctx.save()
        XCTAssertThrowsError(try store.delete(providerID: p.id))
        t.messages.first?.status = .done
        try ctx.save()
        XCTAssertNoThrow(try store.delete(providerID: p.id))
        XCTAssertTrue(store.isThreadReadOnly(t))
    }

    func testDefaultModelRequiredBeforeNewChat() throws {
        let ctx = try context()
        let p = ProviderConfig(name: "P", baseURL: "https://example.invalid/v1", defaultModelID: nil)
        ctx.insert(p)
        XCTAssertFalse(ProviderStore.hasUsableDefault(p))
    }

    func testOpenRouterPrefersDeepSeekFlashLatestWhenAvailable() throws {
        let ctx = try context()
        let p = ProviderConfig(name: "OpenRouter", baseURL: ProviderStore.builtInOpenRouterURL, defaultModelID: "other", isBuiltIn: true)
        ctx.insert(p)
        p.setModels([
            RemoteModel(id: "other", name: "Other Model"),
            RemoteModel(id: "~deepseek/deepseek-flash-latest", name: "DeepSeek: DeepSeek Flash Latest")
        ])
        XCTAssertEqual(ProviderStore.effectiveDefaultModelID(for: p), "~deepseek/deepseek-flash-latest")
    }

    func testOpenRouterFallsBackWhenDeepSeekFlashLatestMissing() throws {
        let ctx = try context()
        let p = ProviderConfig(name: "OpenRouter", baseURL: ProviderStore.builtInOpenRouterURL, defaultModelID: "other", isBuiltIn: true)
        ctx.insert(p)
        p.setModels([RemoteModel(id: "other", name: "Other Model")])
        XCTAssertEqual(ProviderStore.effectiveDefaultModelID(for: p), "other")
    }

    func testOtherProvidersKeepTheirDefault() throws {
        let ctx = try context()
        let p = ProviderConfig(name: "Venice", baseURL: ProviderStore.builtInVeniceURL, defaultModelID: "v1", isBuiltIn: true)
        ctx.insert(p)
        p.setModels([
            RemoteModel(id: "v1", name: "Venice One"),
            RemoteModel(id: "~deepseek/deepseek-flash-latest", name: "DeepSeek: DeepSeek Flash Latest")
        ])
        XCTAssertEqual(ProviderStore.effectiveDefaultModelID(for: p), "v1")
    }

    func testRefreshingOpenRouterModelsSetsDeepSeekFlashLatestAsDefault() throws {
        let ctx = try context()
        let store = ProviderStore(context: ctx, keychain: FakeKeychainForProviders(), client: FakeProviderClient())
        let p = ProviderConfig(name: "OpenRouter", baseURL: ProviderStore.builtInOpenRouterURL, defaultModelID: "other", isBuiltIn: true)
        ctx.insert(p)
        store.setModels([
            RemoteModel(id: "other", name: "Other Model"),
            RemoteModel(id: "~deepseek/deepseek-flash-latest", name: "DeepSeek: DeepSeek Flash Latest")
        ], for: p)
        XCTAssertEqual(p.defaultModelID, "~deepseek/deepseek-flash-latest")
    }

    func testRefreshingOpenRouterModelsWithoutPreferredKeepsExistingDefault() throws {
        let ctx = try context()
        let store = ProviderStore(context: ctx, keychain: FakeKeychainForProviders(), client: FakeProviderClient())
        let p = ProviderConfig(name: "OpenRouter", baseURL: ProviderStore.builtInOpenRouterURL, defaultModelID: "other", isBuiltIn: true)
        ctx.insert(p)
        store.setModels([RemoteModel(id: "other", name: "Other Model")], for: p)
        XCTAssertEqual(p.defaultModelID, "other")
    }
}

final class FakeKeychainForProviders: KeychainStore {
    var values: [String: Data] = [:]
    func set(_ data: Data, for key: String) throws { values[key] = data }
    func get(_ key: String) throws -> Data? { values[key] }
    func delete(_ key: String) throws { values[key] = nil }
}

struct FakeProviderClient: DirectChatClient {
    func fetchModels(baseURL: URL, apiKey: String) async throws -> [RemoteModel] { [RemoteModel(id: "m", name: "Model M")] }
    func stream(baseURL: URL, apiKey: String, model: String, messages: [DirectPromptMessage], webSearch: Bool, reasoningLevel: String) -> AsyncThrowingStream<ChatStreamEvent, Error> { AsyncThrowingStream { $0.finish() } }
}
