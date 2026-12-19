import Foundation
import SwiftData
import Observation

@MainActor
@Observable
final class ChatStore {
    let context: ModelContext
    let client: DirectChatClient
    let keychain: KeychainStore
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var lastCheckpoint: [UUID: Date] = [:]

    init(context: ModelContext, client: DirectChatClient = ChatCompletionsClient(), keychain: KeychainStore = KeychainStoreImpl()) {
        self.context = context
        self.client = client
        self.keychain = keychain
        let threads = (try? context.fetch(FetchDescriptor<ChatThread>())) ?? []
        var referenced = Set<String>()
        for thread in threads {
            for message in thread.messages {
                for attachment in message.attachments {
                    if let reference = attachment.fileReference { referenced.insert(reference) }
                }
            }
        }
        AttachmentFileStore.cleanupOrphans(referenced: referenced)
    }

    static func title(from text: String) -> String {
        let collapsed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard collapsed.count > 40 else { return collapsed }
        let prefix = String(collapsed.prefix(40))
        if let lastSpace = prefix.lastIndex(of: " "), prefix.distance(from: prefix.startIndex, to: lastSpace) >= 10 {
            return String(prefix[..<lastSpace])
        }
        return prefix
    }

    nonisolated static func needsWebSearch(_ text: String, webSearchEnabled: Bool = AppSettings.webSearchDefault) -> Bool {
        guard webSearchEnabled else { return false }
        let lower = text.lowercased()
        let keywords = ["ابحث", "ابحثي", "بحث", "أخبار", "اخبار", "الأخبار", "الاخبار", "مصادر", "رابط", "روابط", "اليوم", "الآن", "الان", "سعر", "أسعار", "طقس", "نتيجة", "نتائج", "مباراة", "من هو", "من هي", "latest", "news", "search", "today", "current", "price", "weather", "score", "بحث"]
        return keywords.contains { lower.contains($0) }
    }

