import Foundation
import Observation

/// يوائم مستويات التفكير في المحادثة المباشرة مع متغيرات الموديل في خدمة الماك.
@MainActor
@Observable
final class ReasoningCatalog {
    static let shared = ReasoningCatalog()
    static let cacheKey = "reasoningCatalog.v1"
    /// احتياطي فقط عند عدم توفر كتالوج الخدمة بعد (مستويات موديل DeepSeek الافتراضي في الخدمة).
    static let fallbackVariants = ["none", "low", "high", "max"]

    private let defaults: UserDefaults
    private var levelsByModel: [String: [String]]
    private var loading: Set<String> = []
    private var lastRefresh: [String: Date] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.levelsByModel = (defaults.dictionary(forKey: Self.cacheKey) as? [String: [String]]) ?? [:]
    }

    func levels(for modelID: String) -> [String] {
        if let cached = levelsByModel[modelID], !cached.isEmpty { return cached }
        return Self.fallbackVariants
    }

    /// القائمة النهائية مطابقة لقائمة الخدمة: افتراضي ثم متغيرات الموديل كما هي.
    func options(for modelID: String) -> [String] {
        var result = ["default"]
        for value in levels(for: modelID) where !result.contains(value) {
            result.append(value)
        }
        return result
    }

    func normalizedLevel(_ raw: String, for modelID: String) -> String {
        ReasoningStore.normalized(raw, options: options(for: modelID))
    }

    func update(models: [AgentModelInfo]) {
        var changed = false
        for model in models {
            let variants = (model.variants ?? []).map(\.id)
            guard !variants.isEmpty else { continue }
            for key in Set([model.id, model.modelID].compactMap { $0 }) where levelsByModel[key] != variants {
                levelsByModel[key] = variants
                changed = true
            }
        }
        if changed { persist() }
    }

    func refresh(modelID: String, directory: String) async {
        let normalized = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty, !loading.contains(normalized) else { return }
        if let last = lastRefresh[normalized], Date().timeIntervalSince(last) < 300 { return }
        loading.insert(normalized)
        defer { loading.remove(normalized) }
        let urlString = AgentEndpointStore.load()
        guard let url = URL(string: urlString), AgentServerClient.isAllowedServerURL(url) else { return }
        let password = (try? KeychainStoreImpl().getString(KeychainKey.agentPassword)) ?? ""
        guard !password.isEmpty, let client = try? AgentServerClient(baseURL: url, password: password) else { return }
        guard let models = try? await client.models(directory: directory),
              let model = models.first(where: { $0.id == normalized || $0.modelID == normalized }),
              let variants = model.variants?.map(\.id), !variants.isEmpty else { return }
        lastRefresh[normalized] = Date()
        update(models: [model])
    }

    private func persist() {
        defaults.set(levelsByModel, forKey: Self.cacheKey)
    }
}
