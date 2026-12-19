import SwiftUI
import UIKit
import SwiftData

struct DeviceSessionView: View {
    let session: AgentSessionSummary
    let store: AgentSessionStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.toaDark) private var toaDark
    @State private var input = ""
    @State private var attachments: [ChatAttachment] = []
    @State private var showForm: AgentFormInfo?
    @State private var showSettings = false
    @State private var quotedText: String?
    @State private var showDeleteConfirm = false
    @State private var expandedTurns: Set<String> = []
    @State private var previewItem: LocalPreviewItem?
    @State private var previewDirectory: URL?
    @State private var exportItem: LocalPreviewItem?
    @State private var exportDirectory: URL?
    @State private var loadingFileID: String?
    @State private var scrollTask: Task<Void, Never>?

    private enum RemoteFileAction { case preview, save }

    private var sid: String { session.id }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        let current = store.sessions.first(where: { $0.id == sid }) ?? session
        let messages = store.runtime.messages[session.id] ?? []
        let isLoadingMessages = store.loadingSessionIDs.contains(sid) && messages.isEmpty
        let turns = AgentTurnGrouping.turns(from: messages)
        let effectiveModel = current.model ?? messages.reversed().compactMap({ $0.model }).first
        let modelTitle = effectiveModel.map { modelDisplayName(for: $0) } ?? "اختر موديل"
        let permissions = store.runtime.permissions[sid] ?? []
        let forms = store.runtime.forms[sid] ?? []
        let directory = current.location?.directory ?? store.projects.first(where: { $0.id == store.selectedProjectID })?.canonical ?? store.defaultProject?.canonical ?? ""
        VStack(spacing: 0) {
            usageStrip(current: current, roles: roles)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: ToaLayout.Space.s3) {
                        if let model = effectiveModel { Text(verbatim: "\(model.providerID) / \(model.id)").font(ToaFont.montserrat(12.5)).foregroundStyle(roles.textSecondary) }
                        if isLoadingMessages {
                            HStack {
                                Spacer()
                                CombinedLoader(label: "جارٍ تحميل المحادثة", size: .mini)
                                Spacer()
                            }
                            .padding(.vertical, ToaLayout.Space.s7)
                        }
                        ForEach(turns) { turn in
                            switch turn {
                            case .user(let msg):
                                userMessageRow(msg, roles: roles)
                            case .assistant(let id, let grouped):
                                assistantTurnView(id: id, messages: grouped, roles: roles, directory: directory)
                            }
                        }
                        ForEach(permissions) { request in permissionCard(request, roles: roles) }
                        ForEach(forms) { form in
                            VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
                                Text(verbatim: form.title).font(ToaFont.cairo(16, .semibold)).foregroundStyle(roles.textPrimary)
                                HStack {
                                    Button("فتح السؤال") { showForm = form }.buttonStyle(.toa(.primary, small: true))
                                    Button("إلغاء") { Task { await store.cancelForm(sessionID: sid, formID: form.id) } }.buttonStyle(.toa(.secondary, small: true))
                                }
                            }.padding(ToaLayout.Space.s3).toaCard()
                        }
                        if store.runtime.running.contains(sid) { CombinedLoader(label: "يعمل", size: .mini) }
                        Color.clear.frame(height: 1).id("deviceBottom")
                    }
                    .padding(ToaLayout.Space.s4).toaContentWidth()
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                .toaPage()
                .onChange(of: messages.count) { _, _ in
                    guard !messages.isEmpty else { return }
                    scrollDeviceBottom(proxy)
                }
                .onChange(of: messages.last?.parts.count) { _, _ in
                    guard !messages.isEmpty else { return }
                    scrollDeviceBottom(proxy, animated: false)
                }
                .onDisappear { scrollTask?.cancel() }
            }
            composerArea(roles: roles, effectiveModel: effectiveModel, modelTitle: modelTitle)
        }
        .navigationTitle(session.displayTitle).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(role: .destructive) { showDeleteConfirm = true } label: {
                        Label("حذف الجلسة", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("خيارات الجلسة")
            }
        }
        .alert("حذف الجلسة؟", isPresented: $showDeleteConfirm) {
            Button("حذف", role: .destructive) {
                Task {
                    if await store.deleteSession(sid) { dismiss() }
                }
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text(verbatim: "سيتم حذف الجلسة من خدمة الماك.")
        }
        .sheet(isPresented: $showSettings) {
            DeviceSessionSettingsSheet(store: store, sessionID: sid, currentModel: effectiveModel, directory: current.location?.directory ?? store.projects.first(where: { $0.id == store.selectedProjectID })?.canonical ?? store.defaultProject?.canonical ?? "")
        }
        .task { await store.openSession(sid) }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await store.refreshSession(sid) }
        }
        .sheet(item: $showForm) { form in QuestionFormView(form: form, store: store) }
        .sheet(item: $previewItem, onDismiss: {
            if let directory = previewDirectory { try? FileManager.default.removeItem(at: directory) }
            previewDirectory = nil
        }) { item in
            FilePreviewSheet(item: item)
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $exportItem, onDismiss: {
            if let directory = exportDirectory { try? FileManager.default.removeItem(at: directory) }
            exportDirectory = nil
        }) { item in
            DocumentExportPicker(url: item.url)
                .ignoresSafeArea()
        }
        .alert("خطأ", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
            Button("تم", role: .cancel) {}
        } message: { Text(verbatim: store.errorMessage ?? "") }
    }

    private func composerArea(roles: ToaRoles, effectiveModel: AgentModelRef?, modelTitle: String) -> some View {
        VStack(spacing: ToaLayout.Space.s2) {
            ModelThinkingBar(
                modelTitle: effectiveModel == nil ? modelTitle : "\(effectiveModel?.providerID ?? "") · \(modelTitle)",
                thinkingTitle: ReasoningStore.displayTitle(for: effectiveModel?.variant ?? "default"),
                onTapModel: { showSettings = true },
                onTapThinking: { showSettings = true }
            )
            ChatComposer(text: $input, attachments: $attachments, quotedText: $quotedText, placeholder: "اطلب شيئًا من الماك", isStreaming: store.runtime.running.contains(sid), onStop: {
                Task { await store.interrupt(sessionID: sid) }
            }, onSend: { text, files in
                guard store.connection.isOnline else {
                    store.errorMessage = "الجهاز غير متصل. تأكد من الماك ثم أعد الاتصال."
                    return false
                }
                Task { await store.sendPrompt(sessionID: sid, text: text, attachments: files) }
                return true
            })
        }
        .padding(.horizontal, ToaLayout.Space.s3)
        .padding(.top, ToaLayout.Space.s2)
        .padding(.bottom, ToaLayout.Space.s2)
        .background(roles.page)
    }

    private func modelDisplayName(for ref: AgentModelRef) -> String {
        if let match = store.models.first(where: { $0.id == ref.id && $0.providerID == ref.providerID }) {
            return match.name
        }
        return ref.id.components(separatedBy: "/").last ?? ref.id
    }

    private func usageStrip(current: AgentSessionSummary, roles: ToaRoles) -> some View {
        let tokens = current.tokens?.total ?? 0
        let cost = current.cost ?? 0
        return HStack {
            (Text(verbatim: "التوكنز: ").font(ToaFont.cairo(12.5, .semibold))
                + Text(verbatim: UsageFormatter.formatTokens(tokens)).font(ToaFont.montserrat(12.5, .semibold)))
                .foregroundStyle(roles.textSecondary)
            Spacer()
            (Text(verbatim: "التكلفة: ").font(ToaFont.cairo(12.5, .semibold))
                + Text(verbatim: String(format: "$%.4f", cost)).font(ToaFont.montserrat(12.5, .semibold)))
                .foregroundStyle(roles.textSecondary)
        }
        .padding(.horizontal, ToaLayout.Space.s4)
        .padding(.vertical, 6)
        .background(roles.card)
        .overlay(alignment: .bottom) { Rectangle().fill(roles.border).frame(height: 1) }
    }

    private func scrollDeviceBottom(_ proxy: ScrollViewProxy, animated: Bool = true) {
        scrollTask?.cancel()
        scrollTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard !Task.isCancelled else { return }
            if animated { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("deviceBottom", anchor: .bottom) } }
            else { proxy.scrollTo("deviceBottom", anchor: .bottom) }
        }
    }

    @ViewBuilder private func userMessageRow(_ msg: AgentMessage, roles: ToaRoles) -> some View {
        if let text = msg.text, !text.isEmpty {
            MessageMarkdownView(text: text)
                .padding(ToaLayout.Space.s3)
                .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.card, style: .continuous).fill(roles.card))
                .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.card, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
                .contextMenu {
                    Button { UIPasteboard.general.string = text } label: { Label("نسخ", systemImage: "doc.on.doc") }
                    Button { quotedText = String(text.prefix(500)) } label: { Label("اقتباس", systemImage: "quote.bubble") }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func assistantTurnView(id: String, messages: [AgentMessage], roles: ToaRoles, directory: String) -> some View {
        let allParts = messages.flatMap(\.parts)
        let steps = allParts.filter { part in
            if case .text = part { return false }
            return true
        }
        let texts = allParts.compactMap { part -> String? in
            if case .text(let text) = part { return text }
            return nil
        }
        let files = AgentFileReferenceParser.references(in: texts.joined(separator: "\n"))
        let errors = messages.compactMap(\.errorText).filter { !$0.isEmpty }
        let reasoningOnly = allParts.compactMap { part -> String? in
            if case .reasoning(let text) = part { return text }
            return nil
        }.joined(separator: "\n")
        let replyText = texts.joined(separator: "\n")

        return VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
            if !steps.isEmpty {
                DisclosureGroup(isExpanded: expansionBinding(for: id)) {
                    VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { _, part in
                            switch part {
                            case .reasoning(let text):
                                reasoningView(text, roles: roles)
                            case .tool(let tool):
                                toolView(tool, roles: roles)
                            case .text:
                                EmptyView()
                            }
                        }
                    }
                    .padding(.top, ToaLayout.Space.s2)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "brain")
                            .font(.system(size: 12, weight: .semibold))
                        Text(verbatim: stepsTitle(steps))
                            .font(ToaFont.cairo(14, .semibold))
                    }
                    .foregroundStyle(roles.textSecondary)
                }
                .tint(roles.textSecondary)
            }
            ForEach(Array(texts.enumerated()), id: \.offset) { _, text in
                MessageMarkdownView(text: text, onOpenFile: { url in
                    openRemoteFileURL(url, directory: directory)
                })
            }
            if !files.isEmpty {
                VStack(spacing: 8) {
                    ForEach(files) { file in
                        HStack(spacing: 8) {
                            Button { openRemoteFile(file, directory: directory, action: .preview) } label: {
                                HStack(spacing: 10) {
                                    ZStack {
                                        Circle().fill(ToaColor.accentSoft).frame(width: 38, height: 38)
                                        Image(systemName: file.iconName)
                                            .font(.system(size: 16, weight: .semibold))
                                            .foregroundStyle(ToaColor.accent)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(verbatim: file.name)
                                            .font(ToaFont.cairo(14, .semibold))
                                            .foregroundStyle(roles.textPrimary)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        Text(verbatim: "\(file.typeLabel) · اضغط للعرض")
                                            .font(ToaFont.cairo(12.5))
                                            .foregroundStyle(roles.textSecondary)
                                    }
                                    Spacer(minLength: 4)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("فتح \(file.name)")
                            Button { openRemoteFile(file, directory: directory, action: .save) } label: {
                                if loadingFileID == file.id {
                                    ProgressView().tint(ToaColor.accent)
                                } else {
                                    Image(systemName: "square.and.arrow.down")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(ToaColor.accent)
                                        .frame(width: 40, height: 40)
                                        .background(Circle().fill(roles.page))
                                        .overlay(Circle().strokeBorder(roles.border, lineWidth: 1))
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(loadingFileID != nil)
                            .accessibilityLabel("حفظ \(file.name)")
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.card))
                        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
                    }
                }
            }
            ForEach(Array(errors.enumerated()), id: \.offset) { _, error in
                Text(verbatim: error).font(ToaFont.plex(14)).foregroundStyle(ToaColor.error)
            }
            if !replyText.isEmpty {
                HStack(spacing: ToaLayout.Space.s4) {
                    Button { UIPasteboard.general.string = replyText } label: {
                        Label("نسخ", systemImage: "doc.on.doc").font(ToaFont.cairo(14, .semibold))
                    }
                    .buttonStyle(.plain).foregroundStyle(ToaColor.accent).accessibilityLabel("نسخ الرد")
                }
            }
        }
        .contextMenu {
            let copySource = [replyText, reasoningOnly].filter { !$0.isEmpty }.joined(separator: "\n")
            if !copySource.isEmpty {
                Button { UIPasteboard.general.string = copySource } label: { Label("نسخ", systemImage: "doc.on.doc") }
                Button { quotedText = String(copySource.prefix(500)) } label: { Label("اقتباس", systemImage: "quote.bubble") }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func openRemoteFileURL(_ url: URL, directory: String) {
        let decoded = url.path.removingPercentEncoding ?? url.path
        guard let file = AgentFileReference(rawPath: decoded) else { return }
        openRemoteFile(file, directory: directory, action: .preview)
    }

    private func openRemoteFile(_ file: AgentFileReference, directory: String, action: RemoteFileAction) {
        guard loadingFileID == nil else { return }
        guard let target = file.requestTarget(sessionDirectory: directory) else {
            store.errorMessage = "مسار الملف غير صالح."
            return
        }
        loadingFileID = file.id
        Task {
            defer { loadingFileID = nil }
            do {
                let data = try await store.readFile(relativePath: target.relativePath, directory: target.directory)
                let url = try LocalFileCache.previewURL(data: data, fileName: file.name)
                switch action {
                case .preview:
                    previewDirectory = url.deletingLastPathComponent()
                    previewItem = LocalPreviewItem(url: url)
                case .save:
                    exportDirectory = url.deletingLastPathComponent()
                    exportItem = LocalPreviewItem(url: url)
                }
            } catch let error as AgentClientError {
                if case .notFound = error {
                    store.errorMessage = "الملف غير موجود على الماك أو تغيّر مساره."
                } else {
                    store.errorMessage = error.errorDescription ?? "تعذّر تحميل الملف من الماك."
                }
            } catch {
                store.errorMessage = (error as? LocalizedError)?.errorDescription ?? "تعذّر تحميل الملف من الماك."
            }
        }
    }

    private func expansionBinding(for id: String) -> Binding<Bool> {
        Binding(
            get: { expandedTurns.contains(id) },
            set: { newValue in
                if newValue { expandedTurns.insert(id) } else { expandedTurns.remove(id) }
            }
        )
    }

    private func stepsTitle(_ steps: [AgentContentPart]) -> String {
        let tools = steps.filter { part in
            if case .tool = part { return true }
            return false
        }.count
        let thoughts = steps.count - tools
        if tools == 0 {
            return thoughts == 1 ? "التفكير" : "التفكير (\(thoughts))"
        }
        if thoughts == 0 {
            return tools == 1 ? "الأداة" : "الأدوات (\(tools))"
        }
        return "التفكير والخطوات (\(thoughts + tools))"
    }

    private func reasoningView(_ text: String, roles: ToaRoles) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: "التفكير")
                .font(ToaFont.cairo(12.5, .semibold))
                .foregroundStyle(ToaColor.accentText)
            Text(verbatim: text)
                .font(ToaFont.plex(14))
                .foregroundStyle(roles.textSecondary)
                .lineSpacing(4)
                .textSelection(.enabled)
        }
        .padding(ToaLayout.Space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.page))
        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
    }

    private func toolView(_ tool: AgentToolPart, roles: ToaRoles) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(verbatim: tool.name).font(ToaFont.montserrat(13, .semibold)).foregroundStyle(roles.textPrimary)
                Spacer()
                Text(verbatim: statusTitle(tool.status)).font(ToaFont.cairo(12.5, .semibold)).foregroundStyle(tool.status == "error" ? ToaColor.error : ToaColor.accent)
            }
            if !tool.inputSummary.isEmpty {
                Text(verbatim: "\u{2066}\(tool.inputSummary)\u{2069}").font(ToaFont.mono(13.5)).foregroundStyle(roles.textSecondary).lineSpacing(3).lineLimit(4)
            }
            if let output = tool.output, !output.isEmpty {
                DisclosureGroup("المخرجات") { Text(verbatim: "\u{2066}\(output)\u{2069}").font(ToaFont.mono(13.5)).foregroundStyle(roles.textPrimary).lineSpacing(3) }
                    .font(ToaFont.cairo(14)).foregroundStyle(roles.textSecondary)
            }
        }
        .padding(ToaLayout.Space.s3)
        .toaCard()
    }

    private func statusTitle(_ s: String) -> String {
        switch s { case "completed": return "تم"; case "error": return "خطأ"; case "running": return "يعمل"; default: return "يكتب" }
    }

    private func permissionCard(_ request: AgentPermissionRequest, roles: ToaRoles) -> some View {
        VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
            Text(verbatim: "طلب موافقة").font(ToaFont.cairo(16, .bold)).foregroundStyle(ToaColor.warning)
            Text(verbatim: request.action).font(ToaFont.montserrat(13, .semibold)).foregroundStyle(roles.textPrimary)
            Text(verbatim: "\u{2066}\(request.resources.joined(separator: "\n"))\u{2069}").font(ToaFont.mono(13.5)).foregroundStyle(roles.textPrimary).lineSpacing(3).textSelection(.enabled)
            if let msg = request.message { Text(verbatim: msg).font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary) }
            HStack {
                Button("موافقة مرة") { Task { await store.replyPermission(sessionID: sid, requestID: request.id, decision: "once") } }.buttonStyle(.toa(.primary, small: true))
                Button("رفض") { Task { await store.replyPermission(sessionID: sid, requestID: request.id, decision: "reject") } }.buttonStyle(.toa(.danger, small: true))
            }.disabled(!store.connection.isOnline)
        }.padding(ToaLayout.Space.s4).frame(maxWidth: .infinity, alignment: .leading).toaCard()
    }
}

