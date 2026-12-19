import SwiftUI
import SwiftData

struct ChatSettingsSheet: View {
    @Bindable var thread: ChatThread
    let providers: [ProviderConfig]
    @Binding var reasoningRaw: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme
    @State private var reasoningCatalog = ReasoningCatalog.shared
    @State private var showModelPicker = false

    private var reasoningOptions: [String] {
        reasoningCatalog.options(for: thread.modelID)
    }

    private func normalizeReasoning() {
        let selected = reasoningCatalog.normalizedLevel(reasoningRaw, for: thread.modelID)
        if selected != reasoningRaw {
            reasoningRaw = selected
            ReasoningStore.setLevel(selected, for: thread.id)
        }
    }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ToaLayout.Space.s4) {
                    Text(verbatim: "الموديل").font(ToaFont.cairo(16, .bold)).foregroundStyle(roles.textPrimary)
                    let allProviders = providers.filter { !$0.decodedModels().isEmpty }
                    if allProviders.isEmpty {
                        Text(verbatim: "لا توجد موديلات محفوظة. أضف مزوّدًا من الإعدادات ← الخدمات.")
                            .font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary)
                            .padding(ToaLayout.Space.s3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .toaCard()
                    } else {
                        Button {
                            showModelPicker = true
                        } label: {
                            HStack(spacing: ToaLayout.Space.s3) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: thread.modelNameSnapshot.nilIfEmpty ?? thread.modelID)
                                        .font(ToaFont.plex(16, .semiBold))
                                        .foregroundStyle(roles.textPrimary)
                                        .lineLimit(1)
                                    Text(verbatim: "\u{2066}\(thread.providerNameSnapshot)\u{2069}")
                                        .font(ToaFont.montserrat(12.5))
                                        .foregroundStyle(roles.textSecondary)
                                        .lineLimit(1)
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
                    }

                    Text(verbatim: "مستوى التفكير").font(ToaFont.cairo(16, .bold)).foregroundStyle(roles.textPrimary)
                    VStack(spacing: 0) {
                        let options = reasoningOptions
                        let selected = ReasoningStore.normalized(reasoningRaw, options: options)
                        ForEach(Array(options.enumerated()), id: \.element) { index, raw in
                            Button {
                                reasoningRaw = raw
                                ReasoningStore.setLevel(raw, for: thread.id)
                                ReasoningStore.last = raw
                            } label: {
                                HStack {
                                    Text(verbatim: ReasoningStore.displayTitle(for: raw)).font(ToaFont.cairo(15, .semibold)).foregroundStyle(roles.textPrimary)
                                    Spacer()
                                    if selected == raw { Image(systemName: "checkmark.circle.fill").foregroundStyle(ToaColor.accent) }
                                }
                                .padding(.horizontal, ToaLayout.Space.s3)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if index < options.count - 1 { ToaRowDivider() }
                        }
                    }
                    .toaCard()
                }
                .padding(ToaLayout.Space.s4)
                .toaContentWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .toaPage()
            .onChange(of: reasoningCatalog.levels(for: thread.modelID)) { _, _ in normalizeReasoning() }
            .task(id: thread.modelID) {
                let settings = (try? context.fetch(FetchDescriptor<TransferSettings>()))?.first
                if let path = settings?.targetProjectPath?.nilIfEmpty {
                    await reasoningCatalog.refresh(modelID: thread.modelID, directory: path)
                }
                normalizeReasoning()
            }
            .sheet(isPresented: $showModelPicker) {
                ModelPickerSheet(
                    items: ModelPickerCatalog.directItems(providers: providers),
                    selectedKey: "\(thread.providerID.uuidString)|\(thread.modelID)"
                ) { item in
                    guard let providerID = UUID(uuidString: item.providerID),
                          let picked = providers.first(where: { $0.id == providerID }) else { return }
                    thread.providerID = picked.id
                    thread.providerNameSnapshot = picked.name
                    thread.baseURLSnapshot = picked.baseURL
                    thread.modelID = item.modelID
                    thread.modelNameSnapshot = item.title
                    try? context.save()
                }
            }
            .navigationTitle("إعدادات المحادثة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }.buttonStyle(.plain).font(ToaFont.cairo(15, .semibold)).foregroundStyle(ToaColor.accent)
                }
            }
        }
    }
}
