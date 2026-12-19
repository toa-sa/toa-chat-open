import Foundation

struct DirectPromptMessage: Equatable, Sendable {
    let role: String
    let content: String
    var images: [String] = []
}

struct RemoteModel: Codable, Equatable, Sendable {
    struct Pricing: Codable, Equatable, Sendable {
        let prompt: Double?
        let completion: Double?

        init(prompt: Double?, completion: Double?) {
            self.prompt = prompt
            self.completion = completion
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.prompt = Self.flexibleDouble(try? container.decode(AnyScalar.self, forKey: .prompt))
            self.completion = Self.flexibleDouble(try? container.decode(AnyScalar.self, forKey: .completion))
        }

        enum CodingKeys: String, CodingKey { case prompt, completion }

        private static func flexibleDouble(_ scalar: AnyScalar?) -> Double? {
            guard let scalar else { return nil }
            if let number = scalar.number { return number }
            if let string = scalar.string { return Double(string) }
            return nil
        }
    }

    private struct AnyScalar: Decodable {
        let number: Double?
        let string: String?

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let n = try? c.decode(Double.self) { number = n; string = nil }
            else if let s = try? c.decode(String.self) { number = Double(s); string = s }
            else { number = nil; string = nil }
        }
    }

    let id: String
    let name: String?
    let created: Double?
    let contextLength: Int?
    let pricing: Pricing?
    let description: String?

    init(id: String, name: String?, created: Double? = nil, contextLength: Int? = nil, pricing: Pricing? = nil, description: String? = nil) {
        self.id = id
        self.name = name
        self.created = created
        self.contextLength = contextLength
        self.pricing = pricing
        self.description = description
    }

    enum CodingKeys: String, CodingKey {
        case id, name, created, pricing, description
        case contextLength = "context_length"
    }

    static func list(from data: Data) -> [RemoteModel] {
        struct Envelope: Decodable { let data: [RemoteModel] }
        return (try? JSONDecoder().decode(Envelope.self, from: data))?.data ?? []
    }
}

enum ChatStreamEvent: Equatable, Sendable {
    case textDelta(String)
    case reasoningDelta(String)
    case finished(reason: String?)
    case failed(String)
    case usage(promptTokens: Int?, completionTokens: Int?, totalTokens: Int?, costUSD: Double?)
}

enum DirectChatError: LocalizedError, Equatable {
    case invalidURL, unauthorized, insufficientFunds, rateLimited, server(Int), provider(String), network, decoding

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "عنوان الخدمة غير صالح. راجع الإعدادات."
        case .unauthorized: return "المفتاح غير صحيح. راجع إعدادات الخدمة."
        case .insufficientFunds: return "الرصيد غير كافٍ لدى المزوّد."
        case .rateLimited: return "المزوّد مضغوط الآن. أعد المحاولة بعد قليل."
        case .server(let code): return "خطأ من المزوّد (\(code)). أعد المحاولة."
        case .provider(let message): return UserFacingError.friendly(message)
        case .network: return "تعذّر الاتصال. تحقق من الشبكة."
        case .decoding: return "رد غير متوقع من المزوّد."
        }
    }

    static func from(status: Int) -> DirectChatError {
        switch status {
        case 401, 403: return .unauthorized
        case 402: return .insufficientFunds
        case 429: return .rateLimited
        default: return .server(status)
        }
    }
}

protocol DirectChatClient: Sendable {
    func fetchModels(baseURL: URL, apiKey: String) async throws -> [RemoteModel]
    func stream(baseURL: URL, apiKey: String, model: String, messages: [DirectPromptMessage], webSearch: Bool, reasoningLevel: String) -> AsyncThrowingStream<ChatStreamEvent, Error>
}

struct ChatCompletionsClient: DirectChatClient {
    let session: URLSession

    init(session: URLSession = .shared) { self.session = session }

    static func makeRequest(baseURL: URL, apiKey: String, model: String, messages: [DirectPromptMessage], webSearch: Bool = false, reasoningLevel: String = "auto") throws -> URLRequest {
        let url = baseURL.appendingPathComponent("chat/completions")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        var body: [String: Any] = [
            "model": model,
            "stream": true,
            "messages": messages.map { msg -> [String: Any] in
                if msg.role == "user", !msg.images.isEmpty {
                    var parts: [[String: Any]] = []
                    let text = msg.content.isEmpty ? "حلل المرفقات التالية." : msg.content
                    parts.append(["type": "text", "text": text])
                    for image in msg.images {
                        parts.append(["type": "image_url", "image_url": ["url": image]])
                    }
                    return ["role": msg.role, "content": parts]
                }
                return ["role": msg.role, "content": msg.content]
            }
        ]
        if let host = baseURL.host?.lowercased() {
            if host.contains("openrouter.ai") {
                if webSearch { body["tools"] = [["type": "openrouter:web_search"]] }
                body["usage"] = ["include": true]
                body["stream_options"] = ["include_usage": true]
            } else if host.contains("venice.ai") {
                if webSearch { body["venice_parameters"] = ["enable_web_search": "auto", "enable_web_citations": true] }
                body["stream_options"] = ["include_usage": true]
            }
        }
        let level = reasoningLevel.lowercased()
        if !level.isEmpty && level != "auto" && level != "default" {
            if let host = baseURL.host?.lowercased(), host.contains("openrouter.ai") {
                body["reasoning"] = ["effort": level]
            } else {
                body["reasoning_effort"] = level
            }
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    static func errorMessage(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let err = obj["error"] as? [String: Any], let message = err["message"] as? String, !message.isEmpty { return message }
        if let message = obj["message"] as? String, !message.isEmpty { return message }
        return nil
    }

    private static func intValue(_ any: Any?) -> Int? {
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s) }
        return nil
    }

