import Foundation

struct ModelPickerItem: Identifiable, Equatable, Sendable {
    let providerID: String
    let providerName: String
    let modelID: String
    let title: String
    let detail: String?
    let isLocal: Bool
    let priceInputPerMillion: Double?
    let priceOutputPerMillion: Double?
    let releasedAt: Date?
    let modelSizeBillions: Double?

    var key: String { "\(providerID)|\(modelID)" }
    var id: String { key }

    func merging(_ meta: OpenRouterModelMeta) -> ModelPickerItem {
        ModelPickerItem(
            providerID: providerID,
            providerName: providerName,
            modelID: modelID,
            title: title,
            detail: detail ?? ModelPickerCatalog.contextLabel(meta.contextTokens),
            isLocal: isLocal,
            priceInputPerMillion: priceInputPerMillion ?? meta.inputPerMillion,
            priceOutputPerMillion: priceOutputPerMillion ?? meta.outputPerMillion,
            releasedAt: releasedAt ?? meta.releasedAt,
            modelSizeBillions: modelSizeBillions ?? meta.sizeBillions
        )
    }
}

enum ModelPickerFilter: Hashable, Sendable {
    case all
    case local
    case provider(String)
}

struct ModelPickerFilterOption: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let count: Int
    let filter: ModelPickerFilter
}

struct ModelPickerGroup: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let items: [ModelPickerItem]
}

enum ModelPickerCatalog {
    static let localProviderID = "splash"
    static let localNotice = "الموديلات المحلية تحتاج تشغيل Splash TOA على الماك."
    static let newBadgeDays: TimeInterval = 14 * 24 * 60 * 60
    private static let arabicMonths = [
        "يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو",
        "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"
    ]

    static func providerDisplayName(_ providerID: String) -> String {
        switch providerID.lowercased() {
        case localProviderID: return "Splash"
        case "openrouter": return "OpenRouter"
        case "venice": return "Venice"
        default: return providerID
        }
    }

    static func contextLabel(_ context: Int?) -> String? {
        guard let context, context > 0 else { return nil }
        if context >= 1_000_000 { return "سياق \(context / 1_000_000)M" }
        if context >= 1_000 { return "سياق \(context / 1_000)K" }
        return "سياق \(context)"
    }

