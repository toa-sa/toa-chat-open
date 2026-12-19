import Foundation

/// قواعد إظهار الموديلات في التطبيق.
/// `visibleKeys` هي الموديلات المختارة من لوحة الماك، و`knownKeys` هي كل الموديلات التي كانت موجودة وقت آخر حفظ.
/// أي موديل جديد يُضاف بعد ذلك ولا يوجد في `knownKeys` يظهر تلقائيًا.
struct ModelVisibilityRules: Equatable, Sendable {
    let visibleKeys: Set<String>
    let knownKeys: Set<String>?

    func allows(key: String) -> Bool {
        if visibleKeys.contains(key) { return true }
        if let knownKeys { return !knownKeys.contains(key) }
        return false
    }
}

enum ModelVisibility {
    static func key(providerID: String, modelID: String) -> String {
        "\(providerID)|\(modelID)"
    }

    static func key(for model: AgentModelInfo) -> String {
        key(providerID: model.providerID, modelID: model.id)
    }

    private static func validKeys(_ raw: [Any]) -> Set<String>? {
        var keys = Set<String>()
        for item in raw {
            guard let value = item as? String else { continue }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.contains("|") else { continue }
            keys.insert(trimmed)
        }
        return keys
    }

    /// nil = كل الموديلات ظاهرة (ملف غير موجود أو تالف).
    static func parse(_ data: Data) -> ModelVisibilityRules? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = object["version"] as? Int, version == 1,
              let rawModels = object["models"] as? [Any] else {
            return nil
        }
        let visible: Set<String>
        if rawModels.isEmpty {
            visible = []
        } else {
            guard let parsed = validKeys(rawModels), !parsed.isEmpty else { return nil }
            visible = parsed
        }
        var known: Set<String>?
        if let rawKnown = object["known"] as? [Any],
           let parsedKnown = validKeys(rawKnown), !parsedKnown.isEmpty {
            known = parsedKnown
        }
        return ModelVisibilityRules(visibleKeys: visible, knownKeys: known)
    }

    static func parseAllowlist(_ data: Data) -> Set<String>? {
        parse(data)?.visibleKeys
    }

    static func allows(_ model: AgentModelInfo, rules: ModelVisibilityRules?) -> Bool {
        guard let rules else { return true }
        return rules.allows(key: key(for: model))
    }

    static func filter(models: [AgentModelInfo], rules: ModelVisibilityRules?) -> [AgentModelInfo] {
        guard let rules else { return models }
        return models.filter { rules.allows(key: key(for: $0)) }
    }
}
