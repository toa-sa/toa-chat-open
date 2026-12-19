import Foundation
import CryptoKit
import SwiftData
import Observation

enum TransferPayloadBuilder {
    static func isEligible(_ thread: ChatThread) -> Bool {
        guard [.local, .pendingTransfer, .failed].contains(thread.transferState) else { return false }
        guard !thread.transferExcluded, thread.importedSessionID == nil else { return false }
        let messages = thread.orderedMessages
        let hasUser = messages.contains { $0.role == .user && !userTransferText(for: $0).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let isStreaming = messages.contains { $0.status == .streaming }
        return hasUser && !isStreaming
    }

    static func contentHash(_ thread: ChatThread) -> String {
        var data = Data()
        for m in thread.orderedMessages {
            data.append(contentsOf: m.roleRaw.utf8); data.append(0)
            data.append(contentsOf: m.text.utf8); data.append(0)
            data.append(contentsOf: (m.reasoning ?? "").utf8); data.append(0)
            data.append(contentsOf: (m.error ?? "").utf8); data.append(0)
            data.append(contentsOf: m.statusRaw.utf8); data.append(0)
            for attachment in m.attachments {
                data.append(contentsOf: attachment.name.utf8); data.append(1)
                data.append(contentsOf: attachment.kind.utf8); data.append(1)
                data.append(contentsOf: (attachment.text ?? "").utf8); data.append(1)
            }
            data.append(2)
        }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func userTransferText(for message: ChatMessage) -> String {
        var parts: [String] = []
        if !message.text.isEmpty { parts.append(message.text) }
        for attachment in message.attachments {
            switch attachment.kind {
            case "text":
                if let text = attachment.text, !text.isEmpty {
                    parts.append("[محتوى الملف: \(attachment.name)]\n\(text)")
                } else {
                    parts.append("[مرفق نصي: \(attachment.name)]")
                }
            case "image":
                parts.append("[مرفق صورة: \(attachment.name)]")
            case "video":
                parts.append("[مرفق فيديو: \(attachment.name)]")
            default:
                parts.append("[مرفق: \(attachment.name)]")
            }
        }
        return parts.joined(separator: "\n\n")
    }

    static func assistantTransferContent(for message: ChatMessage) -> [AgentImportContent] {
        var content: [AgentImportContent] = []
        if let reasoning = message.reasoning, !reasoning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            content.append(AgentImportContent(type: "reasoning", text: reasoning))
        }
        var text = message.text
        if let error = message.error, !error.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            text = text.isEmpty ? error : text + "\n\n" + error
        }
        if !text.isEmpty {
            content.append(AgentImportContent(type: "text", text: text))
        }
        return content
    }

    static func payloadTexts(_ payload: AgentImportPayload) -> [String] {
        payload.messages.flatMap { message -> [String] in
            if message.type == "user" { return [message.text ?? ""] }
            return (message.content ?? []).compactMap { content in
                (content.type == "text" || content.type == "reasoning") ? content.text : nil
            }
        }
    }

    static func messageTexts(_ messages: [AgentMessage]) -> [String] {
        messages.flatMap { message -> [String] in
            if message.isUser { return [message.text ?? ""] }
            return message.parts.compactMap { part in
                switch part {
                case .text(let text), .reasoning(let text): return text
                case .tool: return nil
                }
            }
        }
    }

    static func resolvedVariant(requested: String, model: AgentModelInfo) -> String? {
        let variants = (model.variants ?? []).map(\.id)
        let normalized = requested.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized.isEmpty || normalized == "auto" || normalized == "default" { return "default" }
        // النقل كما هو: لا تحويل بين المستويات؛ نطابق الاسم الحقيقي إن وُجد وإلا نرسل المستوى المختار حرفيًا.
        if let exact = variants.first(where: { $0.lowercased() == normalized }) { return exact }
        return normalized
    }