    static func directItems(providers: [ProviderConfig]) -> [ModelPickerItem] {
        var result: [ModelPickerItem] = []
        var seen = Set<String>()
        for provider in providers {
            for model in provider.decodedModels() {
                let title = model.name?.nilIfEmpty ?? model.id
                let input = model.pricing?.prompt.flatMap { $0 >= 0 ? $0 * 1_000_000 : nil }
                let output = model.pricing?.completion.flatMap { $0 >= 0 ? $0 * 1_000_000 : nil }
                let item = ModelPickerItem(
                    providerID: provider.id.uuidString,
                    providerName: provider.name,
                    modelID: model.id,
                    title: title,
                    detail: contextLabel(model.contextLength),
                    isLocal: false,
                    priceInputPerMillion: input,
                    priceOutputPerMillion: output,
                    releasedAt: model.created.flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil },
                    modelSizeBillions: ModelSizeParser.sizeBillions(description: model.description, name: title, id: model.id)
                )
                if seen.insert(item.key).inserted { result.append(item) }
            }
        }
        return result
    }

    static func agentItems(models: [AgentModelInfo]) -> [ModelPickerItem] {
        var result: [ModelPickerItem] = []
        var seen = Set<String>()
        for model in models {
            let cost = model.cost?.first
            let released = model.time?.released.flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0 / 1000) : nil }
            let item = ModelPickerItem(
                providerID: model.providerID,
                providerName: providerDisplayName(model.providerID),
                modelID: model.id,
                title: model.name.nilIfEmpty ?? model.id,
                detail: contextLabel(model.limit?.context),
                isLocal: model.providerID.lowercased() == localProviderID,
                priceInputPerMillion: cost?.input.flatMap { $0 >= 0 ? $0 : nil },
                priceOutputPerMillion: cost?.output.flatMap { $0 >= 0 ? $0 : nil },
                releasedAt: released,
                modelSizeBillions: ModelSizeParser.sizeBillions(description: nil, name: model.name, id: model.modelID ?? model.id)
            )
            if seen.insert(item.key).inserted { result.append(item) }
        }
        return result
    }

    static func parametersLabel(_ billions: Double) -> String {
        let (value, unit): (Double, String) = billions >= 1000 ? (billions / 1000, "T") : (billions, "B")
        var text = value == value.rounded() ? "\(Int(value))" : String(format: "%.1f", value)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text + unit
    }

    /// «$3», «$0.28», «$0.034», «مجاني».
    static func priceText(_ dollars: Double) -> String {
        if dollars == 0 { return "مجاني" }
        let digits = dollars >= 10 ? 0 : (dollars >= 1 ? 2 : 3)
        var text = String(format: "%.\(digits)f", dollars)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return "$" + text
    }

    static func isFree(input: Double?, output: Double?) -> Bool {
        guard let input, let output else { return false }
        return input == 0 && output == 0
    }

    static func isNew(releasedAt: Date?, now: Date = Date()) -> Bool {
        guard let releasedAt else { return false }
        let age = now.timeIntervalSince(releasedAt)
        return age >= -86_400 && age < newBadgeDays
    }

    static func addedLabel(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let day = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: day, to: today).day ?? 0
        if days <= 0 { return "أُضيف اليوم" }
        if days == 1 { return "أُضيف أمس" }
        if days <= 30 { return "أُضيف قبل \(days) أيام" }
        let components = calendar.dateComponents([.day, .month, .year], from: date)
        let month = arabicMonths[max(0, min(11, (components.month ?? 1) - 1))]
        let currentYear = calendar.component(.year, from: now)
        let prefix = "أُضيف \(components.day ?? 0) \(month)"
        if let year = components.year, year != currentYear { return "\(prefix) \(year)" }
        return prefix
    }

    /// OpenRouter: الأحدث إضافة أولًا، وبدون تاريخ في الآخر، والمحلي آخر القائمة الموحدة.
    static func sortedNewestFirst(_ items: [ModelPickerItem]) -> [ModelPickerItem] {
        items.enumerated().sorted { lhs, rhs in
            let left = lhs.element
            let right = rhs.element
            switch (left.releasedAt, right.releasedAt) {
            case let (ld?, rd?):
                if ld != rd { return ld > rd }
            case (.some, .none):
                return true
            case (.none, .some):
                return false
            case (.none, .none):
                break
            }
            if left.isLocal != right.isLocal { return !left.isLocal }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    static func normalizedQuery(_ raw: String) -> String {
        let folded = raw.lowercased().unicodeScalars.compactMap { scalar -> Character? in
            let value = scalar.value
            if (0x064B...0x065F).contains(value) || value == 0x0670 || value == 0x0640 { return nil }
            switch scalar {
            case "أ", "إ", "آ": return "ا"
            case "ى": return "ي"
            case "ة": return "ه"
            case "ؤ": return "و"
            case "ئ": return "ي"
            default: return Character(scalar)
            }
        }
        return String(folded).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func filterOptions(for items: [ModelPickerItem]) -> [ModelPickerFilterOption] {
        var options = [ModelPickerFilterOption(id: "all", title: "الكل", count: items.count, filter: .all)]
        let localCount = items.filter(\.isLocal).count
        if localCount > 0 {
            options.append(ModelPickerFilterOption(id: "local", title: "المحلي", count: localCount, filter: .local))
        }
        var providerIDs: [String] = []
        var providerNames: [String: String] = [:]
        var counts: [String: Int] = [:]
        for item in items where !item.isLocal {
            if counts[item.providerID] == nil { providerIDs.append(item.providerID) }
            providerNames[item.providerID] = item.providerName
            counts[item.providerID, default: 0] += 1
        }
        providerIDs.sort {
            (providerNames[$0] ?? $0).localizedCaseInsensitiveCompare(providerNames[$1] ?? $1) == .orderedAscending
        }
        for id in providerIDs {
            options.append(ModelPickerFilterOption(
                id: "provider:\(id)",
                title: providerNames[id] ?? id,
                count: counts[id] ?? 0,
                filter: .provider(id)
            ))
        }
        return options
    }

    static func filteredGroups(items: [ModelPickerItem], query: String, filter: ModelPickerFilter) -> [ModelPickerGroup] {
        let needle = normalizedQuery(query)
        let filtered = items.filter { item in
            let passesFilter: Bool
            switch filter {
            case .all: passesFilter = true
            case .local: passesFilter = item.isLocal
            case .provider(let id): passesFilter = item.providerID == id
            }
            guard passesFilter else { return false }
            guard !needle.isEmpty else { return true }
            let haystackParts = [item.title, item.modelID, item.providerID, item.providerName, item.isLocal ? "محلي" : ""]
            let haystack = normalizedQuery(haystackParts.joined(separator: " "))
            let tokens = needle.split(separator: " ").map(String.init)
            return tokens.allSatisfy { haystack.contains($0) }
        }
        guard !filtered.isEmpty else { return [] }
        let sorted = sortedNewestFirst(filtered)
        let group: ModelPickerGroup
        switch filter {
        case .all:
            group = ModelPickerGroup(id: "all", title: "الأحدث أولًا", items: sorted)
        case .local:
            let provider = sorted.first(where: \.isLocal)?.providerName ?? "Splash"
            group = ModelPickerGroup(id: "local", title: "المحلي · \(provider)", items: sorted)
        case .provider(let id):
            let provider = sorted.first?.providerName ?? id
            group = ModelPickerGroup(id: id, title: provider, items: sorted)
        }
        return [group]
    }

    static func containsArabic(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) }
    }

    static func selectedItem(in items: [ModelPickerItem], key: String?) -> ModelPickerItem? {
        guard let key else { return nil }
        return items.first(where: { $0.key == key })
    }
}
