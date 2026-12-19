import Foundation

struct AgentServerInfo: Decodable, Equatable, Sendable {
    let version: String
    let urls: [String]?
}

struct AgentProject: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    let canonical: String
    let name: String?
    var displayName: String { name?.nilIfEmpty ?? URL(fileURLWithPath: canonical).lastPathComponent }
    var isPrimaryTransferTarget: Bool {
        let parts = URL(fileURLWithPath: canonical).pathComponents
        return parts.count == 5 && parts[1] == "Users" && parts[3] == "Projects"
    }
}

struct AgentLocation: Codable, Equatable, Sendable { let directory: String }

struct AgentTokenCache: Decodable, Equatable, Sendable { let read: Double?; let write: Double? }
struct AgentTokenUsage: Decodable, Equatable, Sendable {
    let input: Double?
    let output: Double?
    let reasoning: Double?
    let cache: AgentTokenCache?
    var total: Int { Int((input ?? 0) + (output ?? 0) + (reasoning ?? 0)) }
}

struct AgentModelRef: Codable, Equatable, Sendable {
    let providerID: String
    let id: String
    let variant: String?
}

struct AgentTime: Codable, Equatable, Sendable {
    let created: Double?
    let updated: Double?
    let completed: Double?
    let ran: Double?
}

struct AgentSessionSummary: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    let projectID: String?
    let title: String?
    let agent: String?
    let model: AgentModelRef?
    let time: AgentTime?
    let location: AgentLocation?
    let cost: Double?
    let tokens: AgentTokenUsage?

    init(id: String, projectID: String?, title: String?, agent: String?, model: AgentModelRef?, time: AgentTime?, location: AgentLocation?, cost: Double? = nil, tokens: AgentTokenUsage? = nil) {
        self.id = id; self.projectID = projectID; self.title = title; self.agent = agent
        self.model = model; self.time = time; self.location = location; self.cost = cost; self.tokens = tokens
    }

    var displayTitle: String { title?.nilIfEmpty ?? "جلسة بدون عنوان" }
}

struct AgentToolPart: Equatable, Sendable, Identifiable {
    let id: String
    let name: String
    let status: String
    let inputSummary: String
    let output: String?
}

enum AgentContentPart: Equatable, Sendable {
    case text(String)
    case reasoning(String)
    case tool(AgentToolPart)
}

struct AgentMessage: Equatable, Sendable, Identifiable {
    let id: String
    let type: String
    let createdAt: Date
    let text: String?
    let parts: [AgentContentPart]
    let agent: String?
    let model: AgentModelRef?
    let finish: String?
    let errorText: String?
    var isUser: Bool { type == "user" }
}

struct AgentPermissionRequest: Decodable, Equatable, Sendable, Identifiable {
    let id: String
    let sessionID: String
    let action: String
    let resources: [String]
    let message: String?
}

