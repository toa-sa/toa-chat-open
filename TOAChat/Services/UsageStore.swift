import Foundation
import Observation

struct UsageEntry: Codable, Equatable, Sendable {
    var promptTokens: Int = 0
    var completionTokens: Int = 0
    var totalTokens: Int = 0
    var costUSD: Double = 0
}

struct UsageTotals: Equatable, Sendable {
    var totalTokens: Int = 0
    var costUSD: Double = 0
    var hasData: Bool { totalTokens > 0 || costUSD > 0 }
}

enum UsageFormatter {
    static func formatTokens(_ value: Int) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        return f.string(from: NSNumber(value: value)) ?? String(value)
    }
    static func summary(tokens: Int, costUSD: Double) -> String {
        var parts: [String] = []
        if tokens > 0 { parts.append("التوكنز: \(formatTokens(tokens))") }
        if costUSD > 0 {
            let digits = costUSD < 0.0001 ? 6 : 4
            parts.append("التكلفة: \(String(format: "$%.\(digits)f", costUSD))")
        }
        return parts.joined(separator: " · ")
    }
}

@MainActor
@Observable
final class UsageStore {
    static let shared = UsageStore()
    private var entries: [String: UsageEntry] = [:]
    private var loaded = false

    private var fileURL: URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        let dir = base.appendingPathComponent("TOAChat", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("usage.json")
    }

    private func ensureLoaded() {
        guard !loaded else { return }
        loaded = true
        if let data = try? Data(contentsOf: fileURL), let decoded = try? JSONDecoder().decode([String: UsageEntry].self, from: data) {
            entries = decoded
        }
    }

    func record(messageID: UUID, prompt: Int?, completion: Int?, total: Int?, cost: Double?) {
        ensureLoaded()
        let p = prompt ?? 0
        let c = completion ?? 0
        let t = total ?? (p + c)
        let costValue = cost ?? 0
        guard t > 0 || costValue > 0 else { return }
        var entry = entries[messageID.uuidString] ?? UsageEntry()
        if p > 0 { entry.promptTokens = p }
        if c > 0 { entry.completionTokens = c }
        if t > 0 { entry.totalTokens = max(entry.totalTokens, t) }
        if costValue > 0 { entry.costUSD = max(entry.costUSD, costValue) }
        entries[messageID.uuidString] = entry
        save()
    }

    func totals(for messageIDs: [UUID]) -> UsageTotals {
        ensureLoaded()
        var result = UsageTotals()
        for id in messageIDs {
            guard let entry = entries[id.uuidString] else { continue }
            result.totalTokens += entry.totalTokens
            result.costUSD += entry.costUSD
        }
        return result
    }

    func clear() {
        entries = [:]
        loaded = true
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
