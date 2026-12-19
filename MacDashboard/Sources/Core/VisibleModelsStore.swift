import Foundation

struct VisibleModelInfo: Identifiable, Equatable, Hashable, Sendable {
    let providerID: String
    let modelID: String
    let name: String
    let context: Int?
    let isLocal: Bool

    var key: String { "\(providerID)|\(modelID)" }
    var id: String { key }
    var providerName: String { VisibleModelsStore.providerDisplayName(providerID) }
    var groupID: String { isLocal ? "local" : providerID }
    var groupTitle: String { isLocal ? "المحلي · \(providerName)" : providerName }

    var subtitle: String {
        var parts: [String] = []
        let provider = "\u{2066}\(providerName)\u{2069}"
        if isLocal {
            parts.append("محلي")
            parts.append(provider)
        } else {
            parts.append(provider)
        }
        if let label = VisibleModelsStore.isolatedContextLabel(context) { parts.append(label) }
        return parts.joined(separator: " · ")
    }
}

enum VisibleModelsFileState: Equatable, Sendable {
    case missing
    case valid(keys: Set<String>, known: Set<String>?)
    case corrupt
}

struct VisibleModelsCatalog: Equatable, Sendable {
    let models: [VisibleModelInfo]
    let failedProjectCount: Int
}

enum VisibleModelsStoreError: LocalizedError, Equatable {
    case unreadableConfig
    case noConfigDirectory
    case unauthorized
    case unreachable
    case noProjects
    case noModels

    var errorDescription: String? {
        switch self {
        case .unreadableConfig: return "تعذّر قراءة إعدادات خدمة الماك."
        case .noConfigDirectory: return "تعذّر تحديد مجلد إعدادات خدمة الماك."
        case .unauthorized: return "كلمة سر خدمة الماك غير مطابقة."
        case .unreachable: return "خدمة الماك غير متاحة. شغّلها ثم أعد المحاولة."
        case .noProjects: return "لا توجد مشاريع على خدمة الماك."
        case .noModels: return "لم ترجع خدمة الماك أي موديلات."
        }
    }
}

private struct ServiceProjectInfo: Decodable, Equatable, Sendable {
    let id: String
    let canonical: String
    let name: String?
}

private struct ServiceModelLimit: Decodable, Equatable, Sendable {
    let context: Int?
}

private struct ServiceModelInfo: Decodable, Equatable, Sendable {
    let id: String
    let providerID: String
    let name: String?
    let limit: ServiceModelLimit?
}

private struct ServiceModelsWrapper: Decodable {
    let data: [ServiceModelInfo]
}

enum VisibleModelsStore {
    static let fileName = "visible-models.json"
    static let schemaVersion = 1
    static let localProviderID = "splash"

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

