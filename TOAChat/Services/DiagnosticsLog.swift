import Foundation

struct DiagnosticEntry: Codable, Equatable, Identifiable {
    let id: UUID
    let date: Date
    let category: String
    let message: String
}

enum DiagnosticsLog {
    private static let storageKey = "toachat.diagnostics.v1"
    private static let maxEntries = 120
    private static let lock = NSLock()
    nonisolated(unsafe) private static let dateFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static func sanitize(_ text: String) -> String {
        var value = text
        let patterns: [(String, String)] = [
            (#"https?://\S+"#, "[رابط مخفي]"),
            (#"(?i)(Bearer|Basic)\s+[A-Za-z0-9._=+/\\-]+"#, "$1 [مخفي]"),
            (#"(?i)(password|passcode|token|secret|api[_-]?key|authorization)\s*[:=]\s*[^\s,;]+"#, "$1: [مخفي]"),
            (#"[A-Za-z0-9+/=]{60,}"#, "[بيانات مخفية]")
        ]
        for (pattern, replacement) in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(value.startIndex..., in: value)
                value = regex.stringByReplacingMatches(in: value, range: range, withTemplate: replacement)
            }
        }
        if value.count > 600 { value = String(value.prefix(600)) + "…" }
        return value
    }

    static func record(category: String, message: String) {
        let entry = DiagnosticEntry(id: UUID(), date: Date(), category: category, message: sanitize(message))
        lock.lock()
        defer { lock.unlock() }
        var list = loadUnlocked()
        list.append(entry)
        if list.count > maxEntries { list.removeFirst(list.count - maxEntries) }
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    static func entries() -> [DiagnosticEntry] {
        lock.lock()
        defer { lock.unlock() }
        return loadUnlocked()
    }

    static func exportText() -> String {
        let list = entries()
        guard !list.isEmpty else { return "لا توجد سجلات تشخيص حتى الآن." }
        return list.map { entry in
            "[\(dateFormatter.string(from: entry.date))] \(entry.category): \(entry.message)"
        }.joined(separator: "\n")
    }

    static func clear() {
        lock.lock()
        defer { lock.unlock() }
        UserDefaults.standard.removeObject(forKey: storageKey)
    }

    private static func loadUnlocked() -> [DiagnosticEntry] {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let list = try? JSONDecoder().decode([DiagnosticEntry].self, from: data) else { return [] }
        return list
    }
}