    func send(thread: ChatThread, text: String, attachments: [ChatAttachment] = []) {
        guard thread.transferState != .transferred, thread.transferState != .transferring else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!trimmed.isEmpty || !attachments.isEmpty), !isStreaming(thread) else { return }
        let user = ChatMessage(role: .user, text: trimmed, attachments: attachments)
        thread.messages.append(user)
        if thread.title.trimmingCharacters(in: .whitespaces).isEmpty {
            thread.title = Self.title(from: trimmed)
        }
        thread.updatedAt = Date()
        let assistant = ChatMessage(role: .assistant, text: "", status: .streaming, modelName: thread.modelNameSnapshot)
        thread.messages.append(assistant)
        try? context.save()
        let history = buildHistory(thread: thread, excluding: assistant.id)
        start(thread: thread, assistant: assistant, history: history)
    }

    func retryLast(thread: ChatThread) {
        guard thread.transferState != .transferred, thread.transferState != .transferring else { return }
        guard !isStreaming(thread) else { return }
        let ordered = thread.orderedMessages
        guard let lastUserIndex = ordered.lastIndex(where: { $0.role == .user }) else { return }
        let lastUser = ordered[lastUserIndex]
        for message in ordered[(lastUserIndex + 1)...] where message.role == .assistant {
            thread.messages.removeAll { $0.id == message.id }
            context.delete(message)
        }
        let assistant = ChatMessage(role: .assistant, text: "", status: .streaming, modelName: thread.modelNameSnapshot)
        thread.messages.append(assistant)
        thread.updatedAt = Date()
        try? context.save()
        let history = buildHistory(thread: thread, excluding: assistant.id)
        guard !history.isEmpty else { return }
        _ = lastUser
        start(thread: thread, assistant: assistant, history: history)
    }

    func stop(threadID: UUID, thread: ChatThread? = nil) {
        tasks[threadID]?.cancel()
        tasks[threadID] = nil
        if let thread {
            for message in thread.messages where message.status == .streaming {
                message.status = .stopped
            }
            try? context.save()
        }
    }

    func isStreaming(_ thread: ChatThread) -> Bool {
        tasks[thread.id] != nil || thread.messages.contains { $0.status == .streaming }
    }

    func deleteThread(_ thread: ChatThread) {
        stop(threadID: thread.id, thread: thread)
        for message in thread.orderedMessages {
            for attachment in message.attachments {
                if let reference = attachment.fileReference { AttachmentFileStore.delete(reference) }
            }
        }
        context.delete(thread)
        try? context.save()
    }

    static let languageInstruction = "أجب بالعربية الفصحى الواضحة أو الإنجليزية فقط افتراضيًا. إن كانت رسالة المستخدم عربية أو قصيرة أو كلمة واحدة مثل «تجربه» أو «مرحبا» فأجب بالعربية. إن كانت رسالة المستخدم إنجليزية بالكامل فأجب بالإنجليزية. لا ترد بالفارسية أو أي لغة أخرى إلا إذا طلب المستخدم صراحةً الرد بتلك اللغة، وعندها أجب بنفس اللغة التي طلبها فقط. لا تخلط بين لغتين في الرد الواحد. إذا طلب المستخدم البحث عن أخبار أو معلومات حديثة فابحث في الويب إن أمكنك ذلك واذكر روابط المصادر. أنت داخل تطبيق TOA Chat للمحادثات المباشرة: لا تنفّذ أوامر على جهاز Mac ولا تصل لملفاته من هنا؛ المحادثة المباشرة يمكن أن تنتقل إلى مشروع Mac المحدد عند تفعيل خاصية نقل المحادثات من الإعدادات ← جهازي وتأكيد مشروع الوجهة."

    static func buildHistory(thread: ChatThread, excluding id: UUID, includeLanguageInstruction: Bool = AppSettings.arabicReplyDefault) -> [DirectPromptMessage] {
        var result: [DirectPromptMessage] = []
        if includeLanguageInstruction {
            result.append(DirectPromptMessage(role: "system", content: languageInstruction))
        }
        for message in thread.orderedMessages where message.id != id && !(message.role == .assistant && message.text.isEmpty) {
            var content = message.text
            var images: [String] = []
            for attachment in message.attachments {
                if attachment.kind == "image", let data = attachment.payloadData {
                    images.append("data:\(attachment.mimeType);base64,\(data.base64EncodedString())")
                } else if attachment.kind == "video" {
                    content += "\n\n[مرفق فيديو: \(attachment.name)]"
                    for frame in attachment.frames ?? [] {
                        images.append("data:image/jpeg;base64,\(frame.base64EncodedString())")
                    }
                } else if attachment.kind == "text", let text = attachment.text, !text.isEmpty {
                    content += "\n\n[محتوى الملف: \(attachment.name)]\n\(text)"
                }
            }
            result.append(DirectPromptMessage(role: message.role.rawValue, content: content, images: images))
        }
        return result
    }

    private func buildHistory(thread: ChatThread, excluding id: UUID) -> [DirectPromptMessage] {
        Self.buildHistory(thread: thread, excluding: id)
    }

    @MainActor private func triggerAutoTransferIfConfigured() {
        let settings = (try? context.fetch(FetchDescriptor<TransferSettings>()))?.first
        guard let settings, settings.hasConfirmedConsent, settings.autoTransfer, settings.targetProjectID != nil else { return }
        let urlString = AgentEndpointStore.load()
        guard let url = URL(string: urlString), AgentServerClient.isAllowedServerURL(url) else { return }
        let password = (try? keychain.getString(KeychainKey.agentPassword)) ?? ""
        guard !password.isEmpty, let client = try? AgentServerClient(baseURL: url, password: password) else { return }
        Task {
            let coordinator = TransferCoordinator(context: context, client: client)
            await coordinator.handleConnectionState(.online(version: AgentServerClient.supportedVersion))
        }
    }

    private func start(thread: ChatThread, assistant: ChatMessage, history: [DirectPromptMessage]) {
        guard let baseURL = URL(string: thread.baseURLSnapshot) else {
            assistant.status = .failed; assistant.error = DirectChatError.invalidURL.errorDescription; try? context.save(); return
        }
        let apiKey = (try? keychain.getString(KeychainKey.provider(thread.providerID))) ?? ""
        let model = thread.modelID
        let threadID = thread.id
        let useWebSearch = AppSettings.webSearchDefault && (baseURL.host?.contains("openrouter.ai") == true || baseURL.host?.contains("venice.ai") == true)
        let reasoningLevel = ReasoningStore.level(for: threadID)
        tasks[threadID] = Task { [weak self] in
            guard let self else { return }
            defer { self.tasks[threadID] = nil }
            var usagePrompt: Int?
            var usageCompletion: Int?
            var usageTotal: Int?
            var usageCost: Double?
            do {
                for try await event in client.stream(baseURL: baseURL, apiKey: apiKey, model: model, messages: history, webSearch: useWebSearch, reasoningLevel: reasoningLevel) {
                    if Task.isCancelled { break }
                    switch event {
                    case .textDelta(let delta):
                        assistant.text += delta
                    case .reasoningDelta(let delta):
                        assistant.reasoning = (assistant.reasoning ?? "") + delta
                    case .finished(let reason):
                        assistant.status = .done
                        if reason == "length" { assistant.error = "تم قطع الرد لطول السياق." }
                    case .failed(let message):
                        assistant.status = .failed
                        assistant.error = message
                    case .usage(let prompt, let completion, let total, let cost):
                        usagePrompt = prompt
                        usageCompletion = completion
                        usageTotal = total
                        usageCost = cost
                    }
                    let now = Date()
                    if let last = self.lastCheckpoint[threadID], now.timeIntervalSince(last) >= 1 {
                        self.lastCheckpoint[threadID] = now
                        try? self.context.save()
                    }
                }
                if assistant.status == .streaming || assistant.status == .done {
                    if assistant.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        assistant.status = .failed
                        assistant.error = ((assistant.reasoning ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            ? "لم يصل رد من المزوّد."
                            : "لم يصل رد نهائي من الموديل (ظهر تفكير فقط). جرّب موديلًا آخر يدعم الصور أو أعد المحاولة."
                    } else if assistant.status == .streaming {
                        assistant.status = .done
                    }
                }
                thread.updatedAt = Date()
                try? self.context.save()
                if usagePrompt != nil || usageCompletion != nil || usageTotal != nil || usageCost != nil {
                    UsageStore.shared.record(messageID: assistant.id, prompt: usagePrompt, completion: usageCompletion, total: usageTotal, cost: usageCost)
                }
                triggerAutoTransferIfConfigured()
            } catch is CancellationError {
                if assistant.status == .streaming { assistant.status = .stopped }
                try? self.context.save()
            } catch {
                if assistant.status == .streaming {
                    assistant.status = .failed
                    assistant.error = (error as? LocalizedError)?.errorDescription ?? DirectChatError.network.errorDescription
                    DiagnosticsLog.record(category: "محادثة مباشرة", message: assistant.error ?? "")
                }
                try? self.context.save()
            }
        }
    }
}
