import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme
    @AppStorage(ThemeManager.storageKey) private var themeRaw = ThemeMode.system.rawValue
    @AppStorage(AppSettings.appLockEnabledKey) private var appLockEnabled = false
    @AppStorage(AppSettings.arabicReplyKey) private var arabicReply = true
    @AppStorage(AppSettings.webSearchKey) private var webSearch = true
    @State private var showAbout = false
    @State private var showDeleteConfirm = false
    @State private var showConsent = false

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        ScrollView {
            VStack(alignment: .leading, spacing: ToaLayout.Space.s4) {
                HStack(alignment: .center) {
                    Text(verbatim: "الإعدادات").toaHeading()
                    Spacer()
                    Image("AppMark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 46, height: 46)
                        .clipShape(.rect(cornerRadius: 12, style: .continuous))
                        .accessibilityHidden(true)
                }
                ToaSignature().frame(width: ToaLayout.signatureWidth)

                VStack(spacing: 0) {
                    NavigationLink { ServicesView() } label: {
                        ToaListRow("الخدمات", subtitle: "المزوّدون والمفاتيح والموديلات", icon: "network")
                    }.buttonStyle(.plain)
                    ToaRowDivider()
                    NavigationLink { DeviceSettingsView() } label: {
                        ToaListRow("جهازي", subtitle: "عنوان الخدمة وكلمة السر والنقل", icon: "desktopcomputer")
                    }.buttonStyle(.plain)
                }.toaCard()

                VStack(alignment: .leading, spacing: ToaLayout.Space.s3) {
                    Text(verbatim: "المظهر").font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textSecondary)
                    HStack(spacing: ToaLayout.Space.s2) {
                        ForEach(ThemeMode.allCases, id: \.rawValue) { mode in
                            Button {
                                themeRaw = mode.rawValue
                            } label: {
                                Text(verbatim: themeTitle(mode))
                            }
                            .buttonStyle(.plain)
                            .toaSelected(themeRaw == mode.rawValue)
                        }
                    }
                }
                .padding(ToaLayout.Space.s4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .toaCard()

                VStack(spacing: 0) {
                    Toggle(isOn: $arabicReply) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: "لغات الرد: العربية والإنجليزية").font(ToaFont.cairo(16, .semibold)).foregroundStyle(roles.textPrimary)
                            Text(verbatim: "عربي افتراضيًا، وإنجليزي إذا كتبت بالإنجليزية، ولغة أخرى فقط بطلب صريح").font(ToaFont.plex(12.5)).foregroundStyle(roles.textSecondary)
                        }
                    }
                    .tint(ToaColor.accent)
                    .padding(ToaLayout.Space.s4)
                    ToaRowDivider()
                    Toggle(isOn: $webSearch) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: "البحث في الويب").font(ToaFont.cairo(16, .semibold)).foregroundStyle(roles.textPrimary)
                            Text(verbatim: "يبحث تلقائيًا عند طلب أخبار أو معلومات حديثة (قد يستهلك رصيدًا إضافيًا)").font(ToaFont.plex(12.5)).foregroundStyle(roles.textSecondary)
                        }
                    }
                    .tint(ToaColor.accent)
                    .padding(ToaLayout.Space.s4)
                    ToaRowDivider()
                    Toggle(isOn: $appLockEnabled) {
                        Text(verbatim: "قفل التطبيق").font(ToaFont.cairo(16, .semibold)).foregroundStyle(roles.textPrimary)
                    }
                    .tint(ToaColor.accent)
                    .padding(ToaLayout.Space.s4)
                    ToaRowDivider()
                    Button {
                        showDeleteConfirm = true
                    } label: {
                        ToaListRow("حذف كل البيانات المحلية", subtitle: "المحادثات والمفاتيح المحلية فقط", icon: "trash")
                    }.buttonStyle(.plain)
                    ToaRowDivider()
                    Button { showAbout = true } label: {
                        ToaListRow("عن التطبيق", subtitle: "الإصدار والحقوق", icon: "info.circle")
                    }.buttonStyle(.plain)
                }.toaCard()
            }
            .padding(ToaLayout.Space.s4)
            .toaContentWidth()
        }
        .scrollDismissesKeyboard(.interactively)
            .toaPage()
        .sheet(isPresented: $showAbout) { AboutView() }
        .alert("حذف كل البيانات المحلية؟", isPresented: $showDeleteConfirm) {
            Button("حذف", role: .destructive) { deleteAllLocal() }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text(verbatim: "تُحذف المحادثات والمفاتيح المحلية من هذا الجهاز فقط. جلسات جهازي على الماك لا تُحذف.")
        }
        .onAppear { ProviderStore(context: context).seedBuiltInsIfNeeded() }
    }

    private func themeTitle(_ mode: ThemeMode) -> String {
        switch mode {
        case .system: return "حسب النظام"
        case .ivory: return "العاجي"
        case .charcoal: return "الفحمي"
        }
    }

    private func deleteAllLocal() {
        let context = self.context
        let providers = (try? context.fetch(FetchDescriptor<ProviderConfig>())) ?? []
        let keychain = KeychainStoreImpl()
        for provider in providers { try? keychain.delete(KeychainKey.provider(provider.id)) }
        try? keychain.delete(KeychainKey.agentPassword)
        for provider in providers { context.delete(provider) }
        for thread in (try? context.fetch(FetchDescriptor<ChatThread>())) ?? [] { context.delete(thread) }
        AttachmentFileStore.deleteAll()
        for settings in (try? context.fetch(FetchDescriptor<TransferSettings>())) ?? [] { context.delete(settings) }
        try? context.save()
        let defaults = UserDefaults.standard
        AgentEndpointStore.clear()
        for key in [AppSettings.agentServerURLKey, AppSettings.appLockEnabledKey, AppSettings.transferConsentKey, ThemeManager.storageKey, AppSettings.arabicReplyKey, AppSettings.webSearchKey] { defaults.removeObject(forKey: key) }
        UsageStore.shared.clear()
    }
}
