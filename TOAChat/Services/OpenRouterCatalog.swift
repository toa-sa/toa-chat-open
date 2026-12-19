import Foundation

/// معلومات مختصرة عن موديل من كتالوج OpenRouter العام، تُستخدم لعرض الحجم وتاريخ الإضافة والسعر عند نقص بيانات المزوّد.
struct OpenRouterModelMeta: Codable, Equatable, Sendable {
    let inputPerMillion: Double?
    let outputPerMillion: Double?
    let contextTokens: Int?
    let releasedAt: Date?
    let sizeBillions: Double?
}

/// يقرأ حجم الموديل (عدد المعاملات) من وصف الموديل أو اسمه أو معرّفه، ولا يخترع قيمة عند الشك.
enum ModelSizeParser {
    static func sizeBillions(description: String?, name: String?, id: String) -> Double? {
        if let description, let value = totalParameters(in: description) { return value }
        if let name, let value = totalParameters(in: name) { return value }
        if let value = totalParameters(in: id) { return value }
        if let name, let value = slugParameters(in: name) { return value }
        return slugParameters(in: id)
    }

    /// Total parameters in billions. Mirrors the parser in TOA Models (never invents a value).
    static func totalParameters(in text: String) -> Double? {
        let unit = "(?:([BT])\\b|(billion|trillion)\\b)"
        let num = "(\\d{1,4}(?:\\.\\d{1,2})?)"
        let explicitTotal = [
            "(?:out of|total of)(?: a total of)?\\s*" + num + "\\s*" + unit,
            num + "\\s*" + unit + "\\s*total\\b"
        ]
        let plainCount = [
            "over\\s*" + num + "\\s*" + unit + "\\s*parameters?\\b",
            num + "\\s*" + unit + "[- ]parameters?\\b"
        ]
        let activeNearby = try? NSRegularExpression(
            pattern: "(?:activ\\w*|active|forward pass|per token)", options: .caseInsensitive)
        for pattern in explicitTotal {
            if let value = firstSize(in: text, pattern: pattern) { return value }
        }
        for pattern in plainCount {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            for match in regex.matches(in: text, range: range) {
                let start = max(0, match.range.location - 40)
                let before = NSRange(location: start, length: match.range.location - start)
                if activeNearby?.firstMatch(in: text, range: before) != nil { continue }
                let afterLength = min(30, range.length - match.range.upperBound)
                if afterLength > 0 {
                    let after = NSRange(location: match.range.upperBound, length: afterLength)
                    if activeNearby?.firstMatch(in: text, range: after) != nil { continue }
                }
                if let value = size(in: text, match: match) { return value }
            }
        }
        return nil
    }

    private static func firstSize(in text: String, pattern: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        return size(in: text, match: match)
    }

    private static func size(in text: String, match: NSTextCheckingResult) -> Double? {
        guard let valueRange = Range(match.range(at: 1), in: text),
              let value = Double(text[valueRange]) else { return nil }
        var isTrillion = false
        for group in 2...3 {
            guard let unitRange = Range(match.range(at: group), in: text) else { continue }
            let letter = text[unitRange].lowercased()
            isTrillion = letter == "t" || letter == "trillion"
        }
        return value * (isTrillion ? 1000 : 1)
    }

    /// The size in the model's own slug: «…-501b-a23b» is 501 total, «…-24b» is 24, «8x22b» is 176.
    static func slugParameters(in text: String) -> Double? {
        let slug = text.split(separator: "/").last.map(String.init) ?? text
        if let mix = try? NSRegularExpression(pattern: "(\\d{1,3})x(\\d{1,4}(?:\\.\\d)?)b(?![a-z])",
                                              options: .caseInsensitive) {
            let range = NSRange(slug.startIndex..., in: slug)
            if let match = mix.firstMatch(in: slug, range: range),
               let expertsRange = Range(match.range(at: 1), in: slug), let experts = Double(slug[expertsRange]),
               let sizeRange = Range(match.range(at: 2), in: slug), let size = Double(slug[sizeRange]) {
                return experts * size
            }
        }
        guard let regex = try? NSRegularExpression(pattern: "(\\d{1,4}(?:\\.\\d{1,2})?)([bt])(?![a-z])",
                                                   options: .caseInsensitive) else { return nil }
        let range = NSRange(slug.startIndex..., in: slug)
        var best: Double?
        for match in regex.matches(in: slug, range: range) {
            guard let valueRange = Range(match.range(at: 1), in: slug), let value = Double(slug[valueRange]),
                  let unitRange = Range(match.range(at: 2), in: slug) else { continue }
            let billions = slug[unitRange].lowercased() == "t" ? value * 1000 : value
            best = max(best ?? 0, billions)
        }
        return best
    }
}

