import Foundation

enum ModelVisibility {
    static func key(providerID: String, modelID: String) -> String {
        "\(providerID)|\(modelID)"
    }

    static func key(for model: AgentModelInfo) -> String {
        key(providerID: model.providerID, modelID: model.id)
    }

    /// nil = كل الموديلات ظاهرة (ملف غير موجود أو تالف)، ومجموعة فارغة = لا شيء ظاهر.
    static func parseAllowlist(_ data: Data) -> Set<String>? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = object["version"] as? Int, version == 1,
              let rawModels = object["models"] as? [Any] else {
            return nil
        }
        if rawModels.isEmpty { return [] }
        var keys = Set<String>()
        for item in rawModels {
            guard let raw = item as? String else { continue }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.contains("|") else { continue }
            keys.insert(trimmed)
        }
        return keys.isEmpty ? nil : keys
    }

    static func allows(_ model: AgentModelInfo, keys: Set<String>?) -> Bool {
        guard let keys else { return true }
        return keys.contains(key(for: model))
    }

    static func filter(models: [AgentModelInfo], keys: Set<String>?) -> [AgentModelInfo] {
        guard let keys else { return models }
        return models.filter { keys.contains(key(for: $0)) }
    }
}
