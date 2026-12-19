import SwiftUI
import SwiftData

struct ChatListView: View {
    @Binding var hideTabBar: Bool
    @Environment(\.modelContext) private var context
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme
    @AppStorage(ThemeManager.storageKey) private var themeRaw = ThemeMode.system.rawValue
    @Query(sort: \ChatThread.updatedAt, order: .reverse) private var threads: [ChatThread]
    @Query(sort: \ProviderConfig.createdAt) private var providers: [ProviderConfig]
    @State private var activeThread: ChatThread?
    @State private var initialText = ""
    @State private var initialAttachments: [ChatAttachment] = []
    @State private var showHistory = false
    @State private var showProviderSetup = false
    @State private var showModelPicker = false
    @State private var selectedProviderID: UUID?
    @State private var selectedModelID = ""
    @AppStorage(ReasoningStore.lastKey) private var reasoningRaw = "default"
    @State private var input = ""
    @State private var attachments: [ChatAttachment] = []
    @State private var reasoningCatalog = ReasoningCatalog.shared

    private var provider: ProviderConfig? {
        if let id = selectedProviderID, let p = providers.first(where: { $0.id == id }), !p.decodedModels().isEmpty { return p }
        return providers.first(where: { !$0.decodedModels().isEmpty }) ?? providers.first
    }
    private var models: [RemoteModel] { provider?.decodedModels() ?? [] }
    private var chosenModelID: String {
        if models.contains(where: { $0.id == selectedModelID }) { return selectedModelID }
        if let provider, let d = ProviderStore.effectiveDefaultModelID(for: provider), models.contains(where: { $0.id == d }) { return d }
        return models.first?.id ?? ""
    }
    private var chosenModelName: String {
        models.first(where: { $0.id == chosenModelID })?.name ?? chosenModelID
    }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        ZStack {
            if let activeThread {
                ChatThreadView(thread: activeThread, initialText: initialText, initialAttachments: initialAttachments) {
                    closeThread()
                }
                .transition(.opacity)
            } else {
                home(roles: roles)
            }
        }
        .toaPage()
        .onChange(of: activeThread?.id) { _, id in
            let hide = id != nil
            if hideTabBar != hide { hideTabBar = hide }
        }
        .onAppear {
            hideTabBar = activeThread != nil
            ProviderStore(context: context).seedBuiltInsIfNeeded()
            ensureSelection()
            normalizeReasoningSelection()
        }
        .onChange(of: providers.map(\.id)) { _, _ in ensureSelection() }
        .onChange(of: chosenModelID) { _, _ in normalizeReasoningSelection() }
        .onChange(of: reasoningCatalog.levels(for: chosenModelID)) { _, _ in normalizeReasoningSelection() }
        .task(id: chosenModelID) {
            let settings = (try? context.fetch(FetchDescriptor<TransferSettings>()))?.first
            guard let path = settings?.targetProjectPath?.nilIfEmpty else { return }
            await reasoningCatalog.refresh(modelID: chosenModelID, directory: path)
            normalizeReasoningSelection()
        }
        .sheet(isPresented: $showHistory) { historySheet }
        .sheet(isPresented: $showModelPicker) {
            ModelPickerSheet(
                items: ModelPickerCatalog.directItems(providers: providers),
                selectedKey: selectedModelKey
            ) { item in
                guard let providerID = UUID(uuidString: item.providerID),
                      let picked = providers.first(where: { $0.id == providerID }) else { return }
                selectedProviderID = picked.id
                selectedModelID = item.modelID
            }
        }
        .sheet(isPresented: $showProviderSetup) {
            NavigationStack {
                ServicesView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("تم") { showProviderSetup = false }.buttonStyle(.plain).foregroundStyle(ToaColor.accent)
                        }
                    }
            }
        }
    }

    private func ensureSelection() {
        guard let p = provider else { return }
        if selectedProviderID != p.id {
            selectedProviderID = p.id
            selectedModelID = ProviderStore.effectiveDefaultModelID(for: p) ?? p.decodedModels().first?.id ?? ""
        } else if chosenModelID != selectedModelID {
            selectedModelID = chosenModelID
        }
    }

    private func home(roles: ToaRoles) -> some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        circleButton("line.3.horizontal") { showHistory = true }
                            .accessibilityLabel("المحادثات السابقة")
                        Spacer()
                        circleButton(scheme == .dark ? "sun.max" : "moon") { toggleTheme() }
                            .accessibilityLabel("تبديل المظهر")
                    }
                    .padding(.horizontal, ToaLayout.Space.s4)
                    .padding(.top, ToaLayout.Space.s2)

                    Spacer(minLength: 24)

                    VStack(spacing: ToaLayout.Space.s3) {
                        Image(scheme == .dark ? "TOASymbolWhite" : "TOASymbol")
                            .resizable().scaledToFit().frame(width: 48, height: 48)
                            .accessibilityHidden(true)
                        Text(verbatim: greeting())
                            .font(ToaFont.cairo(26, .bold, relativeTo: .title2))
                            .foregroundStyle(scheme == .dark ? roles.textPrimary : ToaColor.brandUiGreen)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, ToaLayout.Space.s5)
                    .contentShape(Rectangle())
                    .onTapGesture { hideKeyboard() }

                    Spacer(minLength: 24)

                    VStack(spacing: ToaLayout.Space.s2) {
                        HStack(spacing: ToaLayout.Space.s2) {
                            modelPill(roles: roles)
                            reasoningPill(roles: roles)
                        }
                        ChatComposer(text: $input, attachments: $attachments, quotedText: .constant(nil), placeholder: "اسأل TOA Chat") { text, files in
                            startConversation(text: text, files: files)
                        }
                    }
                    .padding(.horizontal, ToaLayout.Space.s4)
                    .padding(.bottom, ToaLayout.Space.s2)
                }
                .frame(minHeight: geo.size.height.isFinite && geo.size.height > 0 ? geo.size.height : 0, alignment: .top)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.always)
            .defaultScrollAnchor(.bottom)
        }
    }

    @ViewBuilder private func modelPill(roles: ToaRoles) -> some View {
        if providers.isEmpty || models.isEmpty {
            Button {
                showProviderSetup = true
            } label: {
                Label("أضف مزوّدًا وموديلًا", systemImage: "plus.circle")
                    .font(ToaFont.cairo(14, .semibold))
                    .foregroundStyle(ToaColor.accent)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Capsule().fill(roles.card))
                    .overlay(Capsule().strokeBorder(roles.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
        } else {
            Button {
                showModelPicker = true
            } label: {
                HStack(spacing: 5) {
                    Text(verbatim: "\(provider?.name ?? "") · \(chosenModelName)")
                        .font(ToaFont.montserrat(12.5, .semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(roles.textSecondary)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(roles.card))
                .overlay(Capsule().strokeBorder(roles.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("تغيير الموديل")
        }
    }

    private var selectedModelKey: String? {
        guard let provider else { return nil }
        return "\(provider.id.uuidString)|\(chosenModelID)"
    }

    private func normalizeReasoningSelection() {
        let selected = reasoningCatalog.normalizedLevel(reasoningRaw, for: chosenModelID)
        if selected != reasoningRaw { reasoningRaw = selected }
    }

    @ViewBuilder private func reasoningPill(roles: ToaRoles) -> some View {
        let options = reasoningCatalog.options(for: chosenModelID)
        let selected = ReasoningStore.normalized(reasoningRaw, options: options)
        Menu {
            ForEach(options, id: \.self) { raw in
                Button {
                    reasoningRaw = raw
                    ReasoningStore.last = raw
                } label: {
                    if selected == raw { Label(ReasoningStore.displayTitle(for: raw), systemImage: "checkmark") } else { Text(verbatim: ReasoningStore.displayTitle(for: raw)) }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "brain").font(.system(size: 11, weight: .semibold))
                Text(verbatim: "التفكير: \(ReasoningStore.displayTitle(for: selected))").font(ToaFont.cairo(12.5, .semibold)).lineLimit(1)
            }
            .foregroundStyle(roles.textSecondary)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Capsule().fill(roles.card))
            .overlay(Capsule().strokeBorder(roles.border, lineWidth: 1))
        }
    }

    private func circleButton(_ icon: String, action: @escaping () -> Void) -> some View {
        let roles = ToaRoles(dark: toaDark)
        return Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(ToaColor.accent)
                .frame(width: 40, height: 40)
                .background(Circle().fill(roles.card))
                .overlay(Circle().strokeBorder(roles.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func greeting() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "صباح الخير يا تركي"
        case 12..<17: return "طاب يومك يا تركي"
        default: return "مساء الخير تركي"
        }
    }

    private func toggleTheme() {
        let current = ThemeManager.mode(from: themeRaw)
        let dark = scheme == .dark
        if current == .system { themeRaw = dark ? ThemeMode.ivory.rawValue : ThemeMode.charcoal.rawValue }
        else { themeRaw = dark ? ThemeMode.ivory.rawValue : ThemeMode.charcoal.rawValue }
    }

    private func startConversation(text: String, files: [ChatAttachment]) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !files.isEmpty else { return false }
        guard let provider, !chosenModelID.isEmpty else {
            showProviderSetup = true
            return false
        }
        let title = trimmed.isEmpty ? "محادثة جديدة" : ChatStore.title(from: trimmed)
        let thread = ChatThread(title: title, providerID: provider.id, providerNameSnapshot: provider.name, baseURLSnapshot: provider.baseURL, modelID: chosenModelID, modelNameSnapshot: chosenModelName)
        context.insert(thread)
        let level = reasoningCatalog.normalizedLevel(reasoningRaw, for: chosenModelID)
        reasoningRaw = level
        ReasoningStore.setLevel(level, for: thread.id)
        try? context.save()
        initialText = trimmed
        initialAttachments = files
        activeThread = thread
        hideTabBar = true
        return true
    }

    private var historySheet: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    if threads.isEmpty {
                        ToaEmptyState(icon: "bubble.left.and.bubble.right", title: "لا توجد محادثات", message: "ابدأ محادثة جديدة من الرئيسية.")
                            .padding(ToaLayout.Space.s4)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(threads.enumerated()), id: \.element.id) { index, thread in
                                Button {
                                    showHistory = false
                                    initialText = ""
                                    initialAttachments = []
                                    activeThread = thread
                                    hideTabBar = true
                                } label: {
                                    ToaListRow(thread.title.isEmpty ? "محادثة" : thread.title, subtitle: subtitle(thread), icon: "bubble.left") {
                                        if thread.transferState == .transferred { ToaBadge("منقولة", .info) }
                                    }
                                }
                                .buttonStyle(.plain)
                                if index < threads.count - 1 { ToaRowDivider() }
                            }
                        }
                        .toaCard()
                        .padding(ToaLayout.Space.s4)
                    }
                }
                .toaContentWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .toaPage()
            .navigationTitle("المحادثات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { showHistory = false }.buttonStyle(.plain).font(ToaFont.cairo(15, .semibold)).foregroundStyle(ToaColor.accent)
                }
            }
        }
    }

    private func closeThread() {
        activeThread = nil
        initialText = ""
        initialAttachments = []
        hideTabBar = false
    }

    private func subtitle(_ thread: ChatThread) -> String {
        let count = thread.messages.count
        let date = ToaFormatting.date(thread.updatedAt)
        return "\(count) رسالة · \(date)"
    }
}