/// كتالوج OpenRouter العام (بدون مفتاح): يجيب أوصاف الموديلات وأحجامها وأسعارها، ويُخزَّن مؤقتًا.
enum OpenRouterCatalog {
    static let endpoint = URL(string: "https://openrouter.ai/api/v1/models")!
    static let cacheKey = "toachat.openRouterCatalog.v1"
    static let maxAge: TimeInterval = 12 * 60 * 60

    private struct CachedPayload: Codable {
        let fetchedAt: Date
        let models: [String: OpenRouterModelMeta]
    }

    static func cached(defaults: UserDefaults = .standard) -> [String: OpenRouterModelMeta]? {
        guard let data = defaults.data(forKey: cacheKey),
              let payload = try? JSONDecoder().decode(CachedPayload.self, from: data) else { return nil }
        return payload.models
    }

    static func loadIfNeeded(
        defaults: UserDefaults = .standard,
        session: URLSession = .shared
    ) async -> [String: OpenRouterModelMeta] {
        if let data = defaults.data(forKey: cacheKey),
           let payload = try? JSONDecoder().decode(CachedPayload.self, from: data),
           Date().timeIntervalSince(payload.fetchedAt) < maxAge {
            return payload.models
        }
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let models = parse(data: data) else {
                return cached(defaults: defaults) ?? [:]
            }
            let payload = CachedPayload(fetchedAt: Date(), models: models)
            if let encoded = try? JSONEncoder().encode(payload) {
                defaults.set(encoded, forKey: cacheKey)
            }
            return models
        } catch {
            return cached(defaults: defaults) ?? [:]
        }
    }

    static func parse(data: Data) -> [String: OpenRouterModelMeta]? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = object["data"] as? [[String: Any]] else { return nil }
        var result: [String: OpenRouterModelMeta] = [:]
        for model in models {
            guard let id = model["id"] as? String, !id.isEmpty else { continue }
            let pricing = model["pricing"] as? [String: Any]
            let inputRaw = number(pricing?["prompt"])
            let outputRaw = number(pricing?["completion"])
            let input = inputRaw.flatMap { $0 >= 0 ? $0 * 1_000_000 : nil }
            let output = outputRaw.flatMap { $0 >= 0 ? $0 * 1_000_000 : nil }
            let created = number(model["created"]).flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil }
            let context = int(model["context_length"])
            let description = model["description"] as? String
            let name = model["name"] as? String
            let meta = OpenRouterModelMeta(
                inputPerMillion: input,
                outputPerMillion: output,
                contextTokens: context,
                releasedAt: created,
                sizeBillions: ModelSizeParser.sizeBillions(description: description, name: name, id: id)
            )
            result[id.lowercased()] = meta
        }
        return result.isEmpty ? nil : result
    }

    /// يطابق معرّف الموديل مع الكتالوج، ولو كان alias أو نسخة فرعية (free/tee/batch).
    static func lookup(_ modelID: String, in models: [String: OpenRouterModelMeta]) -> OpenRouterModelMeta? {
        let raw = modelID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !raw.isEmpty else { return nil }
        var candidates = [raw]
        if raw.hasPrefix("~") { candidates.append(String(raw.dropFirst())) }
        if let colon = raw.lastIndex(of: ":") {
            let base = String(raw[..<colon])
            candidates.append(base)
            if base.hasPrefix("~") { candidates.append(String(base.dropFirst())) }
        }
        for candidate in candidates {
            if let meta = models[candidate] { return meta }
        }
        return nil
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string) }
        return nil
    }

    private static func int(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        if let string = value as? String { return Int(string) }
        return nil
    }
}
