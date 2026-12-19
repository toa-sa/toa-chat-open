import Foundation
import Observation

@MainActor
@Observable
final class AgentSessionStore {
    var connection: AgentConnectionState = .disconnected
    var projects: [AgentProject] = []
    var allProjects: [AgentProject] = []
    var sessions: [AgentSessionSummary] = []
    var runtime = AgentRuntimeState()
    var models: [AgentModelInfo] = []
    var agents: [AgentAgentInfo] = []
    var lastSync: Date?
    var selectedProjectID: String?
    var errorMessage: String?
    var isLoadingSessions = false
    var sessionsLoadFailed = false
    var loadingSessionIDs: Set<String> = []
    var visibleModelRules: ModelVisibilityRules?
    var usingLocalEndpoint = false
    var usingTailscaleEndpoint = false
    var publicTunnelOpen = false
    var tailscaleReachableWhileOnOpenTunnel = false
    var defaultProject: AgentProject? {
        projects.first(where: { $0.canonical.hasSuffix("/Default Project") || ($0.name ?? "") == "Default Project" })
    }
    var visibleModels: [AgentModelInfo] {
        ModelVisibility.filter(models: models, rules: visibleModelRules)
    }
    var endpointModeTitle: String {
        if usingLocalEndpoint { return AgentEndpointMode.local.title }
        if usingTailscaleEndpoint { return AgentEndpointMode.tailscale.title }
        return AgentEndpointMode.openTunnel.title
    }
    private var isConfiguring = false
    private var client: AgentServerClientProtocol?
    private var eventTask: Task<Void, Never>?
    private var probeTask: Task<Void, Never>?
    private var currentURL: URL?
    private var currentPassword: String = ""

    init(client: AgentServerClientProtocol? = nil) {
        self.client = client
    }

    /// يكتشف وجود رابط OpenTunnel عام في معلومات الخدمة عندما يكون المسار النشط Tailscale.
    nonisolated static func hasPublicOpenTunnel(urls: [String]?, activeHost: String) -> Bool {
        let host = activeHost.lowercased()
        return (urls ?? []).contains { raw in
            guard let parsed = URL(string: raw), parsed.scheme?.lowercased() == "https" else { return false }
            let candidate = parsed.host?.lowercased() ?? ""
            guard !candidate.isEmpty, candidate != host else { return false }
            return !candidate.hasSuffix(".ts.net") && !candidate.hasPrefix("100.")
        }
    }

    func configure(baseURLString: String, password: String) async {
        guard !isConfiguring else { return }
        if case .online = connection, currentURL == URL(string: baseURLString), currentPassword == password { return }
        guard let url = URL(string: baseURLString), AgentServerClient.isAllowedServerURL(url) else {
            connection = .networkError("عنوان الخدمة يجب أن يبدأ بـ https://")
            return
        }
        isConfiguring = true
        defer { isConfiguring = false }
        eventTask?.cancel()
        probeTask?.cancel()
        if currentURL != url || currentPassword != password { visibleModelRules = nil }
        let inferredMode = AgentEndpointStore.inferredMode(for: baseURLString)
        usingLocalEndpoint = inferredMode == .local
        usingTailscaleEndpoint = inferredMode == .tailscale
        publicTunnelOpen = false
        tailscaleReachableWhileOnOpenTunnel = false
        do {
            let client = try AgentServerClient(baseURL: url, password: password)
            self.client = client
            self.currentURL = url
            self.currentPassword = password
            connection = .connecting
            let info = try await client.serverInfo()
            publicTunnelOpen = Self.hasPublicOpenTunnel(urls: info.urls, activeHost: url.host ?? "")
            connection = .online(version: info.version)
            let all = try await client.projects()
            let legacy = try? await client.legacyVisibleProjectIDs()
            self.allProjects = all
            self.projects = ProjectCatalog.visibleProjects(all: all, legacyIDs: legacy)
            if let current = selectedProjectID, !projects.contains(where: { $0.id == current }) {
                selectedProjectID = nil
            }
            await refreshVisibleModels(using: client)
            await reloadSessions(silent: true)
            if let pid = selectedProjectID, let project = projects.first(where: { $0.id == pid }) {
                await loadModelsAndAgents(directory: project.canonical)
            } else if let defaultProject {
                await loadModelsAndAgents(directory: defaultProject.canonical)
            }
            startEventLoop()
            if !usingTailscaleEndpoint && !usingLocalEndpoint {
                probeTask = Task { [weak self] in
                    await self?.probeTailscaleReachable(password: password, activeURL: url)
                }
            }
        } catch let e as AgentClientError {
            DiagnosticsLog.record(category: "اتصال", message: e.errorDescription ?? "")
            switch e {
            case .unauthorized: connection = .unauthorized
            case .incompatibleVersion(let v): connection = .incompatibleVersion(v)
            case .network:
                let mode = AgentEndpointStore.inferredMode(for: baseURLString)
                connection = .networkError(mode.networkFailureHint)
            default: connection = .networkError(e.errorDescription ?? "")
            }
        } catch {
            DiagnosticsLog.record(category: "اتصال", message: error.localizedDescription)
            let mode = AgentEndpointStore.inferredMode(for: baseURLString)
            connection = .networkError(mode.networkFailureHint)
        }
    }

