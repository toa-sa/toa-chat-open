import SwiftUI
import UIKit
import SwiftData

enum DeviceRoute: Hashable {
    case settings
    case session(String)
}

struct DeviceHomeView: View {
    @Binding var hideTabBar: Bool
    @Environment(\.modelContext) private var modelContext
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var serverURL = ""
    @State private var store = AgentSessionStore()
    @State private var showNewSession = false
    @State private var createdSession: AgentSessionSummary?
    @State private var search = ""
    @State private var pendingDeleteSession: AgentSessionSummary?
    @State private var path: [DeviceRoute] = []

    private var filtered: [AgentSessionSummary] {
        guard !search.isEmpty else { return store.sessions }
        return store.sessions.filter { $0.displayTitle.localizedCaseInsensitiveContains(search) }
    }

    private var groupedSessions: [SessionDayGroup] {
        SessionTimeline.groups(sessions: filtered)
    }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        NavigationStack(path: $path) {
        ScrollView {
            VStack(alignment: .leading, spacing: ToaLayout.Space.s4) {
                HStack {
                    Text(verbatim: "جهازي").toaHeading()
                    Spacer()
                    NavigationLink(value: DeviceRoute.settings) { Image(systemName: "gearshape") }
                        .buttonStyle(.plain).foregroundStyle(ToaColor.accent).accessibilityLabel("إعدادات جهازي")
                }
                ToaSignature().frame(width: ToaLayout.signatureWidth)
                connectionCard(roles: roles)
                if store.connection.isOnline {
                    projectsRow(roles: roles)
                    HStack(spacing: 6) {
                        Text(verbatim: "الجلسات").font(ToaFont.cairo(20, .bold)).foregroundStyle(roles.textPrimary)
                        Spacer()
                        Button {
                            Task { await store.refreshSessionCatalog() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(ToaColor.accent)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(roles.card))
                                .overlay(Circle().strokeBorder(roles.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("تحديث الجلسات")
                        .disabled(store.isLoadingSessions)
                        Button("جلسة جديدة", systemImage: "plus") { showNewSession = true }
                            .buttonStyle(.toa(.primary, small: true))
                            .disabled(store.selectedProjectID == nil && store.defaultProject == nil)
                    }
                    if let sync = store.lastSync {
                        Text(verbatim: "آخر مزامنة: \(ToaFormatting.time(sync))")
                            .font(ToaFont.plex(12.5)).foregroundStyle(roles.textSecondary)
                    }
                    if store.isLoadingSessions && store.sessions.isEmpty {
                        HStack {
                            Spacer()
                            CombinedLoader(label: "جارٍ تحميل الجلسات", size: .mini)
                            Spacer()
                        }
                        .padding(.vertical, ToaLayout.Space.s7)
                    } else if store.sessionsLoadFailed && store.sessions.isEmpty {
                        ToaEmptyState(icon: "wifi.exclamationmark", title: "تعذّر تحميل الجلسات", message: "تأكد من اتصال الماك ثم أعد المحاولة.") {
                            Button("إعادة المحاولة") { Task { await store.refreshSessionCatalog() } }
                                .buttonStyle(.toa(.secondary))
                        }
                    } else if filtered.isEmpty {
                        ToaEmptyState(icon: "desktopcomputer", title: "لا توجد جلسات", message: "أنشئ جلسة جديدة في مشروع.")
                    } else {
                        VStack(alignment: .leading, spacing: ToaLayout.Space.s3) {
                            ForEach(groupedSessions) { group in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: group.title)
                                        .font(ToaFont.cairo(12.5, .semibold))
                                        .foregroundStyle(roles.textSecondary)
                                        .padding(.top, 2)
                                    VStack(spacing: 0) {
                                        ForEach(Array(group.sessions.enumerated()), id: \.element.id) { index, session in
                                            sessionRow(session, roles: roles)
                                            if index < group.sessions.count - 1 {
                                                Rectangle().fill(roles.border.opacity(0.55)).frame(height: 0.5).padding(.leading, 36)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(ToaLayout.Space.s4).toaContentWidth()
        }
        .refreshable { await store.refreshSessionCatalog() }
        .toaPage()
        .navigationDestination(for: DeviceRoute.self) { route in
            switch route {
            case .settings:
                DeviceSettingsView()
            case .session(let id):
                if let session = store.sessions.first(where: { $0.id == id }) {
                    DeviceSessionView(session: session, store: store)
                } else {
                    ToaEmptyState(icon: "desktopcomputer", title: "الجلسة غير موجودة", message: "ارجع لقائمة الجلسات واختر الجلسة مرة ثانية.")
                        .padding(ToaLayout.Space.s4)
                        .toaPage()
                }
            }
        }
        }
        .onChange(of: path) { _, newPath in
            let hides = newPath.contains { route in
                if case .session = route { return true }
                return false
            }
            if hideTabBar != hides { hideTabBar = hides }
        }
        .task { await connectIfPossible() }
        .task(id: store.connection.isOnline) {
            guard store.connection.isOnline else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(12))
                if Task.isCancelled { break }
                await store.refreshSessionCatalog()
            }
        }
        .sheet(isPresented: $showNewSession) {
            NewAgentSessionSheet(store: store) { created in
                createdSession = created
            }
        }
        .fullScreenCover(item: $createdSession, onDismiss: { Task { await store.refreshSessionCatalog() } }) { session in
            NavigationStack {
                DeviceSessionView(session: session, store: store)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("إغلاق") { createdSession = nil }
                                .buttonStyle(.plain)
                                .font(ToaFont.cairo(15, .semibold))
                                .foregroundStyle(ToaColor.accent)
                        }
                    }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await connectIfPossible()
                if store.connection.isOnline {
                    await store.refreshActiveSessions()
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AppSettings.agentEndpointDidChange)) { _ in
            Task { await connectIfPossible() }
        }
        .searchable(text: $search, prompt: "ابحث في الجلسات")
        .alert("حذف الجلسة؟", isPresented: Binding(get: { pendingDeleteSession != nil }, set: { if !$0 { pendingDeleteSession = nil } })) {
            Button("حذف", role: .destructive) {
                guard let target = pendingDeleteSession else { return }
                pendingDeleteSession = nil
                Task { await store.deleteSession(target.id) }
            }
            Button("إلغاء", role: .cancel) { pendingDeleteSession = nil }
        } message: {
            Text(verbatim: "سيتم حذف الجلسة من خدمة الماك.")
        }
        .alert("خطأ", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
            Button("تم", role: .cancel) {}
        } message: { Text(verbatim: store.errorMessage ?? "") }
    }

    private func connectIfPossible() async {
        let activeMode = AgentEndpointStore.activeMode()
        let candidates = AgentEndpointStore.connectionCandidateURLs()
        serverURL = candidates.first ?? ""
        guard !candidates.isEmpty else { return }
        let password = (try? KeychainStoreImpl().getString(KeychainKey.agentPassword)) ?? ""
        let wasOnline = store.connection.isOnline
        var connectedURL: String?
        for candidate in candidates {
            if Task.isCancelled { return }
            if activeMode == .local {
                guard let url = URL(string: candidate),
                      await AgentEndpointProbe.isReachable(url: url, password: password) else { continue }
            }
            await store.configure(baseURLString: candidate, password: password)
            if store.connection.isOnline {
                connectedURL = candidate
                break
            }
        }
        if let connectedURL {
            serverURL = connectedURL
            if activeMode == .local || AgentEndpointStore.inferredMode(for: connectedURL) == .local {
                AgentEndpointStore.rememberWorkingLocalURL(connectedURL)
            }
            if wasOnline { await store.refreshSessionCatalog() }
            if let client = store.clientForTransfer() {
                let coordinator = TransferCoordinator(context: modelContext, client: client)
                await coordinator.handleConnectionState(store.connection)
            }
        } else if activeMode == .local {
            store.markUnreachable(mode: .local)
        }
    }

    private func reconnect() async {
        store.disconnect()
        await connectIfPossible()
    }

    private func connectionCard(roles: ToaRoles) -> some View {
        VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
            HStack {
                Circle().fill(store.connection.isOnline ? ToaColor.success : ToaColor.warning).frame(width: 10, height: 10)
                Text(verbatim: store.connection.title).font(ToaFont.cairo(16, .semibold)).foregroundStyle(roles.textPrimary)
            }
            if store.connection.isOnline {
                Text(verbatim: "المسار المتصل: \(store.endpointModeTitle)")
                    .font(ToaFont.plex(14, .semiBold))
                    .foregroundStyle(roles.textSecondary)
            }
            if store.connection == .connecting {
                CombinedLoader(label: "جارٍ الاتصال", size: .mini)
            }
            let step = store.connection.nextStep
            if !step.isEmpty {
                Text(verbatim: step).font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary)
                HStack(spacing: ToaLayout.Space.s2) {
                    Button("إعادة الاتصال") { Task { await reconnect() } }
                        .buttonStyle(.toa(.primary, small: true))
                    NavigationLink(value: DeviceRoute.settings) { Text(verbatim: "الإعدادات") }
                        .buttonStyle(.toa(.secondary, small: true))
                }
            }
            if store.usingTailscaleEndpoint, store.publicTunnelOpen {
                connectionWarning("تنبيه: الباب العام (OpenTunnel) مفتوح مع Tailscale. يفضّل إيقافه من لوحة الاتصال.", roles: roles)
            } else if store.usingLocalEndpoint, store.publicTunnelOpen {
                connectionWarning("تنبيه: الباب العام (OpenTunnel) مفتوح مع الشبكة المحلية. يفضّل إيقافه من لوحة الاتصال.", roles: roles)
            } else if !store.usingTailscaleEndpoint && !store.usingLocalEndpoint, store.tailscaleReachableWhileOnOpenTunnel {
                connectionWarning("تنبيه: Tailscale شغال مع OpenTunnel. أوقف أحدهما.", roles: roles)
            }
        }
        .padding(ToaLayout.Space.s4).frame(maxWidth: .infinity, alignment: .leading).toaCard()
    }

    private func connectionWarning(_ text: String, roles: ToaRoles) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ToaColor.warning)
            Text(verbatim: text)
                .font(ToaFont.plex(14, .semiBold))
                .foregroundStyle(roles.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
    }

    private func projectsRow(roles: ToaRoles) -> some View {
        VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
            Text(verbatim: "المشروع").font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textSecondary)
            Menu {
                Button {
                    Task { await store.selectProject(nil) }
                } label: {
                    if store.selectedProjectID == nil { Label("كل المشاريع", systemImage: "checkmark") } else { Text(verbatim: "كل المشاريع") }
                }
                ForEach(store.projects) { p in
                    Button {
                        Task { await store.selectProject(p.id) }
                    } label: {
                        if store.selectedProjectID == p.id { Label(p.displayName, systemImage: "checkmark") } else { Text(verbatim: p.displayName) }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(verbatim: selectedProjectTitle())
                        .font(ToaFont.cairo(15, .semibold))
                        .foregroundStyle(roles.textPrimary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(roles.textSecondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(roles.page))
                .overlay(Capsule().strokeBorder(roles.border, lineWidth: 1))
            }
        }
    }

    private func selectedProjectTitle() -> String {
        if let id = store.selectedProjectID, let project = store.projects.first(where: { $0.id == id }) {
            return project.displayName
        }
        return "كل المشاريع"
    }

    private func sessionRow(_ session: AgentSessionSummary, roles: ToaRoles) -> some View {
        NavigationLink(value: DeviceRoute.session(session.id)) {
            HStack(spacing: 10) {
                Text(verbatim: projectInitial(for: session))
                    .font(ToaFont.montserrat(12.5, .bold))
                    .foregroundStyle(ToaColor.brandIvory)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(projectColor(for: session)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: session.displayTitle)
                        .font(ToaFont.plex(16, .semiBold))
                        .foregroundStyle(roles.textPrimary)
                        .lineLimit(1)
                    Text(verbatim: sessionSubtitle(session))
                        .font(ToaFont.plex(12.5))
                        .foregroundStyle(roles.textSecondary)
                }
                Spacer(minLength: 6)
                statusDot(for: store.status(for: session.id))
            }
            .padding(.vertical, 9)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) { pendingDeleteSession = session } label: {
                Label("حذف الجلسة", systemImage: "trash")
            }
        }
    }

    private func project(for session: AgentSessionSummary) -> AgentProject? {
        guard let pid = session.projectID else { return nil }
        return store.projects.first(where: { $0.id == pid })
    }

    private func projectInitial(for session: AgentSessionSummary) -> String {
        if let name = project(for: session)?.displayName, let first = name.first {
            return String(first).uppercased()
        }
        if let first = session.displayTitle.first, !first.isWhitespace {
            return String(first).uppercased()
        }
        return "•"
    }

    private func projectColor(for session: AgentSessionSummary) -> Color {
        guard let pid = session.projectID, let index = store.projects.firstIndex(where: { $0.id == pid }) else {
            return ToaColor.brandGoldInk
        }
        let palette: [Color] = [ToaColor.brandUiGreen, ToaColor.brandGoldInk, ToaColor.Green.s700, ToaColor.brandGold]
        return palette[index % palette.count]
    }

    private func statusDot(for activity: SessionActivity) -> some View {
        let color: Color
        let label: String
        switch activity {
        case .awaitingApproval:
            color = ToaColor.warning; label = "بانتظار موافقتك"
        case .running:
            color = ToaColor.info; label = "تعمل"
        case .idle:
            color = ToaColor.success; label = "جاهزة"
        }
        return Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .accessibilityLabel(label)
    }

    private func badge(for activity: SessionActivity) -> AnyView {
        switch activity {
        case .awaitingApproval: return AnyView(ToaBadge("بانتظار موافقتك", .warning))
        case .running: return AnyView(ToaBadge("تعمل", .info))
        case .idle: return AnyView(ToaBadge("جاهزة", .neutral))
        }
    }

    private func sessionSubtitle(_ s: AgentSessionSummary) -> String {
        if s.time?.updated != nil || s.time?.created != nil {
            return ToaFormatting.date(SessionTimeline.activityDate(s))
        }
        return s.agent ?? ""
    }
}