    @MainActor static func build(thread: ChatThread, token: UUID, project: AgentProject, defaultModel: AgentModelInfo, agentID: String, reasoningLevel: String = "auto") -> AgentImportPayload? {
        let messages = thread.orderedMessages
        guard !messages.isEmpty else { return nil }
        let tokenString = token.uuidString.lowercased()
        let sessionID = "ses_import_\(tokenString)"
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        var out: [AgentImportMessage] = []
        var index = 0
        for message in messages {
            let msgToken = "msg_\(tokenString)_\(index)"
            index += 1
            let created = Int64(message.createdAt.timeIntervalSince1970 * 1000)
            if message.role == .user {
                let text = userTransferText(for: message)
                out.append(AgentImportMessage(id: msgToken, time: AgentImportMessageTime(created: Double(created), updated: Double(created), completed: nil), type: "user", text: text, agent: nil, model: nil, content: nil, finish: nil))
            } else {
                let content = assistantTransferContent(for: message)
                guard !content.isEmpty else { continue }
                let modelRef = defaultModel.ref
                out.append(AgentImportMessage(id: msgToken, time: AgentImportMessageTime(created: Double(created), updated: nil, completed: Double(created + 1)), type: "assistant", text: nil, agent: agentID, model: modelRef, content: content, finish: "stop"))
            }
        }
        guard out.contains(where: { $0.type == "user" }) else { return nil }
        let first = Int64((messages.first?.createdAt ?? Date()).timeIntervalSince1970 * 1000)
        let last = Int64((messages.last?.createdAt ?? Date()).timeIntervalSince1970 * 1000)
        let title = thread.title.trimmingCharacters(in: .whitespaces).isEmpty ? ChatStore.title(from: messages.first(where: { $0.role == .user })?.text ?? "محادثة") : thread.title
        let sessionModel = AgentModelRef(providerID: defaultModel.providerID, id: defaultModel.id, variant: resolvedVariant(requested: reasoningLevel, model: defaultModel))
        let info = AgentImportSessionInfo(id: sessionID, projectID: project.id, agent: agentID, model: sessionModel, cost: 0, tokens: AgentImportTokens(input: 0, output: 0, reasoning: 0, cache: AgentImportCache(read: 0, write: 0)), time: AgentImportTime(created: Double(first), updated: Double(max(last, nowMs))), title: title, location: AgentLocation(directory: project.canonical))
        return AgentImportPayload(info: info, messages: out, location: AgentLocation(directory: project.canonical))
    }
}

@MainActor
@Observable
final class TransferCoordinator {
    let context: ModelContext
    let activeChats: ActiveChatRegistry
    var client: AgentServerClientProtocol?
    var busy = false
    var lastMessage: String?

    init(context: ModelContext, client: AgentServerClientProtocol? = nil, activeChats: ActiveChatRegistry = .shared) {
        self.context = context
        self.client = client
        self.activeChats = activeChats
    }

    private func settings() -> TransferSettings {
        if let existing = (try? context.fetch(FetchDescriptor<TransferSettings>()))?.first { return existing }
        let s = TransferSettings(); context.insert(s); try? context.save(); return s
    }

    func eligibleThreads() -> [ChatThread] {
        ((try? context.fetch(FetchDescriptor<ChatThread>())) ?? [])
            .filter { TransferPayloadBuilder.isEligible($0) && !activeChats.isActive($0.id) }
            .sorted { $0.updatedAt < $1.updatedAt }
    }

    func confirmConsent(project: AgentProject, autoTransfer: Bool) {
        let s = settings()
        s.targetProjectID = project.id; s.targetProjectName = project.displayName; s.targetProjectPath = project.canonical
        s.autoTransfer = autoTransfer; s.hasConfirmedConsent = true
        try? context.save()
    }

    func setExcluded(threadID: UUID, excluded: Bool) {
        guard let t = ((try? context.fetch(FetchDescriptor<ChatThread>())) ?? []).first(where: { $0.id == threadID }) else { return }
        t.transferExcluded = excluded
        try? context.save()
    }

    func recoverStaleTransfers() {
        for t in ((try? context.fetch(FetchDescriptor<ChatThread>())) ?? []) where t.transferState == .transferring {
            t.transferState = .pendingTransfer
        }
        try? context.save()
    }

    func handleConnectionState(_ state: AgentConnectionState) async {
        guard state.isOnline else { return }
        recoverStaleTransfers()
        let s = settings()
        guard s.hasConfirmedConsent else { return }
        if let client, let targetID = s.targetProjectID {
            do {
                let synced = try await client.syncedProjects()
                if !synced.isEmpty, !synced.contains(where: { $0.id == targetID }) {
                    s.hasConfirmedConsent = false
                    try? context.save()
                    lastMessage = "مشروع الوجهة السابق لم يعد متاحًا. اختر المشروع وأعد تأكيد إعدادات النقل."
                    return
                }
            } catch {
                return
            }
        }
        guard s.autoTransfer else { return }
        await enqueueEligible()
    }

