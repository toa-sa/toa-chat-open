import Foundation

enum AgentClientError: LocalizedError, Equatable {
    case invalidURL, unauthorized, incompatibleVersion(String), notFound, conflict(String), server(Int), network, decoding, unsupportedFeature(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "عنوان خدمة الماك غير صالح. استخدم HTTPS أو عنوانًا محليًا."
        case .unauthorized: return "كلمة سر الخدمة غير صحيحة. راجع الإعدادات."
        case .incompatibleVersion(let v): return "إصدار خدمة الماك (\(v)) غير متوافق مع هذه النسخة. المطلوب 2.5.1."
        case .notFound: return "الجلسة أو المشروع غير موجود على الماك."
        case .conflict(let message): return message
        case .server(let code): return "خطأ من خدمة الماك (\(code)). أعد المحاولة."
        case .network: return "الجهاز غير متصل — تأكد أن الماك صاحي ومتصل بالإنترنت."
        case .decoding: return "رد غير متوقع من خدمة الماك."
        case .unsupportedFeature(let message): return message
        }
    }
}

protocol AgentServerClientProtocol: Sendable {
    func serverInfo() async throws -> AgentServerInfo
    func projects() async throws -> [AgentProject]
    func syncedProjects() async throws -> [AgentProject]
    func legacyVisibleProjectIDs() async throws -> [String]?
    func visibleModelRules() async throws -> ModelVisibilityRules?
    func deleteSession(sessionID: String) async throws
    func sessions(limit: Int, cursor: String?, project: String?) async throws -> (items: [AgentSessionSummary], next: String?)
    func messages(sessionID: String, limit: Int) async throws -> [AgentMessage]
    func allMessages(sessionID: String) async throws -> [AgentMessage]
    func readFile(relativePath: String, directory: String) async throws -> Data
    func createSession(directory: String) async throws -> AgentSessionSummary
    func sendPrompt(sessionID: String, text: String) async throws
    func sendPrompt(sessionID: String, text: String, files: [AgentPromptFile]) async throws
    func interrupt(sessionID: String) async throws
    func permissions(sessionID: String) async throws -> [AgentPermissionRequest]
    func replyPermission(sessionID: String, requestID: String, decision: String) async throws
    func forms(sessionID: String) async throws -> [AgentFormInfo]
    func replyForm(sessionID: String, formID: String, answer: [String: AgentFormValue]) async throws
    func cancelForm(sessionID: String, formID: String) async throws
    func models(directory: String) async throws -> [AgentModelInfo]
    func defaultModel(directory: String) async throws -> AgentModelInfo?
    func agents(directory: String) async throws -> [AgentAgentInfo]
    func switchModel(sessionID: String, model: AgentModelRef) async throws
    func importSession(_ payload: AgentImportPayload) async throws -> AgentSessionSummary
    func events() -> AsyncThrowingStream<AgentStreamEvent, Error>
}

extension AgentServerClientProtocol {
    func sendPrompt(sessionID: String, text: String, files: [AgentPromptFile]) async throws {
        try await sendPrompt(sessionID: sessionID, text: text)
    }
    func syncedProjects() async throws -> [AgentProject] { try await projects() }
    func legacyVisibleProjectIDs() async throws -> [String]? { nil }
    func visibleModelRules() async throws -> ModelVisibilityRules? { nil }
    func deleteSession(sessionID: String) async throws {}
    func allMessages(sessionID: String) async throws -> [AgentMessage] {
        try await messages(sessionID: sessionID, limit: 200)
    }
    func readFile(relativePath: String, directory: String) async throws -> Data {
        throw AgentClientError.unsupportedFeature("فتح الملفات غير مدعوم في إصدار خدمة الماك الحالي.")
    }
}

struct AgentServerClient: AgentServerClientProtocol {
    static let supportedVersion = "2.5.1"
    private static func homeDirectory(from canonical: String) -> String? {
        let parts = URL(fileURLWithPath: canonical).pathComponents
        guard parts.count >= 3, parts[1] == "Users" else { return nil }
        return "/Users/" + parts[2]
    }

