import Foundation

enum ReasoningLevel: String, CaseIterable, Identifiable, Sendable {
    case `default`, none, minimal, low, medium, high, xhigh, max
    var id: String { rawValue }
    var title: String {
        switch self {
        case .default: return "افتراضي"
        case .none: return "بدون"
        case .minimal: return "أدنى"
        case .low: return "منخفض"
        case .medium: return "متوسط"
        case .high: return "عالي"
        case .xhigh: return "أعلى"
        case .max: return "أقصى"
        }
    }
}

enum ReasoningStore {
    private static let prefix = "reasoningLevel."
    static let lastKey = "lastReasoningLevel"

    static func level(for threadID: UUID) -> String {
        let raw = UserDefaults.standard.string(forKey: prefix + threadID.uuidString) ?? "default"
        return raw == "auto" ? "default" : raw
    }
    static func setLevel(_ level: String, for threadID: UUID) {
        let normalized = level == "auto" ? "default" : level
        UserDefaults.standard.set(normalized, forKey: prefix + threadID.uuidString)
    }
    static var last: String {
        get {
            let raw = UserDefaults.standard.string(forKey: lastKey) ?? "default"
            return raw == "auto" ? "default" : raw
        }
        set {
            let normalized = newValue == "auto" ? "default" : newValue
            UserDefaults.standard.set(normalized, forKey: lastKey)
        }
    }
    static func displayTitle(for raw: String) -> String {
        if raw == "auto" || raw == "default" { return "افتراضي" }
        if let level = ReasoningLevel(rawValue: raw) { return level.title }
        switch raw.lowercased() {
        case "none", "off": return "بدون"
        case "minimal": return "أدنى"
        case "low": return "منخفض"
        case "medium": return "متوسط"
        case "high": return "عالي"
        case "xhigh": return "أعلى"
        case "max": return "أقصى"
        case "thinking": return "تفكير"
        default: return raw
        }
    }
    static func normalized(_ raw: String, options: [String]) -> String {
        if raw == "auto" { return options.contains("default") ? "default" : (options.first ?? "default") }
        return options.contains(raw) ? raw : (options.contains("default") ? "default" : (options.first ?? "default"))
    }
}