    func enqueueEligible() async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        await repairIncompleteTransfers()
        for thread in eligibleThreads() {
            if thread.attemptCount >= 3 && thread.transferState == .failed { continue }
            await transfer(thread: thread)
        }
    }

    /// إصلاح المحادثات التي نُقلت سابقًا ثم أُضيفت لها رسائل محلية (خطأ النسخ القديمة):
    /// لا تُستبدل جلسة الماك إلا إذا كانت ما تزال مطابقة لبداية المحادثة المحلية ولم يُضف لها شيء على الماك.
    private func repairIncompleteTransfers() async {
        guard let client else { return }
        let s = settings()
        guard s.hasConfirmedConsent, s.targetProjectID != nil else { return }
        let threads = ((try? context.fetch(FetchDescriptor<ChatThread>())) ?? []).filter { thread in
            guard thread.transferState == .transferred, let sessionID = thread.importedSessionID, !sessionID.isEmpty else { return false }
            let countChanged = thread.snapshotMessageCount > 0 && thread.messages.count != thread.snapshotMessageCount
            let stableHashChanged = thread.snapshotHash?.count == 64 && thread.snapshotHash != TransferPayloadBuilder.contentHash(thread)
            return countChanged || stableHashChanged
        }
        for thread in threads {
            await repairIncompleteTransfer(thread: thread, client: client)
        }
    }

    private func repairIncompleteTransfer(thread: ChatThread, client: AgentServerClientProtocol) async {
        guard let oldSessionID = thread.importedSessionID else { return }
        let remote: [AgentMessage]
        do {
            remote = try await client.allMessages(sessionID: oldSessionID)
        } catch AgentClientError.notFound {
            prepareReimport(thread: thread)
            await transfer(thread: thread)
            return
        } catch {
            return
        }
        let remoteTexts = Self.comparableTexts(from: remote)
        let localTexts = Self.comparableTexts(from: thread.orderedMessages)
        guard !remoteTexts.isEmpty, remoteTexts.count < localTexts.count,
              remoteTexts == Array(localTexts.prefix(remoteTexts.count)) else { return }
        do {
            try await client.deleteSession(sessionID: oldSessionID)
        } catch AgentClientError.notFound {
        } catch {
            return
        }
        prepareReimport(thread: thread)
        await transfer(thread: thread)
    }

    private static func comparableTexts(from messages: [AgentMessage]) -> [String] {
        messages.flatMap { msg -> [String] in
            if msg.isUser { return [msg.text ?? ""] }
            let texts = msg.parts.compactMap { part -> String? in
                if case .text(let text) = part { return text }
                return nil
            }
            return texts.isEmpty ? [] : [texts.joined(separator: "\n\n")]
        }
    }

    private static func comparableTexts(from messages: [ChatMessage]) -> [String] {
        messages.flatMap { msg -> [String] in
            if msg.role == .user { return [msg.text] }
            return msg.text.isEmpty ? [] : [msg.text]
        }
    }

    private static func expectedTexts(for payload: AgentImportPayload) -> [String] {
        payload.messages.flatMap { message -> [String] in
            if message.type == "user" { return [message.text ?? ""] }
            return (message.content ?? []).compactMap { content in
                if content.type == "text" { return UserFacingError.friendlyContent(content.text) }
                if content.type == "reasoning" { return content.text }
                return nil
            }
        }
    }

    private func prepareReimport(thread: ChatThread) {
        thread.transferToken = UUID()
        thread.importedSessionID = nil
        thread.importedAt = nil
        thread.transferState = .pendingTransfer
        thread.transferError = nil
        thread.attemptCount = 0
        try? context.save()
    }

    func retry(threadID: UUID) async {
        guard let t = ((try? context.fetch(FetchDescriptor<ChatThread>())) ?? []).first(where: { $0.id == threadID }) else { return }
        t.attemptCount = 0; t.transferState = .local; t.transferError = nil
        try? context.save()
        await transfer(thread: t)
    }

    func reimport(threadID: UUID) async {
        guard let t = ((try? context.fetch(FetchDescriptor<ChatThread>())) ?? []).first(where: { $0.id == threadID }) else { return }
        t.transferToken = UUID(); t.importedSessionID = nil; t.transferState = .pendingTransfer; t.transferError = nil; t.attemptCount = 0
        try? context.save()
        await transfer(thread: t)
    }

    private func transfer(thread: ChatThread) async {
        guard let client else { lastMessage = "الجهاز غير متصل."; return }
        let s = settings()
        guard s.hasConfirmedConsent, let projectID = s.targetProjectID, let projectName = s.targetProjectName, let projectPath = s.targetProjectPath else {
            lastMessage = "اختر مشروع الوجهة أولًا."; return
        }
        let project = AgentProject(id: projectID, canonical: projectPath, name: projectName)
        let token = thread.transferToken ?? UUID()
        thread.transferToken = token
        thread.transferState = .transferring
        thread.attemptCount += 1
        thread.lastAttemptAt = Date()
        thread.targetProjectID = projectID; thread.targetProjectName = projectName; thread.targetProjectPath = projectPath
        thread.snapshotUpdatedAt = thread.updatedAt
        thread.snapshotMessageCount = thread.messages.count
        thread.snapshotHash = TransferPayloadBuilder.contentHash(thread)
        try? context.save()
        let directoryModels = (try? await client.models(directory: project.canonical)) ?? []
        let visibleRules: ModelVisibilityRules?
        do {
            visibleRules = try await client.visibleModelRules()
        } catch let e as AgentClientError {
            if case .network = e { thread.transferState = .pendingTransfer; try? context.save(); lastMessage = "انقطع الاتصال وسيُستأنف النقل." ; return }
            visibleRules = nil
        } catch is CancellationError {
            return
        } catch {
            visibleRules = nil
        }
        let visibleDirectoryModels = ModelVisibility.filter(models: directoryModels, rules: visibleRules)
        let preferredModel = visibleDirectoryModels.first(where: { $0.id == thread.modelID || $0.modelID == thread.modelID })
        let defaultModel: AgentModelInfo?
        do {
            if let preferredModel { defaultModel = preferredModel }
            else if let m = try await client.defaultModel(directory: project.canonical), ModelVisibility.allows(m, rules: visibleRules) { defaultModel = m }
            else { defaultModel = visibleDirectoryModels.first }
        } catch let e as AgentClientError {
            if case .network = e { thread.transferState = .pendingTransfer; try? context.save(); lastMessage = "انقطع الاتصال وسيُستأنف النقل." ; return }
            defaultModel = preferredModel
        } catch { defaultModel = preferredModel }
        guard let defaultModel else {
            thread.transferState = .failed
            thread.transferError = directoryModels.isEmpty ? "لا يوجد موديل متاح على الماك." : "لا توجد موديلات ظاهرة من إعدادات الماك."
            try? context.save(); return
        }
        let validOptions = ["default"] + (defaultModel.variants ?? []).map(\.id)
        let storedReasoning = ReasoningStore.level(for: thread.id)
        let reasoningLevel = ReasoningStore.normalized(storedReasoning, options: validOptions)
        if reasoningLevel != storedReasoning { ReasoningStore.setLevel(reasoningLevel, for: thread.id) }
        var agentID = "build"
        if let agents = try? await client.agents(directory: project.canonical) {
            if let primary = agents.first(where: { $0.id == "build" && ($0.mode ?? "primary") == "primary" && $0.hidden != true }) { agentID = primary.id }
            else if let first = agents.first(where: { ($0.mode ?? "primary") == "primary" && $0.hidden != true }) { agentID = first.id }
        }
        guard let payload = TransferPayloadBuilder.build(thread: thread, token: token, project: project, defaultModel: defaultModel, agentID: agentID, reasoningLevel: reasoningLevel),
              let data = try? JSONEncoder().encode(payload), data.count <= 2_000_000 else {
            thread.transferState = .failed; thread.transferError = "تعذّر بناء المحادثة أو أنها أكبر من الحد."; try? context.save(); return
        }
        do {
            _ = try await client.importSession(payload)
            if let imported = try? await client.allMessages(sessionID: payload.info.id),
               TransferPayloadBuilder.messageTexts(imported) != Self.expectedTexts(for: payload) {
                thread.transferState = .failed
                thread.transferError = "النقل غير مكتمل: المحتوى على الماك لا يطابق المحادثة كاملة."
                try? context.save()
                return
            }
            thread.importedSessionID = payload.info.id
            thread.importedAt = Date()
            thread.transferState = .transferred
            thread.transferError = nil
            lastMessage = "نُقلت محادثة إلى جهازي."
            try? context.save()
        } catch let e as AgentClientError {
            switch e {
            case .network:
                thread.transferState = .pendingTransfer
                DiagnosticsLog.record(category: "النقل", message: "انقطع الاتصال أثناء النقل.")
                lastMessage = "انقطع الاتصال وسيُستأنف النقل."
            case .conflict:
                if let existing = try? await client.allMessages(sessionID: payload.info.id) {
                    if TransferPayloadBuilder.messageTexts(existing) == Self.expectedTexts(for: payload) {
                        thread.importedSessionID = payload.info.id; thread.importedAt = Date(); thread.transferState = .transferred; thread.transferError = nil
                    } else {
                        thread.transferState = .failed; thread.transferError = "تعارض في الاستيراد: الجلسة موجودة بمحتوى مختلف."
                    }
                } else {
                    thread.transferState = .failed; thread.transferError = "تعارض في الاستيراد."
                }
            default:
                DiagnosticsLog.record(category: "النقل", message: e.errorDescription ?? "تعذّر النقل.")
                thread.transferState = .failed; thread.transferError = e.errorDescription
            }
            try? context.save()
        } catch {
            DiagnosticsLog.record(category: "النقل", message: error.localizedDescription)
            thread.transferState = .failed; thread.transferError = "تعذّر النقل."; try? context.save()
        }
    }
}