    private static func doubleValue(_ any: Any?) -> Double? {
        if let n = any as? NSNumber { return n.doubleValue }
        if let s = any as? String { return Double(s) }
        return nil
    }

    static func decodeChunk(_ data: String) -> [ChatStreamEvent] {
        guard let json = try? JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any] else { return [] }
        if let error = json["error"] as? [String: Any], let message = error["message"] as? String {
            return [.failed(message)]
        }
        var events: [ChatStreamEvent] = []
        if let usage = json["usage"] as? [String: Any] {
            let prompt = intValue(usage["prompt_tokens"])
            let completion = intValue(usage["completion_tokens"])
            let total = intValue(usage["total_tokens"])
            var cost = doubleValue(usage["cost"])
            if cost == nil, let details = usage["cost_details"] as? [String: Any] {
                cost = doubleValue(details["upstream_inference_cost"])
            }
            if cost == nil, let costObj = json["cost"] as? [String: Any] {
                cost = doubleValue(costObj["usd"])
            }
            if cost == nil, let totalCost = json["total_cost"] {
                cost = doubleValue(totalCost)
            }
            if prompt != nil || completion != nil || total != nil || cost != nil {
                events.append(.usage(promptTokens: prompt, completionTokens: completion, totalTokens: total, costUSD: cost))
            }
        }
        if let choices = json["choices"] as? [[String: Any]], let first = choices.first {
            if let delta = first["delta"] as? [String: Any] {
                if let content = delta["content"] as? String, !content.isEmpty { events.append(.textDelta(content)) }
                if let reasoning = (delta["reasoning_content"] as? String) ?? (delta["reasoning"] as? String), !reasoning.isEmpty {
                    events.append(.reasoningDelta(reasoning))
                }
            }
            if let finish = first["finish_reason"] as? String { events.append(.finished(reason: finish)) }
        }
        return events
    }

    func fetchModels(baseURL: URL, apiKey: String) async throws -> [RemoteModel] {
        var request = URLRequest(url: baseURL.appendingPathComponent("models"))
        request.timeoutInterval = 60
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw DirectChatError.network }
            guard (200..<300).contains(http.statusCode) else { throw DirectChatError.from(status: http.statusCode) }
            return RemoteModel.list(from: data)
        } catch let error as DirectChatError { throw error }
        catch is CancellationError { throw CancellationError() }
        catch { throw DirectChatError.network }
    }

    func stream(baseURL: URL, apiKey: String, model: String, messages: [DirectPromptMessage], webSearch: Bool, reasoningLevel: String) -> AsyncThrowingStream<ChatStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let request = try Self.makeRequest(baseURL: baseURL, apiKey: apiKey, model: model, messages: messages, webSearch: webSearch, reasoningLevel: reasoningLevel)
                    let (bytes, response) = try await session.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else { throw DirectChatError.network }
                    guard (200..<300).contains(http.statusCode) else {
                        var body = ""
                        for try await line in bytes.lines {
                            body += line
                            if body.count > 4000 { break }
                        }
                        if let detail = Self.errorMessage(from: Data(body.utf8)) {
                            if http.statusCode == 401 || http.statusCode == 403 { throw DirectChatError.unauthorized }
                            if http.statusCode == 402 { throw DirectChatError.insufficientFunds }
                            if http.statusCode == 429 { throw DirectChatError.rateLimited }
                            let lower = detail.lowercased()
                            if lower.contains("image") && (lower.contains("support") || lower.contains("modality") || lower.contains("vision")) {
                                throw DirectChatError.provider("الموديل المختار لا يدعم الصور. اختر موديلًا يدعم إدخال الصور من إعدادات المحادثة.")
                            }
                            throw DirectChatError.provider("تعذّر الرد: \(detail)")
                        }
                        throw DirectChatError.from(status: http.statusCode)
                    }
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        guard let payload = Self.dataPayload(fromLine: line) else { continue }
                        if payload == "[DONE]" {
                            continuation.yield(.finished(reason: nil))
                            continue
                        }
                        for chunk in Self.decodeChunk(payload) { continuation.yield(chunk) }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch let error as DirectChatError {
                    continuation.finish(throwing: error)
                } catch {
                    continuation.finish(throwing: DirectChatError.network)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func dataPayload(fromLine line: String) -> String? {
        guard line.hasPrefix("data:") else { return nil }
        var value = String(line.dropFirst(5))
        if value.hasPrefix(" ") { value.removeFirst() }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