    static func isCompatibleVersion(_ version: String) -> Bool {
        let parts = version.split(separator: ".").compactMap { Int($0) }
        guard parts.count >= 2, parts[0] == 2 else { return false }
        let minor = parts[1]
        let patch = parts.count > 2 ? parts[2] : 0
        return minor > 5 || (minor == 5 && patch >= 1)
    }
    static let protocolUsername: String = {
        let encoded = "b3BlbmNvZGU="
        return String(data: Data(base64Encoded: encoded) ?? Data(), encoding: .utf8) ?? ""
    }()
    let baseURL: URL
    let password: String
    let session: URLSession

    init(baseURL: URL, password: String, session: URLSession = .shared) throws {
        guard Self.isAllowedServerURL(baseURL) else { throw AgentClientError.invalidURL }
        self.baseURL = baseURL; self.password = password; self.session = session
    }

    static func isAllowedServerURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), url.host != nil else { return false }
        if scheme == "https" { return true }
        if scheme == "http" { return LocalAddressRules.isLocalServerURL(url) }
        return false
    }

    static func makeRequest(baseURL: URL, password: String, method: String, path: String, query: [URLQueryItem] = [], body: Any? = nil) throws -> URLRequest {
        var components = URLComponents(url: baseURL.appendingPathComponent(path.hasPrefix("/") ? String(path.dropFirst()) : path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw AgentClientError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 60
        let auth = Data("\(protocolUsername):\(password)".utf8).base64EncodedString()
        request.setValue("Basic \(auth)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let data = body as? Data { request.httpBody = data }
            else { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        }
        return request
    }

    private func request(method: String, path: String, query: [URLQueryItem] = [], body: Any? = nil, timeout: TimeInterval? = nil) async throws -> Data {
        var req = try Self.makeRequest(baseURL: baseURL, password: password, method: method, path: path, query: query, body: body)
        if let timeout { req.timeoutInterval = timeout }
        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse else { throw AgentClientError.network }
            switch http.statusCode {
            case 200..<300: return data
            case 401: throw AgentClientError.unauthorized
            case 404: throw AgentClientError.notFound
            case 409:
                let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["message"] as? String ?? "تعارض من خدمة الماك."
                throw AgentClientError.conflict(UserFacingError.friendly(message))
            default:
                if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let message = obj["message"] as? String, !message.isEmpty {
                    throw AgentClientError.conflict("خطأ من خدمة الماك (\(http.statusCode)): \(UserFacingError.friendly(message))")
                }
                throw AgentClientError.server(http.statusCode)
            }
        } catch let e as AgentClientError { throw e }
        catch is CancellationError { throw CancellationError() }
        catch let e as URLError where e.code == .cancelled { throw CancellationError() }
        catch { throw AgentClientError.network }
    }

    private static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) } catch { throw AgentClientError.decoding }
    }

    func serverInfo() async throws -> AgentServerInfo {
        let data = try await request(method: "GET", path: "/api/info", timeout: 8)
        let info = try Self.decode(AgentServerInfo.self, from: data)
        guard Self.isCompatibleVersion(info.version) else { throw AgentClientError.incompatibleVersion(info.version) }
        return info
    }

    func projects() async throws -> [AgentProject] {
        let data = try await request(method: "GET", path: "/api/project")
        if let arr = try? JSONDecoder().decode([AgentProject].self, from: data) { return arr }
        struct Wrapper: Decodable { let data: [AgentProject] }
        return try Self.decode(Wrapper.self, from: data).data
    }

    func legacyVisibleProjectIDs() async throws -> [String]? {
        let all = try await projects()
        guard let home = all.compactMap({ Self.homeDirectory(from: $0.canonical) }).first else { return nil }
        let configDirectory = home + "/.config/" + Self.protocolUsername
        guard let data = try? await request(
            method: "GET",
            path: "/api/fs/read/visible-projects.json",
            query: [URLQueryItem(name: "location[directory]", value: configDirectory)]
        ) else { return nil }
        return ProjectCatalog.legacyFileIDs(from: data)
    }

    func visibleModelRules() async throws -> ModelVisibilityRules? {
        let projects = try await projects()
        guard let home = projects.compactMap({ Self.homeDirectory(from: $0.canonical) }).first else { return nil }
        let configDirectory = home + "/.config/" + Self.protocolUsername
        do {
            let data = try await request(
                method: "GET",
                path: "/api/fs/read/visible-models.json",
                query: [URLQueryItem(name: "location[directory]", value: configDirectory)]
            )
            return ModelVisibility.parse(data)
        } catch AgentClientError.notFound {
            return nil
        }
    }

    func syncedProjects() async throws -> [AgentProject] {
        let all = try await projects()
        if let home = all.compactMap({ Self.homeDirectory(from: $0.canonical) }).first {
            let configDirectory = home + "/.config/" + Self.protocolUsername
            if let data = try? await request(
                method: "GET",
                path: "/api/fs/read/visible-projects.json",
                query: [URLQueryItem(name: "location[directory]", value: configDirectory)]
            ), let legacy = ProjectCatalog.legacyFileIDs(from: data) {
                return ProjectCatalog.visibleProjects(all: all, legacyIDs: legacy)
            }
        }
        return ProjectCatalog.visibleProjects(all: all, legacyIDs: nil)
    }

    func sessions(limit: Int, cursor: String?, project: String?) async throws -> (items: [AgentSessionSummary], next: String?) {
        var q = [URLQueryItem(name: "limit", value: String(limit)), URLQueryItem(name: "order", value: "desc")]
        if let cursor { q.append(URLQueryItem(name: "cursor", value: cursor)) }
        if let project { q.append(URLQueryItem(name: "project", value: project)) }
        struct Cursor: Decodable { let next: String? }
        struct Wrapper: Decodable { let data: [AgentSessionSummary]; let cursor: Cursor? }
        let wrapper = try Self.decode(Wrapper.self, from: try await request(method: "GET", path: "/api/session", query: q))
        return (wrapper.data, wrapper.cursor?.next)
    }

    func messages(sessionID: String, limit: Int) async throws -> [AgentMessage] {
        struct Wrapper: Decodable { let data: [RawMessage] }
        let data = try await request(method: "GET", path: "/api/session/\(sessionID)/message", query: [URLQueryItem(name: "limit", value: String(limit))])
        let raw = try Self.decode(Wrapper.self, from: data).data
        return raw.map { $0.toModel() }.sorted { $0.createdAt < $1.createdAt }
    }

    func allMessages(sessionID: String) async throws -> [AgentMessage] {
        struct Cursor: Decodable { let next: String? }
        struct Wrapper: Decodable { let data: [RawMessage]; let cursor: Cursor? }
        var all: [AgentMessage] = []
        var seen = Set<String>()
        var cursor: String?
        var seenCursors = Set<String>()
        repeat {
            var query = [URLQueryItem(name: "limit", value: "200")]
            if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
            let data = try await request(method: "GET", path: "/api/session/\(sessionID)/message", query: query)
            let wrapper = try Self.decode(Wrapper.self, from: data)
            for raw in wrapper.data {
                let message = raw.toModel()
                if seen.insert(message.id).inserted { all.append(message) }
            }
            var next = wrapper.cursor?.next
            if let value = next, value.isEmpty || !seenCursors.insert(value).inserted { next = nil }
            cursor = next
        } while cursor != nil
        return all.sorted { $0.createdAt < $1.createdAt }
    }

    func deleteSession(sessionID: String) async throws {
        _ = try await request(method: "DELETE", path: "/api/session/\(sessionID)")
    }

    func readFile(relativePath: String, directory: String) async throws -> Data {
        let clean = relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !clean.isEmpty, !clean.split(separator: "/").contains("..") else { throw AgentClientError.notFound }
        var req = try Self.makeRequest(
            baseURL: baseURL,
            password: password,
            method: "GET",
            path: "/api/fs/read/\(clean)",
            query: [URLQueryItem(name: "location[directory]", value: directory)]
        )
        req.setValue("*/*", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 120
        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse else { throw AgentClientError.network }
            switch http.statusCode {
            case 200..<300: return data
            case 401: throw AgentClientError.unauthorized
            case 404: throw AgentClientError.notFound
            default: throw AgentClientError.server(http.statusCode)
            }
        } catch let e as AgentClientError { throw e }
        catch is CancellationError { throw CancellationError() }
        catch let e as URLError where e.code == .cancelled { throw CancellationError() }
        catch { throw AgentClientError.network }
    }

    func createSession(directory: String) async throws -> AgentSessionSummary {
        struct Wrapper: Decodable { let data: AgentSessionSummary }
        let data = try await request(method: "POST", path: "/api/session", body: ["location": ["directory": directory]])
        return try Self.decode(Wrapper.self, from: data).data
    }

    func sendPrompt(sessionID: String, text: String) async throws {
        try await sendPrompt(sessionID: sessionID, text: text, files: [])
    }

    func sendPrompt(sessionID: String, text: String, files: [AgentPromptFile]) async throws {
        var body: [String: Any] = ["id": "msg_" + UUID().uuidString.lowercased(), "text": text]
        if !files.isEmpty {
            body["files"] = files.map { file -> [String: Any] in
                var out: [String: Any] = ["uri": file.uri]
                if let name = file.name { out["name"] = name }
                return out
            }
        }
        _ = try await request(method: "POST", path: "/api/session/\(sessionID)/prompt", body: body)
    }

    func interrupt(sessionID: String) async throws {
        _ = try await request(method: "POST", path: "/api/session/\(sessionID)/interrupt")
    }

    func permissions(sessionID: String) async throws -> [AgentPermissionRequest] {
        struct Wrapper: Decodable { let data: [AgentPermissionRequest] }
        let data = try await request(method: "GET", path: "/api/session/\(sessionID)/permission")
        return try Self.decode(Wrapper.self, from: data).data
    }

    func replyPermission(sessionID: String, requestID: String, decision: String) async throws {
        guard decision == "once" || decision == "reject" else { return }
        _ = try await request(method: "POST", path: "/api/session/\(sessionID)/permission/\(requestID)/reply", body: ["decision": decision])
    }

    func forms(sessionID: String) async throws -> [AgentFormInfo] {
        struct Wrapper: Decodable { let data: [AgentFormInfo] }
        let data = try await request(method: "GET", path: "/api/session/\(sessionID)/form")
        return try Self.decode(Wrapper.self, from: data).data
    }

    func replyForm(sessionID: String, formID: String, answer: [String: AgentFormValue]) async throws {
        let body = try JSONEncoder().encode(["answer": answer])
        _ = try await request(method: "POST", path: "/api/session/\(sessionID)/form/\(formID)/reply", body: body)
    }

    func cancelForm(sessionID: String, formID: String) async throws {
        _ = try await request(method: "DELETE", path: "/api/session/\(sessionID)/form/\(formID)")
    }

    func models(directory: String) async throws -> [AgentModelInfo] {
        struct Wrapper: Decodable { let data: [AgentModelInfo] }
        let data = try await request(method: "GET", path: "/api/model", query: [URLQueryItem(name: "location[directory]", value: directory)])
        return try Self.decode(Wrapper.self, from: data).data
    }

    func defaultModel(directory: String) async throws -> AgentModelInfo? {
        struct Wrapper: Decodable { let data: AgentModelInfo? }
        let data = try await request(method: "GET", path: "/api/model/default", query: [URLQueryItem(name: "location[directory]", value: directory)])
        return try Self.decode(Wrapper.self, from: data).data
    }

    func agents(directory: String) async throws -> [AgentAgentInfo] {
        struct Wrapper: Decodable { let data: [AgentAgentInfo] }
        let data = try await request(method: "GET", path: "/api/agent", query: [URLQueryItem(name: "location[directory]", value: directory)])
        return try Self.decode(Wrapper.self, from: data).data
    }

    func switchModel(sessionID: String, model: AgentModelRef) async throws {
        var ref: [String: Any] = ["providerID": model.providerID, "id": model.id]
        if let v = model.variant { ref["variant"] = v }
        _ = try await request(method: "POST", path: "/api/session/\(sessionID)/model", body: ["model": ref])
    }

    func importSession(_ payload: AgentImportPayload) async throws -> AgentSessionSummary {
        struct Wrapper: Decodable { let data: AgentSessionSummary }
        let body = try JSONEncoder().encode(payload)
        do {
            let data = try await request(method: "POST", path: "/api/experimental/session/import", body: body)
            return try Self.decode(Wrapper.self, from: data).data
        } catch AgentClientError.notFound {
            throw AgentClientError.unsupportedFeature("نقل المحادثات غير مدعوم في إصدار خدمة الماك الحالي. حدّث الخدمة ثم أعد المحاولة.")
        }
    }

    func events() -> AsyncThrowingStream<AgentStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var req = try Self.makeRequest(baseURL: baseURL, password: password, method: "GET", path: "/api/event")
                    req.timeoutInterval = 3600
                    req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    let (bytes, response) = try await session.bytes(for: req)
                    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                        throw (response as? HTTPURLResponse)?.statusCode == 401 ? AgentClientError.unauthorized : AgentClientError.network
                    }
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        guard let payload = ChatCompletionsClient.dataPayload(fromLine: line), payload != "[DONE]" else { continue }
                        continuation.yield(AgentEventParser.parse(payload))
                    }
                    continuation.finish()
                } catch is CancellationError { continuation.finish() }
                catch let e as AgentClientError { continuation.finish(throwing: e) }
                catch { continuation.finish(throwing: AgentClientError.network) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

private struct RawMessage: Decodable {
    let id: String
    let type: String
    let time: AgentTime?
    let text: String?
    let agent: String?
    let model: AgentModelRef?
    let content: [RawContent]?
    let finish: String?
    let errorText: String?

    struct RawContent: Decodable {
        let type: String
        let text: String?
        let id: String?
        let name: String?
        let state: RawState?
    }
    struct RawState: Decodable {
        let status: String?
        let input: AnyJSON?
        let content: [RawToolText]?
        let error: AnyJSON?
    }
    struct RawToolText: Decodable { let text: String? }

    private enum CodingKeys: String, CodingKey { case id, type, time, text, agent, model, content, finish, error }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decode(String.self, forKey: .type)
        time = try c.decodeIfPresent(AgentTime.self, forKey: .time)
        text = try c.decodeIfPresent(String.self, forKey: .text)
        agent = try c.decodeIfPresent(String.self, forKey: .agent)
        model = try c.decodeIfPresent(AgentModelRef.self, forKey: .model)
        content = try c.decodeIfPresent([RawContent].self, forKey: .content)
        finish = try c.decodeIfPresent(String.self, forKey: .finish)
        if let raw = (try? c.decodeIfPresent(AnyJSON.self, forKey: .error))??.raw {
            if let textValue = raw as? String {
                errorText = UserFacingError.friendly(textValue)
            } else if let dict = raw as? [String: Any] {
                let message = ((dict["data"] as? [String: Any])?["message"] as? String) ?? (dict["message"] as? String) ?? (dict["name"] as? String)
                errorText = message.map { UserFacingError.friendly($0) }
            } else {
                errorText = nil
            }
        } else {
            errorText = nil
        }
    }

    func toModel() -> AgentMessage {
        let createdMs = time?.created ?? 0
        let parts: [AgentContentPart] = (content ?? []).compactMap { part in
            switch part.type {
            case "text": return .text(UserFacingError.friendlyContent(part.text ?? ""))
            case "reasoning": return .reasoning(part.text ?? "")
            case "tool":
                let input = part.state?.input?.raw
                let inputString: String
                if let s = input as? String { inputString = s }
                else if let obj = input, JSONSerialization.isValidJSONObject(obj), let d = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]) { inputString = String(data: d, encoding: .utf8) ?? "" }
                else { inputString = "" }
                let output = (part.state?.content ?? []).compactMap(\.text).joined(separator: "\n")
                return .tool(AgentToolPart(id: part.id ?? UUID().uuidString, name: part.name ?? "tool", status: part.state?.status ?? "running", inputSummary: inputString, output: output))
            default: return nil
            }
        }
        return AgentMessage(id: id, type: type, createdAt: Date(timeIntervalSince1970: createdMs / 1000), text: text, parts: parts, agent: agent, model: model, finish: finish, errorText: errorText)
    }
}