struct AgentFormOption: Decodable, Equatable, Sendable { let value: String; let label: String; let description: String? }
struct AgentFormWhen: Decodable, Equatable, Sendable { let key: String; let op: String; let value: String? ; let boolValue: Bool?; let numberValue: Double?
    private struct AnyCodingKey: CodingKey { var stringValue: String; var intValue: Int? { nil }; init?(stringValue: String) { self.stringValue = stringValue }; init?(intValue: Int) { nil } }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyCodingKey.self)
        key = try c.decode(String.self, forKey: AnyCodingKey(stringValue: "key")!)
        op = try c.decode(String.self, forKey: AnyCodingKey(stringValue: "op")!)
        let vKey = AnyCodingKey(stringValue: "value")!
        if let s = try? c.decode(String.self, forKey: vKey) { value = s; boolValue = nil; numberValue = nil }
        else if let b = try? c.decode(Bool.self, forKey: vKey) { value = nil; boolValue = b; numberValue = nil }
        else if let n = try? c.decode(Double.self, forKey: vKey) { value = nil; boolValue = nil; numberValue = n }
        else { value = nil; boolValue = nil; numberValue = nil }
    }
}
struct AgentFormField: Decodable, Equatable, Sendable, Identifiable {
    let key: String
    let type: String
    let title: String?
    let description: String?
    let required: Bool?
    let hidden: Bool?
    let when: [AgentFormWhen]?
    let options: [AgentFormOption]?
    let custom: Bool?
    let url: String?
    let placeholder: String?
    let pattern: String?
    let format: String?
    let minLength: Int?
    let maxLength: Int?
    let minItems: Int?
    let maxItems: Int?
    let minimum: Double?
    let maximum: Double?
    let defaultValue: AgentFormValue?
    var id: String { key }
    enum CodingKeys: String, CodingKey { case key, type, title, description, required, hidden, when, options, custom, url, placeholder, pattern, format, minLength, maxLength, minItems, maxItems, minimum, maximum, `default` }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        type = try c.decode(String.self, forKey: .type)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        required = try c.decodeIfPresent(Bool.self, forKey: .required)
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden)
        when = try c.decodeIfPresent([AgentFormWhen].self, forKey: .when)
        options = try c.decodeIfPresent([AgentFormOption].self, forKey: .options)
        custom = try c.decodeIfPresent(Bool.self, forKey: .custom)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        placeholder = try c.decodeIfPresent(String.self, forKey: .placeholder)
        pattern = try c.decodeIfPresent(String.self, forKey: .pattern)
        format = try c.decodeIfPresent(String.self, forKey: .format)
        minLength = try c.decodeIfPresent(Int.self, forKey: .minLength)
        maxLength = try c.decodeIfPresent(Int.self, forKey: .maxLength)
        minItems = try c.decodeIfPresent(Int.self, forKey: .minItems)
        maxItems = try c.decodeIfPresent(Int.self, forKey: .maxItems)
        minimum = try c.decodeIfPresent(Double.self, forKey: .minimum)
        maximum = try c.decodeIfPresent(Double.self, forKey: .maximum)
        defaultValue = try c.decodeIfPresent(AgentFormValue.self, forKey: .default)
    }
}
enum AgentFormValue: Codable, Equatable, Sendable {
    case string(String), number(Double), bool(Bool), strings([String])
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([String].self) { self = .strings(a) }
        else { self = .string("") }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .strings(let a): try c.encode(a)
        }
    }
}
struct AgentFormInfo: Decodable, Equatable, Sendable, Identifiable { let id: String; let sessionID: String; let title: String; let fields: [AgentFormField] }
struct AgentModelVariant: Decodable, Equatable, Sendable, Identifiable { let id: String }
struct AgentModelLimit: Decodable, Equatable, Sendable {
    let context: Int?
    let output: Int?
    init(context: Int? = nil, output: Int? = nil) {
        self.context = context; self.output = output
    }
}
struct AgentModelCost: Decodable, Equatable, Sendable {
    let input: Double?
    let output: Double?
}
struct AgentModelTime: Decodable, Equatable, Sendable {
    let released: Double?
}
struct AgentModelInfo: Decodable, Equatable, Sendable, Identifiable {
    let id: String
    let modelID: String?
    let providerID: String
    let name: String
    let variants: [AgentModelVariant]?
    let limit: AgentModelLimit?
    let cost: [AgentModelCost]?
    let time: AgentModelTime?
    init(id: String, modelID: String?, providerID: String, name: String, variants: [AgentModelVariant]? = nil, limit: AgentModelLimit? = nil, cost: [AgentModelCost]? = nil, time: AgentModelTime? = nil) {
        self.id = id; self.modelID = modelID; self.providerID = providerID; self.name = name; self.variants = variants; self.limit = limit; self.cost = cost; self.time = time
    }
    func ref(variant: String? = nil) -> AgentModelRef {
        AgentModelRef(providerID: providerID, id: id, variant: variant ?? variants?.first?.id ?? "default")
    }
    var ref: AgentModelRef { ref() }
}
struct AgentAgentInfo: Decodable, Equatable, Sendable, Identifiable { let id: String; let name: String; let mode: String?; let hidden: Bool? }

struct AgentEventEnvelope: Decodable { let type: String?; let data: AnyJSON? }
struct AnyJSON: Decodable { let raw: Any }
extension AnyJSON {
    init(from decoder: Decoder) throws { raw = try JSONValueDecoder.decode(from: decoder) }
}
enum JSONValueDecoder {
    static func decode(from decoder: Decoder) throws -> Any {
        if let dict = try? decoder.container(keyedBy: DynamicKey.self) {
            var out: [String: Any] = [:]
            for key in dict.allKeys { out[key.stringValue] = try dict.decode(AnyJSON.self, forKey: key).raw }
            return out
        }
        if var arr = try? decoder.unkeyedContainer() {
            var out: [Any] = []
            while !arr.isAtEnd { out.append(try arr.decode(AnyJSON.self).raw) }
            return out
        }
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { return NSNull() }
        if let b = try? c.decode(Bool.self) { return b }
        if let i = try? c.decode(Int.self) { return i }
        if let d = try? c.decode(Double.self) { return d }
        if let s = try? c.decode(String.self) { return s }
        return NSNull()
    }
}
struct DynamicKey: CodingKey { var stringValue: String; var intValue: Int? { nil }; init?(stringValue: String) { self.stringValue = stringValue }; init?(intValue: Int) { nil } }

struct AgentImportSessionInfo: Encodable, Sendable {
    let id: String
    let projectID: String
    let agent: String?
    let model: AgentModelRef?
    let cost: Double
    let tokens: AgentImportTokens
    let time: AgentImportTime
    let title: String
    let location: AgentLocation
}
struct AgentImportTokens: Encodable, Sendable { let input: Double; let output: Double; let reasoning: Double; let cache: AgentImportCache }
struct AgentImportCache: Encodable, Sendable { let read: Double; let write: Double }
struct AgentImportTime: Encodable, Sendable { let created: Double; let updated: Double }
struct AgentImportMessageTime: Encodable, Sendable { let created: Double; let updated: Double?; let completed: Double? }
struct AgentImportMessage: Encodable, Sendable {
    let id: String
    let time: AgentImportMessageTime
    let type: String
    let text: String?
    let agent: String?
    let model: AgentModelRef?
    let content: [AgentImportContent]?
    let finish: String?
}
struct AgentImportContent: Encodable, Sendable { let type: String; let text: String }
struct AgentImportPayload: Encodable, Sendable { let info: AgentImportSessionInfo; let messages: [AgentImportMessage]; let location: AgentLocation }
struct AgentPromptFile: Encodable, Equatable, Sendable { let uri: String; let name: String? }
