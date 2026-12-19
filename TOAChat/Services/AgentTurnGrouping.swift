import Foundation

/// مجموعة رسالة واحدة للعرض: رسالة المستخدم، أو كل خطوات المساعد المتتالية (تفكير + أدوات + نص) في مجموعة واحدة.
enum AgentTurn: Identifiable, Equatable {
    case user(AgentMessage)
    case assistant(id: String, messages: [AgentMessage])

    var id: String {
        switch self {
        case .user(let message): return "user-\(message.id)"
        case .assistant(let id, _): return "assistant-\(id)"
        }
    }

    var messages: [AgentMessage] {
        switch self {
        case .user(let message): return [message]
        case .assistant(_, let messages): return messages
        }
    }
}

enum AgentTurnGrouping {
    static func turns(from messages: [AgentMessage]) -> [AgentTurn] {
        var result: [AgentTurn] = []
        var pending: [AgentMessage] = []

        func flush() {
            guard let first = pending.first else { return }
            result.append(.assistant(id: first.id, messages: pending))
            pending = []
        }

        for message in messages {
            if message.isUser {
                flush()
                result.append(.user(message))
            } else {
                let isIdle = message.type == "idle"
                let isEmpty = message.parts.isEmpty
                    && (message.text ?? "").isEmpty
                    && (message.errorText ?? "").isEmpty
                if isIdle || isEmpty { continue }
                pending.append(message)
            }
        }
        flush()
        return result
    }
}