    func markUnreachable(mode: AgentEndpointMode) {
        visibleModelRules = nil
        usingLocalEndpoint = mode == .local
        usingTailscaleEndpoint = mode == .tailscale
        publicTunnelOpen = false
        tailscaleReachableWhileOnOpenTunnel = false
        connection = .networkError(mode.networkFailureHint)
    }

    func disconnect() {
        eventTask?.cancel(); eventTask = nil; client = nil; connection = .disconnected
        probeTask?.cancel(); probeTask = nil
        visibleModelRules = nil
        usingLocalEndpoint = false
        usingTailscaleEndpoint = false
        publicTunnelOpen = false
        tailscaleReachableWhileOnOpenTunnel = false
    }

    private func probeTailscaleReachable(password: String, activeURL: URL) async {
        let tsString = AgentEndpointStore.load(mode: .tailscale)
        guard !tsString.isEmpty, let tsURL = URL(string: tsString),
              AgentEndpointStore.inferredMode(for: tsString) == .tailscale,
              tsURL.host?.lowercased() != activeURL.host?.lowercased(),
              AgentServerClient.isAllowedServerURL(tsURL) else {
            tailscaleReachableWhileOnOpenTunnel = false
            return
        }
        var request = URLRequest(url: tsURL.appendingPathComponent("api/info"))
        request.timeoutInterval = 4
        let user = AgentServerClient.protocolUsername
        let auth = Data("\(user):\(password)".utf8).base64EncodedString()
        request.setValue("Basic \(auth)", forHTTPHeaderField: "Authorization")
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            tailscaleReachableWhileOnOpenTunnel = status == 200 || status == 401
        } catch {
            tailscaleReachableWhileOnOpenTunnel = false
        }
    }

    func reloadSessions(silent: Bool = false) async {
        guard let client else { return }
        isLoadingSessions = true
        defer { isLoadingSessions = false }
        do {
            let result = try await client.sessions(limit: 50, cursor: nil, project: selectedProjectID)
            sessions = result.items
            lastSync = Date()
            sessionsLoadFailed = false
        } catch is CancellationError {
            return
        } catch {
            DiagnosticsLog.record(category: "الجلسات", message: (error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            sessionsLoadFailed = true
            if !silent {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "تعذّر تحميل الجلسات."
            }
        }
    }

    func setProjectVisible(_ id: String, visible: Bool) async {
        guard !allProjects.isEmpty else { return }
        let updated: [AgentProject]
        if visible {
            updated = ProjectCatalog.updatedFavorites(all: allProjects, currentVisible: projects, toggle: id)
        } else {
            if projects.contains(where: { $0.id == id }), projects.count > 1 {
                let remaining = projects.filter { $0.id != id }
                ProjectCatalog.saveFavorites(remaining.map(\.id))
                updated = remaining
            } else { updated = projects }
        }
        projects = updated
        if let current = selectedProjectID, !projects.contains(where: { $0.id == current }) {
            selectedProjectID = nil
            await reloadSessions()
        }
    }

    func selectProject(_ id: String?) async {
        selectedProjectID = id
        await reloadSessions()
        if let id, let project = projects.first(where: { $0.id == id }) {
            await loadModelsAndAgents(directory: project.canonical)
        } else if let defaultProject {
            await loadModelsAndAgents(directory: defaultProject.canonical)
        }
    }

    func loadModelsAndAgents(directory: String) async {
        guard let client else { return }
        models = (try? await client.models(directory: directory)) ?? []
        ReasoningCatalog.shared.update(models: models)
        agents = (try? await client.agents(directory: directory)) ?? []
    }

    func openSession(_ id: String) async {
        guard let client else { return }
        let hadMessages = runtime.messages[id] != nil
        if !hadMessages { loadingSessionIDs.insert(id) }
        defer { loadingSessionIDs.remove(id) }
        do {
            runtime.messages[id] = try await client.allMessages(sessionID: id)
            loadingSessionIDs.remove(id)
            if let perms = try? await client.permissions(sessionID: id) {
                runtime.permissions[id] = perms
            }
            if let forms = try? await client.forms(sessionID: id) {
                runtime.forms[id] = forms
            }
        } catch is CancellationError {
            return
        } catch {
            DiagnosticsLog.record(category: "الجلسة", message: (error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "تعذّر تحميل الجلسة."
        }
    }

    func refreshSession(_ id: String) async {
        guard let client else { return }
        if let fresh = try? await client.allMessages(sessionID: id) {
            runtime.messages[id] = fresh
        }
        if let perms = try? await client.permissions(sessionID: id) {
            runtime.permissions[id] = perms
        }
        if let f = try? await client.forms(sessionID: id) {
            runtime.forms[id] = f
        }
        if let freshSessions = try? await client.sessions(limit: 50, cursor: nil, project: selectedProjectID) {
            sessions = freshSessions.items
        }
    }

    func refreshSessionCatalog() async {
        await reloadSessions(silent: true)
        await refreshVisibleModels()
    }

    func refreshActiveSessions() async {
        await reloadSessions(silent: true)
        await refreshVisibleModels()
        await resyncActiveSessions()
    }

    private func refreshVisibleModels(using explicitClient: AgentServerClientProtocol? = nil) async {
        guard let client = explicitClient ?? client else { return }
        do {
            visibleModelRules = try await client.visibleModelRules()
        } catch is CancellationError {
            return
        } catch {
            // فشل مؤقت ضد نفس الخدمة: نبقي آخر قيمة ناجحة.
        }
    }

    private func resyncActiveSessions() async {
        for sid in Array(runtime.messages.keys) {
            await refreshSession(sid)
        }
    }

    func createSession(project: AgentProject, modelID: String, providerID: String? = nil, variant: String? = nil) async -> AgentSessionSummary? {
        guard let client else { return nil }
        do {
            let s = try await client.createSession(directory: project.canonical)
            if !modelID.isEmpty, let model = models.first(where: { $0.id == modelID && (providerID == nil || $0.providerID == providerID) }) {
                try? await client.switchModel(sessionID: s.id, model: model.ref(variant: variant))
            }
            if !sessions.contains(where: { $0.id == s.id }) { sessions.insert(s, at: 0) }
            Task { await self.reloadSessions(silent: true) }
            return s
        } catch {
            DiagnosticsLog.record(category: "جلسة جديدة", message: (error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            errorMessage = (error as? LocalizedError)?.errorDescription; return nil
        }
    }

    func sendPrompt(sessionID: String, text: String) async {
        await sendPrompt(sessionID: sessionID, text: text, attachments: [])
    }

    func sendPrompt(sessionID: String, text: String, attachments: [ChatAttachment]) async {
        guard let client else { return }
        guard !runtime.running.contains(sessionID) else {
            errorMessage = "الجلسة قيد التنفيذ الآن. انتظر رد الماك ثم أرسل الرسالة التالية."
            return
        }
        var promptText = text
        var files: [AgentPromptFile] = []
        for attachment in attachments {
            if (attachment.kind == "image" || attachment.kind == "video"), let data = await attachment.payloadDataAsync() {
                files.append(AgentPromptFile(uri: "data:\(attachment.mimeType);base64,\(data.base64EncodedString())", name: attachment.name))
            } else if attachment.kind == "text", let content = attachment.text, !content.isEmpty {
                promptText += "\n\n[محتوى الملف: \(attachment.name)]\n\(content)"
            }
        }
        if promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !files.isEmpty {
            promptText = "حلل المرفقات التالية."
        }
        let displayText: String = {
            let names = attachments.map(\.name)
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return names.isEmpty ? promptText : "مرفقات: " + names.joined(separator: "، ")
            }
            return names.isEmpty ? text : text + "\n" + names.joined(separator: "، ")
        }()
        let optimistic = AgentMessage(id: "local-" + UUID().uuidString, type: "user", createdAt: Date(), text: displayText, parts: [], agent: nil, model: nil, finish: nil, errorText: nil)
        runtime.messages[sessionID, default: []].append(optimistic)
        runtime.running.insert(sessionID)
        do {
            try await client.sendPrompt(sessionID: sessionID, text: promptText, files: files)
            bumpSession(sessionID)
        } catch {
            runtime.running.remove(sessionID)
            runtime.messages[sessionID]?.removeAll { $0.id == optimistic.id }
            DiagnosticsLog.record(category: "إرسال", message: (error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "تعذّر الإرسال."
        }
    }

    func interrupt(sessionID: String) async {
        guard let client else { return }
        do {
            try await client.interrupt(sessionID: sessionID)
            runtime.running.remove(sessionID)
            runtime.permissions[sessionID] = try await client.permissions(sessionID: sessionID)
            runtime.forms[sessionID] = try await client.forms(sessionID: sessionID)
        } catch { errorMessage = (error as? LocalizedError)?.errorDescription }
    }

    func replyPermission(sessionID: String, requestID: String, decision: String) async {
        guard let client, connection.isOnline else { return }
        do {
            try await client.replyPermission(sessionID: sessionID, requestID: requestID, decision: decision)
            runtime.permissions[sessionID]?.removeAll { $0.id == requestID }
        } catch let e as AgentClientError {
            if case .conflict = e { runtime.permissions[sessionID] = (try? await client.permissions(sessionID: sessionID)) ?? [] }
            else { errorMessage = e.errorDescription }
        } catch { errorMessage = "تعذّر إرسال الموافقة." }
    }

    func replyForm(sessionID: String, formID: String, answer: [String: AgentFormValue]) async {
        guard let client else { return }
        do {
            try await client.replyForm(sessionID: sessionID, formID: formID, answer: answer)
            runtime.forms[sessionID]?.removeAll { $0.id == formID }
        } catch let e as AgentClientError {
            if case .conflict = e { runtime.forms[sessionID] = (try? await client.forms(sessionID: sessionID)) ?? [] }
            else { errorMessage = e.errorDescription }
        } catch { errorMessage = "تعذّر إرسال الإجابة." }
    }

    func cancelForm(sessionID: String, formID: String) async {
        guard let client else { return }
        try? await client.cancelForm(sessionID: sessionID, formID: formID)
        runtime.forms[sessionID]?.removeAll { $0.id == formID }
    }

    @discardableResult
    func deleteSession(_ id: String) async -> Bool {
        guard let client else { return false }
        do {
            try await client.deleteSession(sessionID: id)
            sessions.removeAll { $0.id == id }
            runtime.messages[id] = nil
            runtime.permissions[id] = nil
            runtime.forms[id] = nil
            runtime.running.remove(id)
            return true
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "تعذّر حذف الجلسة."
            return false
        }
    }

    func switchModel(sessionID: String, model: AgentModelInfo, variant: String? = nil) async {
        guard let client else { return }
        do { try await client.switchModel(sessionID: sessionID, model: model.ref(variant: variant)); await reloadSessions() }
        catch { errorMessage = (error as? LocalizedError)?.errorDescription }
    }

    func status(for sessionID: String) -> SessionActivity {
        if !(runtime.permissions[sessionID] ?? []).isEmpty || !(runtime.forms[sessionID] ?? []).isEmpty { return .awaitingApproval }
        if runtime.running.contains(sessionID) { return .running }
        return .idle
    }

    private func bumpSession(_ id: String) {
        guard let idx = sessions.firstIndex(where: { $0.id == id }) else { return }
        let s = sessions[idx]
        let now = Double(Int(Date().timeIntervalSince1970 * 1000))
        let updated = AgentSessionSummary(id: s.id, projectID: s.projectID, title: s.title, agent: s.agent, model: s.model, time: AgentTime(created: s.time?.created, updated: now, completed: s.time?.completed, ran: s.time?.ran), location: s.location, cost: s.cost, tokens: s.tokens)
        sessions.remove(at: idx)
        sessions.insert(updated, at: 0)
    }

    func defaultModelID(for directory: String) async -> String? {
        guard let client else { return nil }
        if let m = try? await client.defaultModel(directory: directory) { return m.id }
        return (try? await client.models(directory: directory))?.first?.id
    }

    func clientForTransfer() -> AgentServerClientProtocol? { client }

    func readFile(relativePath: String, directory: String) async throws -> Data {
        guard let client else { throw AgentClientError.network }
        return try await client.readFile(relativePath: relativePath, directory: directory)
    }

    private func startEventLoop() {
        eventTask?.cancel()
        eventTask = Task { [weak self] in
            var backoff: Double = 1
            while !Task.isCancelled {
                guard let self, let client = self.client else { return }
                do {
                    for try await event in client.events() {
                        if Task.isCancelled { break }
                        self.handle(event)
                        backoff = 1
                    }
                } catch { }
                if Task.isCancelled { break }
                self.runtime.running.removeAll()
                await self.resyncActiveSessions()
                try? await Task.sleep(for: .seconds(backoff))
                backoff = min(backoff * 2, 30)
            }
        }
    }

    private func handle(_ event: AgentStreamEvent) {
        runtime.reduce(event)
        switch event {
        case .executionSucceeded(let sid), .executionFailed(let sid, _), .executionInterrupted(let sid), .idle(let sid):
            bumpSession(sid)
            Task { await refreshSession(sid) }
        case .permissionAsked(let req): if !sessions.contains(where: { $0.id == req.sessionID }) { Task { await reloadSessions(silent: true) } }
        case .sessionCreated(let sid, let title):
            if !sessions.contains(where: { $0.id == sid }) { Task { await reloadSessions(silent: true) } }
            if let title { if let i = sessions.firstIndex(where: { $0.id == sid }) { sessions[i] = AgentSessionSummary(id: sid, projectID: sessions[i].projectID, title: title, agent: sessions[i].agent, model: sessions[i].model, time: sessions[i].time, location: sessions[i].location, cost: sessions[i].cost, tokens: sessions[i].tokens) } }
        case .sessionRenamed(let sid, let title):
            if let i = sessions.firstIndex(where: { $0.id == sid }) { sessions[i] = AgentSessionSummary(id: sid, projectID: sessions[i].projectID, title: title, agent: sessions[i].agent, model: sessions[i].model, time: sessions[i].time, location: sessions[i].location, cost: sessions[i].cost, tokens: sessions[i].tokens) }
        case .sessionDeleted(let sid): sessions.removeAll { $0.id == sid }
        default: break
        }
    }
}

enum SessionActivity: String { case idle, running, awaitingApproval }
