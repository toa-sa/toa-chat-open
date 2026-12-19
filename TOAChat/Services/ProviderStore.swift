import Foundation
import SwiftData
import Observation

enum ProviderDeleteError: Error { case inUse }

@MainActor
@Observable
final class ProviderStore {
    static let builtInOpenRouterURL = "https://openrouter.ai/api/v1"
    static let builtInVeniceURL = "https://api.venice.ai/api/v1"
    /// الموديل الافتراضي المفضّل لمزوّد OpenRouter: DeepSeek Flash Latest.
    static let preferredOpenRouterModelID = "~deepseek/deepseek-flash-latest"

    let context: ModelContext
    let keychain: KeychainStore
    let client: DirectChatClient

    init(context: ModelContext, keychain: KeychainStore = KeychainStoreImpl(), client: DirectChatClient = ChatCompletionsClient()) {
        self.context = context
        self.keychain = keychain
        self.client = client
    }

    static func isValidBaseURL(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), let host = url.host else { return false }
        if scheme == "https" { return true }
        #if DEBUG
        if scheme == "http", host == "127.0.0.1" || host == "localhost" { return true }
        #endif
        return false
    }

    static func hasUsableDefault(_ provider: ProviderConfig) -> Bool {
        guard let id = provider.defaultModelID, !id.isEmpty else { return false }
        return provider.decodedModels().contains { $0.id == id } || !provider.decodedModels().isEmpty
    }

    /// الموديل الافتراضي الفعلي للمزوّد: لـ OpenRouter يكون DeepSeek Flash Latest إذا توفّر، وإلا المحفوظ.
    static func effectiveDefaultModelID(for provider: ProviderConfig) -> String? {
        let models = provider.decodedModels()
        if provider.isBuiltIn, provider.baseURL == builtInOpenRouterURL,
           models.contains(where: { $0.id == preferredOpenRouterModelID }) {
            return preferredOpenRouterModelID
        }
        guard let current = provider.defaultModelID, !current.isEmpty else { return nil }
        if models.isEmpty || models.contains(where: { $0.id == current }) { return current }
        return nil
    }

    func seedBuiltInsIfNeeded() {
        let all = (try? context.fetch(FetchDescriptor<ProviderConfig>())) ?? []
        if !all.contains(where: { $0.isBuiltIn && $0.baseURL == Self.builtInOpenRouterURL }) {
            context.insert(ProviderConfig(name: "OpenRouter", baseURL: Self.builtInOpenRouterURL, isBuiltIn: true))
        }
        if !all.contains(where: { $0.isBuiltIn && $0.baseURL == Self.builtInVeniceURL }) {
            context.insert(ProviderConfig(name: "Venice", baseURL: Self.builtInVeniceURL, isBuiltIn: true))
        }
        try? context.save()
    }

    func apiKey(for providerID: UUID) -> String {
        (try? keychain.getString(KeychainKey.provider(providerID))) ?? ""
    }

    func setAPIKey(_ key: String, for providerID: UUID) throws {
        try keychain.setString(key.trimmingCharacters(in: .whitespacesAndNewlines), for: KeychainKey.provider(providerID))
    }

    func setModels(_ models: [RemoteModel], for provider: ProviderConfig) {
        provider.setModels(models)
        if provider.isBuiltIn, provider.baseURL == Self.builtInOpenRouterURL,
           models.contains(where: { $0.id == Self.preferredOpenRouterModelID }) {
            provider.defaultModelID = Self.preferredOpenRouterModelID
        } else if let current = provider.defaultModelID, !models.contains(where: { $0.id == current }) {
            provider.defaultModelID = nil
        }
        try? context.save()
    }

    func addCustom(name: String, baseURL: String, apiKey: String, models: [RemoteModel] = []) throws -> ProviderConfig {
        guard Self.isValidBaseURL(baseURL) else { throw DirectChatError.invalidURL }
        let provider = ProviderConfig(name: name.trimmingCharacters(in: .whitespacesAndNewlines), baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines), isBuiltIn: false)
        provider.setModels(models)
        context.insert(provider)
        try? context.save()
        try? setAPIKey(apiKey, for: provider.id)
        return provider
    }

    func delete(providerID: UUID) throws {
        let threads = (try? context.fetch(FetchDescriptor<ChatThread>())) ?? []
        if threads.contains(where: { $0.providerID == providerID && $0.messages.contains { $0.status == .streaming } }) {
            throw ProviderDeleteError.inUse
        }
        guard let provider = (try? context.fetch(FetchDescriptor<ProviderConfig>()))?.first(where: { $0.id == providerID }) else { return }
        try? keychain.delete(KeychainKey.provider(providerID))
        context.delete(provider)
        try? context.save()
    }

    func isThreadReadOnly(_ thread: ChatThread) -> Bool {
        let providers = (try? context.fetch(FetchDescriptor<ProviderConfig>())) ?? []
        return thread.transferState == .transferred || !providers.contains { $0.id == thread.providerID }
    }

    func refreshModels(for provider: ProviderConfig) async throws -> [RemoteModel] {
        guard let url = URL(string: provider.baseURL) else { throw DirectChatError.invalidURL }
        let models = try await client.fetchModels(baseURL: url, apiKey: apiKey(for: provider.id))
        await MainActor.run { self.setModels(models, for: provider) }
        return models
    }
}
