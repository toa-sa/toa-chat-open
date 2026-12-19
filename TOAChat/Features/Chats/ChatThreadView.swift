import SwiftUI
import SwiftData
import UIKit

struct ChatThreadView: View {
    @Bindable var thread: ChatThread
    let initialText: String
    let initialAttachments: [ChatAttachment]
    let onBack: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme
    @State private var store: ChatStore?
    @State private var input = ""
    @State private var attachments: [ChatAttachment] = []
    @State private var didSendInitial = false
    @State private var usageStore = UsageStore.shared
    @Query(sort: \ProviderConfig.createdAt) private var providers: [ProviderConfig]
    @State private var showSettings = false
    @State private var reasoningRaw = "default"
    @State private var reasoningCatalog = ReasoningCatalog.shared
    @State private var quotedText: String?
    @State private var previewItem: LocalPreviewItem?
    @State private var previewDirectory: URL?
    @State private var scrollTask: Task<Void, Never>?

    init(thread: ChatThread, initialText: String = "", initialAttachments: [ChatAttachment] = [], onBack: @escaping () -> Void) {
        self._thread = Bindable(wrappedValue: thread)
        self.initialText = initialText
        self.initialAttachments = initialAttachments
        self.onBack = onBack
    }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        let ordered = thread.orderedMessages
        VStack(spacing: 0) {
            topBar(roles: roles)
            let usageIDs = ordered.filter { $0.role == .assistant }.map(\.id)
            let usage = usageStore.totals(for: usageIDs)
            usageStrip(tokens: usage.totalTokens, cost: usage.costUSD, roles: roles)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(ordered, id: \.id) { message in
                            messageView(message, roles: roles)
                        }
                        Color.clear.frame(height: 1).id("chatBottom")
                    }
                    .padding(.horizontal, ToaLayout.Space.s4)
                    .padding(.vertical, ToaLayout.Space.s3)
                    .toaContentWidth()
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: ordered.count) { _, _ in
                    guard !ordered.isEmpty else { return }
                    scrollChatToBottom(proxy)
                }
                .onChange(of: ordered.last?.text) { _, _ in
                    guard !ordered.isEmpty else { return }
                    scrollChatToBottom(proxy, animated: false)
                }
            }
            VStack(spacing: ToaLayout.Space.s2) {
                if thread.transferState == .transferred {
                    Text(verbatim: "هذه المحادثة منقولة إلى جهازي. تابعها من تبويب جهازي.")
                        .font(ToaFont.plex(14))
                        .foregroundStyle(roles.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, ToaLayout.Space.s4)
                        .padding(.vertical, ToaLayout.Space.s2)
                } else if thread.transferState == .transferring {
                    CombinedLoader(label: "جارٍ نقل المحادثة", size: .mini)
                        .padding(.vertical, ToaLayout.Space.s2)
                } else {
                    ModelThinkingBar(
                        modelTitle: "\(thread.providerNameSnapshot) · \(thread.modelNameSnapshot)",
                        thinkingTitle: ReasoningStore.displayTitle(for: reasoningRaw),
                        onTapModel: { showSettings = true },
                        onTapThinking: { showSettings = true }
                    )
                    ChatComposer(
                        text: $input,
                        attachments: $attachments,
                        quotedText: $quotedText,
                        placeholder: "اكتب رسالتك",
                        isStreaming: store?.isStreaming(thread) == true,
                        onStop: { store?.stop(threadID: thread.id, thread: thread) },
                        onSend: { text, files in
                            guard let store else { return false }
                            store.send(thread: thread, text: text, attachments: files)
                            return true
                        }
                    )
                }
            }
            .padding(.horizontal, ToaLayout.Space.s3)
            .padding(.bottom, ToaLayout.Space.s2)
        }
        .toaPage()
        .sheet(isPresented: $showSettings) {
            ChatSettingsSheet(thread: thread, providers: providers, reasoningRaw: $reasoningRaw)
                .presentationDetents([.large])
        }
        .sheet(item: $previewItem, onDismiss: {
            if let directory = previewDirectory { try? FileManager.default.removeItem(at: directory) }
            previewDirectory = nil
        }) { item in
            FilePreviewSheet(item: item)
                .presentationDragIndicator(.visible)
        }
        .onAppear { ActiveChatRegistry.shared.enter(thread.id) }
        .onDisappear {
            scrollTask?.cancel()
            ActiveChatRegistry.shared.leave(thread.id)
        }
        .onChange(of: reasoningCatalog.levels(for: thread.modelID)) { _, _ in normalizeReasoning() }
        .task {
            ActiveChatRegistry.shared.enter(thread.id)
            reasoningRaw = ReasoningStore.level(for: thread.id)
            normalizeReasoning()
            if store == nil { store = ChatStore(context: context) }
            if !didSendInitial, (!initialText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !initialAttachments.isEmpty) {
                didSendInitial = true
                store?.send(thread: thread, text: initialText, attachments: initialAttachments)
            }
        }
        .task(id: thread.modelID) {
            let settings = (try? context.fetch(FetchDescriptor<TransferSettings>()))?.first
            if let path = settings?.targetProjectPath?.nilIfEmpty {
                await reasoningCatalog.refresh(modelID: thread.modelID, directory: path)
            }
            normalizeReasoning()
        }
    }

    private func normalizeReasoning() {
        let normalized = reasoningCatalog.normalizedLevel(reasoningRaw, for: thread.modelID)
        if normalized != reasoningRaw {
            reasoningRaw = normalized
            ReasoningStore.setLevel(normalized, for: thread.id)
        }
    }

    private func topBar(roles: ToaRoles) -> some View {
        HStack(spacing: ToaLayout.Space.s2) {
            Button { onBack() } label: {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ToaColor.accent)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(roles.card))
                    .overlay(Circle().strokeBorder(roles.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("رجوع")

            Spacer(minLength: 4)

            VStack(spacing: 1) {
                Text(verbatim: thread.title.isEmpty ? "محادثة" : thread.title)
                    .font(ToaFont.cairo(16, .bold, relativeTo: .headline))
                    .foregroundStyle(roles.textPrimary)
                    .lineLimit(1)
                if let model = thread.modelNameSnapshot.nilIfEmpty {
                    Text(verbatim: model)
                        .font(ToaFont.montserrat(12.5))
                        .foregroundStyle(roles.textSecondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: 250)

            Spacer(minLength: 4)

            Button(role: .destructive) {
                store?.deleteThread(thread)
                onBack()
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ToaColor.error)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(roles.card))
                    .overlay(Circle().strokeBorder(roles.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("حذف المحادثة")
        }
        .padding(.horizontal, ToaLayout.Space.s3)
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) { Rectangle().fill(roles.border).frame(height: 1) }
    }

    private func usageStrip(tokens: Int, cost: Double, roles: ToaRoles) -> some View {
        HStack {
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

    private func openAttachment(_ file: ChatAttachment) {
        Task {
            let data = await file.payloadDataAsync() ?? file.text.map { Data($0.utf8) }
            guard let data else { return }
            do {
                let url = try LocalFileCache.previewURL(data: data, fileName: file.name)
                previewDirectory = url.deletingLastPathComponent()
                previewItem = LocalPreviewItem(url: url)
            } catch {
                // لا نعرض خطأً للملفات المحلية الصغيرة؛ تظهر فقط إذا تعذّر الحفظ.
            }
        }
    }

    private func scrollChatToBottom(_ proxy: ScrollViewProxy, animated: Bool = true) {
        scrollTask?.cancel()
        scrollTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard !Task.isCancelled else { return }
            if animated {
                withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("chatBottom", anchor: .bottom) }
            } else {
                proxy.scrollTo("chatBottom", anchor: .bottom)
            }
        }
    }

    @ViewBuilder private func messageView(_ message: ChatMessage, roles: ToaRoles) -> some View {
        if message.role == .user {
            VStack(alignment: .trailing, spacing: 6) {
                let files = message.attachments
                if !files.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(files) { file in
                                Button { openAttachment(file) } label: {
                                    if file.kind == "image" {
                                        AttachmentThumbnail(attachment: file, size: 72, cornerRadius: 12)
                                    } else {
                                        Label(file.name, systemImage: file.kind == "video" ? "film" : "doc.text")
                                            .font(ToaFont.cairo(12.5, .semibold))
                                            .foregroundStyle(roles.textPrimary)
                                            .padding(.horizontal, 10).padding(.vertical, 6)
                                            .background(Capsule().fill(roles.card))
                                            .overlay(Capsule().strokeBorder(roles.border, lineWidth: 1))
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("فتح \(file.name)")
                            }
                        }
                    }
                }
                if !message.text.isEmpty {
                    MessageMarkdownView(text: message.text)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(roles.card))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
                        .contextMenu {
                            Button { UIPasteboard.general.string = message.text } label: { Label("نسخ", systemImage: "doc.on.doc") }
                            Button { quotedText = String(message.text.prefix(500)) } label: { Label("اقتباس", systemImage: "quote.bubble") }
                        }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if !message.text.isEmpty { MessageMarkdownView(text: message.text) }
                if message.status == .streaming { CombinedLoader(label: "يكتب", size: .mini) }
                if let error = message.error?.nilIfEmpty {
                    Text(verbatim: error).font(ToaFont.plex(14)).foregroundStyle(ToaColor.error)
                }
                if let reasoning = message.reasoning?.nilIfEmpty {
                    DisclosureGroup("التفكير") {
                        Text(verbatim: reasoning).font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary).lineSpacing(4)
                    }
                    .font(ToaFont.cairo(14, .semibold))
                    .foregroundStyle(roles.textSecondary)
                }
                if message.status != .streaming {
                    HStack(spacing: ToaLayout.Space.s4) {
                        let copyValue = message.text.nilIfEmpty ?? message.reasoning?.nilIfEmpty ?? message.error?.nilIfEmpty ?? ""
                        Button {
                            UIPasteboard.general.string = copyValue
                        } label: {
                            Label("نسخ", systemImage: "doc.on.doc").font(ToaFont.cairo(14, .semibold))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(ToaColor.accent)
                        .disabled(copyValue.isEmpty)
                        .accessibilityLabel("نسخ الرد")
                        Button {
                            store?.retryLast(thread: thread)
                        } label: {
                            Label("إعادة المحاولة", systemImage: "arrow.clockwise").font(ToaFont.cairo(14, .semibold))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(roles.textSecondary)
                    }
                    .padding(.top, 2)
                }
            }
            .contextMenu {
                let copyValue = message.text.nilIfEmpty ?? message.reasoning?.nilIfEmpty ?? message.error?.nilIfEmpty ?? ""
                let quoteValue = message.text.nilIfEmpty ?? message.reasoning?.nilIfEmpty ?? ""
                if !copyValue.isEmpty {
                    Button { UIPasteboard.general.string = copyValue } label: { Label("نسخ", systemImage: "doc.on.doc") }
                }
                if !quoteValue.isEmpty {
                    Button { quotedText = String(quoteValue.prefix(500)) } label: { Label("اقتباس", systemImage: "quote.bubble") }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