struct DeviceSessionSettingsSheet: View {
    let store: AgentSessionStore
    let sessionID: String
    let currentModel: AgentModelRef?
    let directory: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme
    @State private var selectedModelKey = ""
    @State private var variantID = ""
    @State private var working = false
    @State private var showModelPicker = false

    private var selectedModel: AgentModelInfo? {
        store.models.first(where: { "\($0.providerID)|\($0.id)" == selectedModelKey })
    }

    private var pickerItems: [ModelPickerItem] {
        ModelPickerCatalog.agentItems(models: store.visibleModels)
    }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        let selected = selectedModel
        let selectedIsVisible = selected.map { ModelVisibility.allows($0, rules: store.visibleModelRules) } ?? false
        let variants = selected?.variants ?? []
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ToaLayout.Space.s4) {
                    Text(verbatim: "الموديل").font(ToaFont.cairo(16, .bold)).foregroundStyle(roles.textPrimary)
                    if store.models.isEmpty {
                        Text(verbatim: "لا توجد موديلات متاحة.").font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary)
                    } else if selected == nil && store.visibleModels.isEmpty {
                        Text(verbatim: "لا توجد موديلات ظاهرة من إعدادات الماك.").font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary)
                    } else {
                        Button {
                            showModelPicker = true
                        } label: {
                            HStack(spacing: ToaLayout.Space.s3) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: selected?.name ?? "اختر الموديل")
                                        .font(ModelPickerCatalog.containsArabic(selected?.name ?? "") ? ToaFont.plex(16, .semiBold) : ToaFont.montserrat(15, .semibold))
                                        .foregroundStyle(roles.textPrimary)
                                        .lineLimit(1)
                                    if let selected {
                                        Text(verbatim: modelSubtitle(selected))
                                            .font(ToaFont.plex(12.5))
                                            .foregroundStyle(roles.textSecondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(roles.textSecondary)
                            }
                            .padding(.horizontal, ToaLayout.Space.s3)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .toaCard()
                        .accessibilityLabel("تغيير الموديل")
                        if let selected, !selectedIsVisible {
                            hiddenModelNotice(roles: roles)
                        } else if let selected, selected.providerID.lowercased() == ModelPickerCatalog.localProviderID {
                            localNotice(roles: roles)
                        }
                    }
                    if !variants.isEmpty {
                        Text(verbatim: "مستوى التفكير").font(ToaFont.cairo(16, .bold)).foregroundStyle(roles.textPrimary)
                        VStack(spacing: 0) {
                            ForEach(Array(variants.enumerated()), id: \.element.id) { index, variant in
                                Button { variantID = variant.id } label: {
                                    HStack {
                                        Text(verbatim: ReasoningStore.displayTitle(for: variant.id)).font(ToaFont.cairo(15, .semibold)).foregroundStyle(roles.textPrimary)
                                        Spacer()
                                        Image(systemName: variantID == variant.id ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(variantID == variant.id ? ToaColor.accent : roles.border)
                                    }
                                    .padding(.horizontal, ToaLayout.Space.s3).padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if index < variants.count - 1 { ToaRowDivider() }
                            }
                        }
                        .toaCard()
                    }
                    Button {
                        apply()
                    } label: {
                        HStack(spacing: 6) {
                            if working { ProgressView().tint(ToaColor.brandUiGreen) }
                            Text(verbatim: working ? "جارٍ التطبيق..." : "تطبيق")
                        }
                    }
                    .buttonStyle(.toa(.main))
                    .disabled(selectedModel == nil || !selectedIsVisible || working)
                }
                .padding(ToaLayout.Space.s4)
                .toaContentWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .toaPage()
            .sheet(isPresented: $showModelPicker) {
                ModelPickerSheet(items: pickerItems, selectedKey: selectedModelKey) { item in
                    selectedModelKey = item.key
                    if let model = store.models.first(where: { $0.providerID == item.providerID && $0.id == item.modelID }) {
                        variantID = defaultVariant(for: model)
                    }
                }
            }
            .navigationTitle("إعدادات الجلسة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }.buttonStyle(.plain).foregroundStyle(ToaColor.accent)
                }
            }
            .task {
                if !directory.isEmpty { await store.loadModelsAndAgents(directory: directory) }
                if selectedModelKey.isEmpty, let current = currentModel {
                    let match = store.models.first(where: { $0.providerID == current.providerID && $0.id == current.id })
                        ?? store.models.first(where: { $0.id == current.id })
                    if let match {
                        selectedModelKey = "\(match.providerID)|\(match.id)"
                        variantID = current.variant ?? defaultVariant(for: match)
                    }
                }
                if selectedModelKey.isEmpty, let first = store.models.first {
                    selectedModelKey = "\(first.providerID)|\(first.id)"
                    variantID = defaultVariant(for: first)
                }
            }
        }
    }

    private func defaultVariant(for model: AgentModelInfo) -> String {
        let variants = model.variants ?? []
        if let high = variants.first(where: { $0.id == "high" }) { return high.id }
        return variants.first?.id ?? ""
    }

    private func modelSubtitle(_ model: AgentModelInfo) -> String {
        var parts: [String] = []
        if model.providerID.lowercased() == ModelPickerCatalog.localProviderID {
            parts.append("محلي")
            parts.append(ModelPickerCatalog.providerDisplayName(model.providerID))
        } else {
            parts.append(ModelPickerCatalog.providerDisplayName(model.providerID))
        }
        if let context = ModelPickerCatalog.contextLabel(model.limit?.context) {
            parts.append(context)
        }
        return parts.joined(separator: " · ")
    }

    private func localNotice(roles: ToaRoles) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ToaColor.accent)
            Text(verbatim: ModelPickerCatalog.localNotice)
                .font(ToaFont.plex(12.5))
                .foregroundStyle(roles.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.page))
        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
    }

    private func hiddenModelNotice(roles: ToaRoles) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "eye.slash")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ToaColor.warning)
            Text(verbatim: "الموديل الحالي مخفي من إعدادات الماك.")
                .font(ToaFont.plex(12.5))
                .foregroundStyle(roles.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.page))
        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
    }

    private func apply() {
        guard let model = selectedModel, ModelVisibility.allows(model, rules: store.visibleModelRules) else { dismiss(); return }
        working = true
        Task {
            await store.switchModel(sessionID: sessionID, model: model, variant: variantID.isEmpty ? nil : variantID)
            working = false
            dismiss()
        }
    }
}