    /// النص المعروض في الواجهة مع عزل الرقم ووحدته بالاتجاه حتى لا ينفصل الحرف عن الرقم في السياق العربي.
    static func isolatedContextLabel(_ context: Int?) -> String? {
        guard let label = contextLabel(context) else { return nil }
        guard let split = label.lastIndex(of: " ") else { return label }
        let word = label[..<split]
        let value = label[label.index(after: split)...]
        return "\(word) \u{2066}\(value)\u{2069}"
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

    static func matches(query: String, model: VisibleModelInfo) -> Bool {
        let needle = normalizedQuery(query)
        guard !needle.isEmpty else { return true }
        let haystack = normalizedQuery([model.name, model.modelID, model.providerID, model.providerName, model.isLocal ? "محلي" : ""].joined(separator: " "))
        let tokens = needle.split(separator: " ").map(String.init)
        return tokens.allSatisfy { haystack.contains($0) }
    }

    static func fileURL(configDirectory: String) -> URL {
        URL(fileURLWithPath: configDirectory).appendingPathComponent(fileName)
    }

    static func readFileState(configDirectory: String, fileManager: FileManager = .default) -> VisibleModelsFileState {
        let url = fileURL(configDirectory: configDirectory)
        guard fileManager.fileExists(atPath: url.path) else { return .missing }
        guard let data = fileManager.contents(atPath: url.path) else { return .corrupt }
        return parseFileState(data)
    }

    private static func parseKeys(_ raw: [Any]) -> Set<String> {
        var keys = Set<String>()
        for item in raw {
            guard let value = item as? String else { continue }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.contains("|") else { continue }
            keys.insert(trimmed)
        }
        return keys
    }

    static func parseFileState(_ data: Data) -> VisibleModelsFileState {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = object["version"] as? Int, version == schemaVersion,
              let rawModels = object["models"] as? [Any] else {
            return .corrupt
        }
        let keys: Set<String>
        if rawModels.isEmpty {
            keys = []
        } else {
            keys = parseKeys(rawModels)
            if keys.isEmpty { return .corrupt }
        }
        var known: Set<String>?
        if let rawKnown = object["known"] as? [Any] {
            let parsed = parseKeys(rawKnown)
            if !parsed.isEmpty { known = parsed }
        }
        return .valid(keys: keys, known: known)
    }

    static func allowlist(for state: VisibleModelsFileState) -> Set<String>? {
        switch state {
        case .missing, .corrupt: return nil
        case .valid(let keys, _): return keys
        }
    }

    /// المحدد عند فتح لوحة الموديلات: المفاتيح المحفوظة + أي موديل جديد لم يكن موجودًا وقت آخر حفظ.
    static func resolvedSelection(for state: VisibleModelsFileState, catalogKeys: Set<String>) -> Set<String> {
        switch state {
        case .missing, .corrupt:
            return catalogKeys
        case .valid(let keys, let known):
            var result = keys.intersection(catalogKeys)
            if let known { result.formUnion(catalogKeys.subtracting(known)) }
            return result
        }
    }

    static func saveAllowlist(keys: Set<String>, known: Set<String>? = nil, configDirectory: String, fileManager: FileManager = .default) throws {
        let directoryURL = URL(fileURLWithPath: configDirectory)
        if !fileManager.fileExists(atPath: directoryURL.path) {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        }
        var object: [String: Any] = ["version": schemaVersion, "models": keys.sorted()]
        if let known { object["known"] = known.sorted() }
        var data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        data.append(0x0A)
        let url = fileURL(configDirectory: configDirectory)
        try data.write(to: url, options: [.atomic])
        try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    static func homeDirectory(from canonical: String) -> String? {
        let parts = URL(fileURLWithPath: canonical).pathComponents
        guard parts.count >= 3, parts[1] == "Users" else { return nil }
        return "/Users/" + parts[2]
    }

    private static func configDirectory(from projects: [ServiceProjectInfo]) -> String? {
        guard let home = projects.compactMap({ homeDirectory(from: $0.canonical) }).first else { return nil }
        return home + "/.config/" + ServiceTool.directoryName
    }

    static func fetchCatalog(session: URLSession = .shared, configPath: String = ServiceTool.configPath) async throws -> (catalog: VisibleModelsCatalog, configDirectory: String) {
        let config: ServiceConfig
        do {
            config = try ServiceConfigReader.read(fromFile: configPath)
        } catch {
            throw VisibleModelsStoreError.unreadableConfig
        }
        guard let baseURL = URL(string: "http://127.0.0.1:\(config.port)") else {
            throw VisibleModelsStoreError.unreachable
        }
        let projects: [ServiceProjectInfo]
        do {
            let data = try await getData(baseURL: baseURL, password: config.password, path: "/api/project", session: session)
            if let array = try? JSONDecoder().decode([ServiceProjectInfo].self, from: data) {
                projects = array
            } else {
                struct Wrapper: Decodable { let data: [ServiceProjectInfo] }
                projects = try JSONDecoder().decode(Wrapper.self, from: data).data
            }
        } catch let e as VisibleModelsStoreError {
            throw e
        } catch {
            throw VisibleModelsStoreError.unreachable
        }
        guard !projects.isEmpty else { throw VisibleModelsStoreError.noProjects }
        guard let configDirectory = configDirectory(from: projects) else {
            throw VisibleModelsStoreError.noConfigDirectory
        }

        var collected: [String: VisibleModelInfo] = [:]
        var failedProjects = 0
        for project in projects {
            do {
                let data = try await getData(
                    baseURL: baseURL,
                    password: config.password,
                    path: "/api/model",
                    query: [URLQueryItem(name: "location[directory]", value: project.canonical)],
                    session: session
                )
                let decoded: [ServiceModelInfo]
                if let wrapper = try? JSONDecoder().decode(ServiceModelsWrapper.self, from: data) {
                    decoded = wrapper.data
                } else if let array = try? JSONDecoder().decode([ServiceModelInfo].self, from: data) {
                    decoded = array
                } else {
                    failedProjects += 1
                    continue
                }
                for model in decoded {
                    let item = VisibleModelInfo(
                        providerID: model.providerID,
                        modelID: model.id,
                        name: model.name?.nilIfEmptyForVisibility ?? model.id,
                        context: model.limit?.context,
                        isLocal: model.providerID.lowercased() == localProviderID
                    )
                    if collected[item.key] == nil { collected[item.key] = item }
                }
            } catch let e as VisibleModelsStoreError {
                if case .unauthorized = e { throw e }
                failedProjects += 1
            } catch {
                failedProjects += 1
            }
        }
        let sorted = collected.values.sorted { a, b in
            if a.isLocal != b.isLocal { return a.isLocal }
            if a.providerName != b.providerName {
                return a.providerName.localizedCaseInsensitiveCompare(b.providerName) == .orderedAscending
            }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
        if sorted.isEmpty {
            if failedProjects == projects.count { throw VisibleModelsStoreError.unreachable }
            throw VisibleModelsStoreError.noModels
        }
        return (VisibleModelsCatalog(models: sorted, failedProjectCount: failedProjects), configDirectory)
    }

    private static func getData(
        baseURL: URL,
        password: String,
        path: String,
        query: [URLQueryItem] = [],
        session: URLSession
    ) async throws -> Data {
        let cleanPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        var components = URLComponents(url: baseURL.appendingPathComponent(cleanPath), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw VisibleModelsStoreError.unreachable }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        let auth = Data("\(ServiceTool.directoryName):\(password)".utf8).base64EncodedString()
        request.setValue("Basic \(auth)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw VisibleModelsStoreError.unreachable }
            switch http.statusCode {
            case 200..<300: return data
            case 401: throw VisibleModelsStoreError.unauthorized
            default: throw VisibleModelsStoreError.unreachable
            }
        } catch let e as VisibleModelsStoreError {
            throw e
        } catch {
            throw VisibleModelsStoreError.unreachable
        }
    }
}

private extension String {
    var nilIfEmptyForVisibility: String? { isEmpty ? nil : self }
}
