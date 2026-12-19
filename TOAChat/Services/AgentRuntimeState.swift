import Foundation

enum AgentConnectionState: Equatable {
    case disconnected, connecting, online(version: String), unauthorized, incompatibleVersion(String), networkError(String)

    var isOnline: Bool { if case .online = self { return true }; return false }
    var title: String {
        switch self {
        case .disconnected: return "غير متصل"
        case .connecting: return "جارٍ الاتصال"
        case .online(let v): return "متصل — الإصدار \(v)"
        case .unauthorized: return "كلمة السر غير صحيحة"
        case .incompatibleVersion(let v): return "إصدار غير متوافق (\(v))"
        case .networkError: return "الجهاز غير متصل"
        }
    }
    var nextStep: String {
        switch self {
        case .disconnected: return "أضف عنوان الخدمة وكلمة السر."
        case .connecting: return ""
        case .online: return ""
        case .unauthorized: return "راجع كلمة السر في إعدادات جهازي."
        case .incompatibleVersion: return "حدّث التطبيق أو الخدمة إلى 2.5.1."
        case .networkError(let message): return message.isEmpty ? "تأكد أن الماك صاحي ومتصل بالإنترنت." : message
        }
    }
}

struct AgentRuntimeState: Equatable {
    var messages: [String: [AgentMessage]] = [:]
    var running: Set<String> = []
    var permissions: [String: [AgentPermissionRequest]] = [:]
    var forms: [String: [AgentFormInfo]] = [:]
    var seenOrdinals: [String: Set<Int>] = [:]

    mutating func reduce(_ event: AgentStreamEvent) {
        switch event {
        case .textDelta(let sid, let mid, let ord, let delta):
            let key = "\(sid)|\(mid)|text"
            if seenOrdinals[key, default: []].insert(ord).inserted { appendText(sid, mid, delta, reasoning: false) }
        case .reasoningDelta(let sid, let mid, let ord, let delta):
            let key = "\(sid)|\(mid)|reason"
            if seenOrdinals[key, default: []].insert(ord).inserted { appendText(sid, mid, delta, reasoning: true) }
        case .toolInputStarted(let sid, let toolID, let name):
            upsertTool(sid, toolID: toolID, name: name, status: "streaming", input: "", output: nil)
        case .toolCalled(let sid, let toolID, let input):
            upsertTool(sid, toolID: toolID, name: nil, status: "running", input: input, output: nil)
        case .toolSuccess(let sid, let toolID, let output):
            upsertTool(sid, toolID: toolID, name: nil, status: "completed", input: nil, output: output)
        case .toolFailed(let sid, let toolID, let error):
            upsertTool(sid, toolID: toolID, name: nil, status: "error", input: nil, output: error)
        case .executionStarted(let sid): running.insert(sid)
        case .executionSucceeded(let sid), .executionFailed(let sid, _), .executionInterrupted(let sid), .idle(let sid): running.remove(sid)
        case .permissionAsked(let request):
            var list = permissions[request.sessionID] ?? []
            if !list.contains(where: { $0.id == request.id }) { list.append(request) }
            permissions[request.sessionID] = list
        case .permissionReplied(let sid, let requestID, _):
            permissions[sid]?.removeAll { $0.id == requestID }
        case .formCreated(let form):
            var list = forms[form.sessionID] ?? []
            if !list.contains(where: { $0.id == form.id }) { list.append(form) }
            forms[form.sessionID] = list
        case .formReplied(let sid, let formID), .formCancelled(let sid, let formID):
            forms[sid]?.removeAll { $0.id == formID }
        default: break
        }
    }

    private mutating func appendText(_ sid: String, _ mid: String, _ delta: String, reasoning: Bool) {
        var list = messages[sid] ?? []
        if let idx = list.firstIndex(where: { $0.id == mid }) {
            let old = list[idx]
            var parts = old.parts
            if reasoning {
                if let pIdx = parts.firstIndex(where: { if case .reasoning = $0 { return true }; return false }),
                   case .reasoning(let t) = parts[pIdx] { parts[pIdx] = .reasoning(t + delta) }
                else { parts.append(.reasoning(delta)) }
            } else {
                if let pIdx = parts.firstIndex(where: { if case .text = $0 { return true }; return false }),
                   case .text(let t) = parts[pIdx] { parts[pIdx] = .text(t + delta) }
                else { parts.append(.text(delta)) }
            }
            list[idx] = AgentMessage(id: old.id, type: old.type, createdAt: old.createdAt, text: old.text, parts: parts, agent: old.agent, model: old.model, finish: old.finish, errorText: old.errorText)
        } else {
            let part: AgentContentPart = reasoning ? .reasoning(delta) : .text(delta)
            list.append(AgentMessage(id: mid, type: "assistant", createdAt: Date(), text: nil, parts: [part], agent: nil, model: nil, finish: nil, errorText: nil))
        }
        messages[sid] = list
    }

    private mutating func upsertTool(_ sid: String, toolID: String, name: String?, status: String, input: String?, output: String?) {
        var list = messages[sid] ?? []
        var targetMessageIndex = list.firstIndex { msg in msg.parts.contains { if case .tool(let t) = $0 { return t.id == toolID }; return false } }
        if targetMessageIndex == nil {
            list.append(AgentMessage(id: "tool-" + toolID, type: "assistant", createdAt: Date(), text: nil, parts: [], agent: nil, model: nil, finish: nil, errorText: nil))
            targetMessageIndex = list.count - 1
        }
        guard let idx = targetMessageIndex else { return }
        let msg = list[idx]
        var parts = msg.parts
        if let pIdx = parts.firstIndex(where: { if case .tool(let t) = $0 { return t.id == toolID }; return false }),
           case .tool(let old) = parts[pIdx] {
            parts[pIdx] = .tool(AgentToolPart(id: old.id, name: name ?? old.name, status: status, inputSummary: input ?? old.inputSummary, output: output ?? old.output))
        } else {
            parts.append(.tool(AgentToolPart(id: toolID, name: name ?? "tool", status: status, inputSummary: input ?? "", output: output)))
        }
        list[idx] = AgentMessage(id: msg.id, type: msg.type, createdAt: msg.createdAt, text: msg.text, parts: parts, agent: msg.agent, model: msg.model, finish: msg.finish, errorText: msg.errorText)
        messages[sid] = list
    }
}
