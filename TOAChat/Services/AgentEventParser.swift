import Foundation

enum AgentStreamEvent: Equatable, Sendable {
    case textDelta(sessionID: String, messageID: String, ordinal: Int, delta: String)
    case reasoningDelta(sessionID: String, messageID: String, ordinal: Int, delta: String)
    case toolInputStarted(sessionID: String, toolID: String, name: String)
    case toolCalled(sessionID: String, toolID: String, inputSummary: String)
    case toolSuccess(sessionID: String, toolID: String, output: String)
    case toolFailed(sessionID: String, toolID: String, error: String)
    case executionStarted(sessionID: String)
    case executionSucceeded(sessionID: String)
    case executionFailed(sessionID: String, error: String)
    case executionInterrupted(sessionID: String)
    case idle(sessionID: String)
    case permissionAsked(AgentPermissionRequest)
    case permissionReplied(sessionID: String, requestID: String, reply: String)
    case formCreated(AgentFormInfo)
    case formReplied(sessionID: String, formID: String)
    case formCancelled(sessionID: String, formID: String)
    case sessionCreated(sessionID: String, title: String?)
    case sessionRenamed(sessionID: String, title: String)
    case sessionDeleted(sessionID: String)
    case sessionMoved(sessionID: String)
    case sessionModelSelected(sessionID: String)
    case sessionAgentSelected(sessionID: String)
    case sessionArchived(sessionID: String)
    case unknown
}

enum AgentEventParser {
    static func parse(_ json: String) -> AgentStreamEvent {
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = obj["type"] as? String else { return .unknown }
        let d = obj["data"] as? [String: Any] ?? [:]
        func sid() -> String { (d["sessionID"] as? String) ?? "" }
        switch type {
        case "session.text.delta":
            return .textDelta(sessionID: sid(), messageID: d["assistantMessageID"] as? String ?? "", ordinal: d["ordinal"] as? Int ?? 0, delta: d["delta"] as? String ?? "")
        case "session.reasoning.delta":
            return .reasoningDelta(sessionID: sid(), messageID: d["assistantMessageID"] as? String ?? "", ordinal: d["ordinal"] as? Int ?? 0, delta: d["delta"] as? String ?? "")
        case "session.tool.input.started":
            return .toolInputStarted(sessionID: sid(), toolID: d["id"] as? String ?? "", name: d["name"] as? String ?? "")
        case "session.tool.called":
            return .toolCalled(sessionID: sid(), toolID: d["id"] as? String ?? "", inputSummary: summary(d["input"]))
        case "session.tool.success":
            return .toolSuccess(sessionID: sid(), toolID: d["id"] as? String ?? "", output: toolOutput(d["content"]))
        case "session.tool.failed":
            return .toolFailed(sessionID: sid(), toolID: d["id"] as? String ?? "", error: summary(d["error"]))
        case "session.execution.started": return .executionStarted(sessionID: sid())
        case "session.execution.succeeded": return .executionSucceeded(sessionID: sid())
        case "session.execution.failed": return .executionFailed(sessionID: sid(), error: summary(d["error"]))
        case "session.execution.interrupted": return .executionInterrupted(sessionID: sid())
        case "session.idle": return .idle(sessionID: sid())
        case "permission.asked":
            if let sub = try? JSONSerialization.data(withJSONObject: d), let p = try? JSONDecoder().decode(AgentPermissionRequest.self, from: sub) { return .permissionAsked(p) }
            return .unknown
        case "permission.replied":
            return .permissionReplied(sessionID: sid(), requestID: d["requestID"] as? String ?? "", reply: d["reply"] as? String ?? "")
        case "form.created":
            if let form = d["form"], let sub = try? JSONSerialization.data(withJSONObject: form), let f = try? JSONDecoder().decode(AgentFormInfo.self, from: sub) { return .formCreated(f) }
            return .unknown
        case "form.replied": return .formReplied(sessionID: sid(), formID: d["id"] as? String ?? "")
        case "form.cancelled": return .formCancelled(sessionID: sid(), formID: d["id"] as? String ?? "")
        case "session.created":
            return .sessionCreated(sessionID: d["sessionID"] as? String ?? d["id"] as? String ?? "", title: d["title"] as? String)
        case "session.renamed": return .sessionRenamed(sessionID: sid().nilIfEmpty ?? d["id"] as? String ?? "", title: d["title"] as? String ?? "")
        case "session.deleted": return .sessionDeleted(sessionID: d["sessionID"] as? String ?? d["id"] as? String ?? "")
        case "session.moved": return .sessionMoved(sessionID: sid().nilIfEmpty ?? d["id"] as? String ?? "")
        case "session.model.selected": return .sessionModelSelected(sessionID: sid().nilIfEmpty ?? d["id"] as? String ?? "")
        case "session.agent.selected": return .sessionAgentSelected(sessionID: sid().nilIfEmpty ?? d["id"] as? String ?? "")
        case "session.archived", "session.unarchived": return .sessionArchived(sessionID: d["sessionID"] as? String ?? d["id"] as? String ?? "")
        default: return .unknown
        }
    }

    private static func summary(_ value: Any?) -> String {
        guard let value, JSONSerialization.isValidJSONObject(value) || value is String else { return String(describing: value ?? "") }
        if let s = value as? String { return s }
        if let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]), let s = String(data: data, encoding: .utf8) { return s }
        return ""
    }

    private static func toolOutput(_ content: Any?) -> String {
        guard let arr = content as? [[String: Any]] else { return summary(content) }
        return arr.compactMap { $0["text"] as? String }.joined(separator: "\n")
    }
}
