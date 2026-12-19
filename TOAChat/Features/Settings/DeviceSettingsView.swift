import SwiftUI
import SwiftData
import UIKit

struct DeviceSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme
    @State private var localEndpoints: [LocalEndpoint] = []
    @State private var tailscaleURL = ""
    @State private var openTunnelURL = ""
    @State private var activeMode: AgentEndpointMode = .local
    @State private var password = ""
    @State private var status: String?
    @State private var busy = false
    @State private var projects: [AgentProject] = []
    @State private var allProjects: [AgentProject] = []
    @State private var selectedProjectID: String?
    @State private var autoTransfer = true
    @State private var showConsent = false
    @State private var transferStatus: String?
    @State private var transferring = false
    @State private var showProjectPicker = false
    @State private var editingMode: AgentEndpointMode?
    @State private var draftURL = ""
    @State private var editingPassword = false
    @State private var draftPassword = ""
    @State private var testTask: Task<Void, Never>?
    @State private var testID = UUID()
    @State private var editingLocalID: UUID?
    @State private var editingLocalName = ""
    @State private var editingLocalURL = ""
    @State private var addingLocal = false
    private let keychain = KeychainStoreImpl()

    private var activeURL: String {
        url(for: activeMode)
    }

    private var resolvedLocal: LocalEndpoint? {
        LocalEndpointSelection.resolved(
            localEndpoints,
            currentIPv4: LocalNetworkInfo.currentIPv4(),
            lastWorkingURL: AgentEndpointStore.lastWorkingLocalURL()
        )
    }

    private func url(for mode: AgentEndpointMode) -> String {
        switch mode {
        case .local: return resolvedLocal?.url ?? ""
        case .tailscale: return tailscaleURL
        case .openTunnel: return openTunnelURL
        }
    }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        ScrollView {
            VStack(alignment: .leading, spacing: ToaLayout.Space.s4) {
                Text(verbatim: "جهازي").toaHeading()
                ToaSignature().frame(width: ToaLayout.signatureWidth)
                VStack(alignment: .leading, spacing: ToaLayout.Space.s3) {
                    Text(verbatim: "مسارات الاتصال").font(ToaFont.cairo(16, .bold)).foregroundStyle(roles.textPrimary)
                    HStack(spacing: ToaLayout.Space.s2) {
                        Text(verbatim: "المسار النشط").font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textSecondary)
                        Spacer()
                        Menu {
                            ForEach(AgentEndpointMode.allCases) { mode in
                                Button { selectMode(mode) } label: {
                                    if activeMode == mode {
                                        Label(modeTitle(mode), systemImage: "checkmark")
                                    } else {
                                        Text(verbatim: modeTitle(mode))
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(verbatim: modeTitle(activeMode))
                                    .font(ToaFont.cairo(14, .semibold))
                                    .foregroundStyle(roles.textPrimary)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(roles.textSecondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(roles.page))
                            .overlay(Capsule().strokeBorder(roles.border, lineWidth: 1))
                        }
                    }
                    localEndpointsSection(roles: roles)
                    endpointRow(title: "رابط Tailscale", mode: .tailscale, value: tailscaleURL, roles: roles)
                    endpointRow(title: "رابط OpenTunnel", mode: .openTunnel, value: openTunnelURL, roles: roles)
                    if editingPassword {
                        Text(verbatim: "كلمة السر").font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textSecondary)
                        SecureField("كلمة السر", text: $draftPassword)
                            .font(ToaFont.montserrat(15))
                            .padding(ToaLayout.Space.s3)
                            .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.card))
                            .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
                        if !draftPassword.isEmpty {
                            strengthView(for: draftPassword, roles: roles)
                        }
                    } else if password.isEmpty {
                        Text(verbatim: "كلمة السر").font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textSecondary)
                        Button("إضافة كلمة السر") {
                            draftPassword = ""
                            editingPassword = true
                        }
                        .buttonStyle(.toa(.secondary))
                    } else {
                        HStack(spacing: ToaLayout.Space.s3) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: "كلمة السر").font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textSecondary)
                                Text(verbatim: "••••••••••••••••")
                                    .font(ToaFont.montserrat(15, .semibold))
                                    .foregroundStyle(roles.textPrimary)
                                    .accessibilityLabel("كلمة السر مخفية")
                            }
                            Spacer(minLength: 4)
                            Button("تعديل") {
                                draftPassword = password
                                editingPassword = true
                            }
                            .buttonStyle(.toa(.secondary, small: true))
                        }
                        .padding(ToaLayout.Space.s3)
                        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.card))
                        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
                    }
                    HStack(spacing: ToaLayout.Space.s3) {
                        Button("حفظ") { save() }.buttonStyle(.toa(.primary))
                        Button("اختبار الاتصال") { testConnection() }.buttonStyle(.toa(.secondary)).disabled(busy)
                    }
                    if busy { CombinedLoader(label: "جارٍ الاتصال", size: .mini) }
                    if let status { Text(verbatim: status).font(ToaFont.plex(14)).foregroundStyle((status.contains("متصل") || status.contains("تم")) ? ToaColor.success : ToaColor.error) }
                }
                .padding(ToaLayout.Space.s4)
                .toaCard()
                if !activeURL.isEmpty {
                    securityCard(roles: roles)
                }
                VStack(alignment: .leading, spacing: ToaLayout.Space.s3) {
                    HStack(spacing: 6) {
                        Image(systemName: "network").font(.system(size: 14, weight: .semibold)).foregroundStyle(ToaColor.accent)
                        Text(verbatim: "ما هو OpenTunnel؟").font(ToaFont.cairo(15, .bold)).foregroundStyle(roles.textPrimary)
                    }
                    Text(verbatim: "هذه الصفحة تربط التطبيق بخدمة الوكيل على الماك عبر OpenTunnel. تقدر تسوّيها بنفسك من جهاز الماك: شغّل خدمة الوكيل، ثم فعّل الربط البعيد، والصق رابط HTTPS الناتج هنا مع كلمة السر.")
                        .font(ToaFont.plex(14))
                        .foregroundStyle(roles.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    wizardStep(1, title: "شغّل خدمة الوكيل على الماك", detail: "من تطبيق سطح المكتب، أو من الطرفية بأمر الخدمة (service start).", command: nil, roles: roles)
                    wizardStep(2, title: "فعّل الربط البعيد OpenTunnel", detail: "من Terminal على الماك شغّل الأمر التالي ووافق مرة واحدة، أو استخدم سكربت الإعداد المرفق في المشروع:", command: "pair --remote --yes", roles: roles)
                    wizardStep(3, title: "انسخ الرابط وكلمة السر", detail: "الرابط يبدأ بـ \u{2066}https://\u{2069}، وكلمة السر موجودة في ملف إعدادات الخدمة على الماك (\u{2066}service.json\u{2069}). لا تشاركهما.", command: nil, roles: roles)
                    wizardStep(4, title: "اربط التطبيق", detail: "اضغط «إضافة عنوان الخدمة»، الصق الرابط، أضف كلمة السر، اضغط حفظ ثم اختيار الاتصال. لخصوصية أعلى استخدم Tailscale بدل الرابط العام.", command: nil, roles: roles)

                    Text(verbatim: "بعد الاتصال تشتغل جلسات «جهازي» من أي مكان بدون فتح منافذ الراوتر، والرابط والسر مخفيان هنا للحفاظ على خصوصيتك.")
                        .font(ToaFont.plex(14))
                        .foregroundStyle(roles.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(ToaLayout.Space.s4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .toaCard()
                VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.text.magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(ToaColor.accent)
                        Text(verbatim: "سجل التشخيص").font(ToaFont.cairo(15, .bold)).foregroundStyle(roles.textPrimary)
                    }
                    Text(verbatim: "يحفظ آخر الأخطاء محليًا بدون روابط أو كلمات سر أو مفاتيح، ويساعد في تشخيص أي مشكلة.")
                        .font(ToaFont.plex(12.5))
                        .foregroundStyle(roles.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: ToaLayout.Space.s2) {
                        Button("نسخ التشخيص") {
                            UIPasteboard.general.string = DiagnosticsLog.exportText()
                            status = "تم نسخ سجل التشخيص."
                        }
                        .buttonStyle(.toa(.secondary, small: true))
                        Button("مسح السجل") {
                            DiagnosticsLog.clear()
                            status = "تم مسح سجل التشخيص."
                        }
                        .buttonStyle(.toa(.secondary, small: true))
                    }
                }
                .padding(ToaLayout.Space.s4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .toaCard()
                if !projects.isEmpty {
                    VStack(alignment: .leading, spacing: ToaLayout.Space.s3) {
                        Text(verbatim: "نقل المحادثات إلى الماك").font(ToaFont.cairo(16, .bold)).foregroundStyle(roles.textPrimary)
                        HStack {
                            Text(verbatim: "المشروع").font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textSecondary)
                            Spacer()
                            Button("تحديث المشاريع") {
                                if let url = URL(string: activeURL) { Task { await loadProjects(url: url, password: password) } }
                            }
                            .buttonStyle(.toa(.secondary, small: true))
                        }
                        Text(verbatim: "المشاريع الجديدة في الماك لا تظهر تلقائيًا؛ أضفها من «عرض جميع المجلدات» بعد فتح اختيار المشروع.")
                            .font(ToaFont.plex(12.5))
                            .foregroundStyle(roles.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let selected = projects.first(where: { $0.id == selectedProjectID }) {
                            Button { showProjectPicker = true } label: {
                                HStack(spacing: ToaLayout.Space.s2) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(verbatim: selected.displayName).font(ToaFont.plex(16, .semiBold)).foregroundStyle(roles.textPrimary)
                                        Text(verbatim: "\u{2066}\(selected.canonical)\u{2069}").font(ToaFont.montserrat(12.5)).foregroundStyle(roles.textSecondary).lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                    Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)).foregroundStyle(roles.textSecondary)
                                }
                                .padding(ToaLayout.Space.s3)
                                .contentShape(Rectangle())
                                .toaCard()
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button("اختيار المشروع") { showProjectPicker = true }.buttonStyle(.toa(.secondary))
                        }
                        Toggle(isOn: $autoTransfer) { Text(verbatim: "نقل المحادثات تلقائيًا عند اتصال الماك").font(ToaFont.cairo(15)).foregroundStyle(roles.textPrimary) }.tint(ToaColor.accent)
                        Button("تأكيد إعدادات النقل") { showConsent = true }.buttonStyle(.toa(.primary)).disabled(selectedProjectID == nil)
                        Button {
                            Task { await runTransferNow() }
                        } label: {
                            HStack(spacing: 6) {
                                if transferring { ProgressView().tint(ToaColor.accent) }
                                Text(verbatim: transferring ? "جارٍ النقل..." : "نقل المحادثات الآن")
                            }
                        }
                        .buttonStyle(.toa(.secondary))
                        .disabled(selectedProjectID == nil || transferring)
                        if let transferStatus {
                            Text(verbatim: transferStatus).font(ToaFont.plex(14)).foregroundStyle(transferStatus.contains("تم") ? ToaColor.success : ToaColor.error)
                        }
                        Text(verbatim: "لا يبدأ أي نقل قبل تأكيدك. النسخة المحلية تصبح للقراءة فقط بعد النقل، وأول رسالة متابعة ترسل السجل كاملًا للموديل على الماك.").font(ToaFont.plex(12.5)).foregroundStyle(roles.textSecondary)
                    }
                    .padding(ToaLayout.Space.s4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .toaCard()
                }
            }
            .padding(ToaLayout.Space.s4)
            .toaContentWidth()
        }
        .scrollDismissesKeyboard(.interactively)
            .toaPage()
        .navigationTitle("")
        .onDisappear {
            testTask?.cancel()
            busy = false
        }
        .onAppear {
            activeMode = AgentEndpointStore.activeMode()
            localEndpoints = AgentEndpointStore.localEndpoints(keychain: keychain)
            tailscaleURL = AgentEndpointStore.load(mode: .tailscale)
            openTunnelURL = AgentEndpointStore.load(mode: .openTunnel)
            password = (try? keychain.getString(KeychainKey.agentPassword)) ?? ""
            if let s = (try? modelContext.fetch(FetchDescriptor<TransferSettings>()))?.first {
                selectedProjectID = s.targetProjectID; autoTransfer = s.autoTransfer
            }
            if !activeURL.isEmpty, !password.isEmpty, projects.isEmpty, let url = URL(string: activeURL) {
                Task { await loadProjects(url: url, password: password) }
            }
        }
        .sheet(isPresented: $showProjectPicker) {
            ProjectPickerSheet(projects: $projects, allProjects: allProjects, selectedID: $selectedProjectID)
        }
        .alert("تأكيد النقل إلى الماك", isPresented: $showConsent) {
            Button("موافق، ابدأ") { confirmTransfer() }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text(verbatim: consentMessage())
        }
    }

    private func save() {
        if let editingMode {
            saveEndpoint(editingMode)
            if status == "أدخل عنوانًا صحيحًا." { return }
        }
        var newPassword = password
        if editingPassword {
            let trimmed = draftPassword.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                status = "أدخل كلمة السر أولًا."
                return
            }
            newPassword = trimmed
        }
        let passwordChanged = newPassword != password
        password = newPassword
        editingPassword = false
        if !password.isEmpty {
            try? keychain.setString(password, for: KeychainKey.agentPassword)
        }
        if passwordChanged || status == nil {
            NotificationCenter.default.post(name: AppSettings.agentEndpointDidChange, object: nil)
        }
        if password.isEmpty {
            status = "أضف كلمة السر أولًا."
        } else if PasswordStrength.evaluate(password) == .weak {
            status = "تم الحفظ، لكن كلمة السر ضعيفة. يفضّل 12 حرفًا مع أرقام ورموز."
        } else {
            status = "تم حفظ الإعدادات."
        }
    }

    @ViewBuilder
    private func localEndpointsSection(roles: ToaRoles) -> some View {
        VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
            Text(verbatim: "عناوين الشبكة المحلية")
                .font(ToaFont.cairo(14, .semibold))
                .foregroundStyle(roles.textSecondary)
            Text(verbatim: "أضف عنوان الماك في كل شبكة (مثل البيت والراوتر المتنقل). يختار التطبيق العنوان المطابق لشبكة الآيفون تلقائيًا، ويجرّب الباقي إذا ما وصل. مع Tailscale على الراوتر اختر الشبكة المحلية، ولا تحتاج تشغيل Tailscale على الماك.")
                .font(ToaFont.plex(12.5))
                .foregroundStyle(roles.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 2)
            ForEach(localEndpoints) { endpoint in
                if editingLocalID == endpoint.id {
                    localEditor(roles: roles)
                } else {
                    HStack(spacing: ToaLayout.Space.s2) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(verbatim: endpoint.name)
                                    .font(ToaFont.cairo(14, .semibold))
                                    .foregroundStyle(roles.textPrimary)
                                if activeMode == .local, resolvedLocal?.id == endpoint.id {
                                    Text(verbatim: "المطابق الآن")
                                        .font(ToaFont.cairo(12.5, .semibold))
                                        .foregroundStyle(ToaColor.brandIvory)
                                        .padding(.horizontal, 7).padding(.vertical, 2)
                                        .background(Capsule().fill(ToaColor.brandUiGreen))
                                }
                            }
                            Text(verbatim: endpoint.networkLabel ?? "شبكة محلية")
                                .font(ToaFont.montserrat(12.5))
                                .foregroundStyle(roles.textSecondary)
                                .environment(\.layoutDirection, .leftToRight)
                            Text(verbatim: endpoint.url)
                                .font(ToaFont.montserrat(12.5))
                                .foregroundStyle(roles.textSecondary)
                                .lineLimit(1)
                                .environment(\.layoutDirection, .leftToRight)
                        }
                        Spacer(minLength: 4)
                        Button("تعديل") {
                            editingLocalID = endpoint.id
                            editingLocalName = endpoint.name
                            editingLocalURL = endpoint.url
                            addingLocal = false
                        }
                        .buttonStyle(.toa(.secondary, small: true))
                        Button(role: .destructive) {
                            deleteLocalEndpoint(endpoint)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(ToaColor.error)
                        .frame(width: 34, height: 34)
                        .accessibilityLabel("حذف \(endpoint.name)")
                    }
                    .padding(ToaLayout.Space.s3)
                    .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.card))
                    .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
                }
            }
            if addingLocal {
                localEditor(roles: roles)
            } else {
                Button("إضافة شبكة محلية", systemImage: "plus") {
                    addingLocal = true
                    editingLocalID = nil
                    editingLocalName = ""
                    editingLocalURL = ""
                }
                .buttonStyle(.toa(.secondary, small: true))
            }
        }
    }

    private func localEditor(roles: ToaRoles) -> some View {
        VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
            TextField("اسم الشبكة (مثل البيت أو المتنقل)", text: $editingLocalName)
                .font(ToaFont.cairo(15))
                .foregroundStyle(roles.textPrimary)
                .padding(ToaLayout.Space.s3)
                .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.card))
                .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
            TextField(
                "",
                text: $editingLocalURL,
                prompt: Text(verbatim: "http://192.168.1.50:49374")
                    .foregroundStyle(roles.textSecondary)
            )
            .font(ToaFont.montserrat(15))
            .foregroundStyle(roles.textPrimary)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(ToaLayout.Space.s3)
            .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.card))
            .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
            HStack(spacing: ToaLayout.Space.s2) {
                Button("حفظ") { saveLocalEndpoint() }.buttonStyle(.toa(.primary, small: true))
                Button("إلغاء") { resetLocalEditor() }.buttonStyle(.toa(.secondary, small: true))
            }
        }
        .padding(ToaLayout.Space.s3)
        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.card))
        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
    }

    private func saveLocalEndpoint() {
        let name = editingLocalName.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = editingLocalURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: raw), AgentServerClient.isAllowedServerURL(url), LocalAddressRules.isLocalHost(url.host ?? "") else {
            status = "أدخل عنوان شبكة محلية صحيحًا."
            return
        }
        let endpointName = name.isEmpty ? "الشبكة المحلية" : name
        if let id = editingLocalID, let index = localEndpoints.firstIndex(where: { $0.id == id }) {
            localEndpoints[index].name = endpointName
            localEndpoints[index].url = raw
        } else {
            localEndpoints.append(LocalEndpoint(name: endpointName, url: raw))
        }
        do {
            try AgentEndpointStore.saveLocalEndpoints(localEndpoints, keychain: keychain)
            status = "تم حفظ الشبكة المحلية."
            resetLocalEditor()
            if activeMode == .local, !password.isEmpty, let target = URL(string: activeURL) {
                Task { await loadProjects(url: target, password: password) }
            }
        } catch {
            status = "تعذّر حفظ الشبكة المحلية."
        }
    }

    private func deleteLocalEndpoint(_ endpoint: LocalEndpoint) {
        localEndpoints.removeAll { $0.id == endpoint.id }
        try? AgentEndpointStore.saveLocalEndpoints(localEndpoints, keychain: keychain)
        if editingLocalID == endpoint.id { resetLocalEditor() }
        status = "تم حذف الشبكة المحلية."
    }

    private func resetLocalEditor() {
        editingLocalID = nil
        editingLocalName = ""
        editingLocalURL = ""
        addingLocal = false
    }

    @ViewBuilder
    private func endpointRow(title: String, mode: AgentEndpointMode, value: String, roles: ToaRoles) -> some View {
        VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
            if editingMode == mode {
                Text(verbatim: title).font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textSecondary)
                TextField(
                    "",
                    text: $draftURL,
                    prompt: Text(verbatim: "https://")
                        .foregroundStyle(roles.textSecondary)
                )
                    .font(ToaFont.montserrat(15)).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(ToaLayout.Space.s3)
                    .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.card))
                    .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
                HStack(spacing: ToaLayout.Space.s2) {
                    Button("حفظ") { saveEndpoint(mode) }.buttonStyle(.toa(.primary, small: true))
                    Button("إلغاء") { editingMode = nil }.buttonStyle(.toa(.secondary, small: true))
                }
            } else {
                HStack(spacing: ToaLayout.Space.s3) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(verbatim: title).font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textSecondary)
                            if activeMode == mode, !value.isEmpty {
                                Text(verbatim: "النشط")
                                    .font(ToaFont.cairo(12.5, .semibold))
                                    .foregroundStyle(ToaColor.brandIvory)
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(Capsule().fill(ToaColor.brandUiGreen))
                            }
                        }
                        if value.isEmpty {
                            Text(verbatim: "غير محدد").font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary)
                        } else {
                            Text(verbatim: "••••••••••••••••••••••••")
                                .font(ToaFont.montserrat(15, .semibold))
                                .foregroundStyle(roles.textPrimary)
                                .accessibilityLabel("\(title) مخفي")
                        }
                    }
                    Spacer(minLength: 4)
                    Button(value.isEmpty ? "إضافة" : "تعديل") {
                        draftURL = value
                        editingMode = mode
                    }
                    .buttonStyle(.toa(.secondary, small: true))
                }
                .padding(ToaLayout.Space.s3)
                .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.card))
                .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
            }
        }
    }

    private func modeTitle(_ mode: AgentEndpointMode) -> String {
        switch mode {
        case .local: return "الشبكة المحلية"
        case .tailscale: return "Tailscale (خاص)"
        case .openTunnel: return "OpenTunnel (عام)"
        }
    }

    private func selectMode(_ mode: AgentEndpointMode) {
        let value = url(for: mode)
        guard !value.isEmpty else {
            status = "أضف رابط \(mode.title) أولًا."
            return
        }
        activeMode = mode
        AgentEndpointStore.setActiveMode(mode)
        status = "المسار النشط: \(mode.title)."
        if !password.isEmpty, let target = URL(string: value) {
            Task { await loadProjects(url: target, password: password) }
        }
    }

    private func saveEndpoint(_ mode: AgentEndpointMode) {
        let trimmed = draftURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), AgentServerClient.isAllowedServerURL(url) else {
            status = "أدخل عنوانًا صحيحًا (HTTPS أو عنوان محلي)."
            return
        }
        let wasActiveEmpty = activeURL.isEmpty
        switch mode {
        case .local: break
        case .tailscale: tailscaleURL = trimmed
        case .openTunnel: openTunnelURL = trimmed
        }
        AgentEndpointStore.save(trimmed, mode: mode)
        editingMode = nil
        if wasActiveEmpty || mode == activeMode {
            activeMode = mode
            AgentEndpointStore.setActiveMode(mode)
        }
        status = "تم حفظ رابط \(mode.title)."
        if mode == activeMode, !password.isEmpty, let target = URL(string: trimmed) {
            Task { await loadProjects(url: target, password: password) }
        }
    }

    private func strengthView(for value: String, roles: ToaRoles) -> some View {
        let strength = PasswordStrength.evaluate(value)
        let color: Color = strength == .strong ? ToaColor.success : (strength == .medium ? ToaColor.warning : ToaColor.error)
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "قوة كلمة السر: \(strength.title)")
                .font(ToaFont.plex(12.5, .semiBold))
                .foregroundStyle(color)
            if strength != .strong {
                Text(verbatim: "يفضل 12 حرفًا على الأقل مع أرقام ورموز.")
                    .font(ToaFont.plex(12.5))
                    .foregroundStyle(roles.textSecondary)
            }
        }
    }

    private func securityCard(roles: ToaRoles) -> some View {
        let active = URL(string: activeURL)
        let host = active?.host?.lowercased() ?? ""
        let isTailscale = host.hasSuffix(".ts.net") || host.hasPrefix("100.") || host.hasPrefix("fd7a:")
        let isLocal = LocalAddressRules.isLocalHost(host)
        let isPublicTunnel = host.contains("opentunnel") || host.contains("ngrok") || host.contains("trycloudflare") || host.contains("loca.lt")
        let isEncryptedLocal = isLocal && active?.scheme?.lowercased() == "https"
        let icon: String
        let title: String
        let detail: String
        let tint: Color
        if isTailscale {
            icon = "lock.shield.fill"
            title = "اتصال خاص عبر Tailscale"
            detail = "الاتصال داخل شبكتك الخاصة ومشفّر. حافظ على قفل شاشة الآيفون والماك وعلى حساب Tailscale."
            tint = ToaColor.success
        } else if isPublicTunnel {
            icon = "exclamationmark.shield"
            title = "اتصال عبر OpenTunnel العام"
            detail = "الرابط عام لكنه محمي بكلمة السر. استخدم كلمة سر قوية، ولا تشارك الرابط، ولخصوصية أعلى انتقل إلى الشبكة المحلية أو Tailscale."
            tint = ToaColor.warning
        } else if isLocal {
            icon = isEncryptedLocal ? "lock.shield.fill" : "exclamationmark.shield"
            title = isEncryptedLocal ? "اتصال محلي مشفّر" : "اتصال عبر الشبكة المحلية"
            detail = isEncryptedLocal
                ? "اتصال مباشر داخل شبكتك المحلية عبر HTTPS."
                : "اتصال مباشر داخل شبكتك المحلية عبر http غير مشفّر. استخدمه على شبكة موثوقة فقط، أو استخدم HTTPS محلي."
            tint = isEncryptedLocal ? ToaColor.success : ToaColor.warning
        } else {
            icon = "exclamationmark.shield"
            title = "اتصال HTTPS مشفّر"
            detail = "تأكد من كلمة سر قوية وأن العنوان خاص بك. لا تشارك بيانات الاتصال."
            tint = roles.textSecondary
        }
        return VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(tint)
                Text(verbatim: "أمان الاتصال").font(ToaFont.cairo(15, .bold)).foregroundStyle(roles.textPrimary)
                Spacer(minLength: 4)
                Text(verbatim: title).font(ToaFont.cairo(12.5, .semibold)).foregroundStyle(tint)
            }
            Text(verbatim: detail)
                .font(ToaFont.plex(14))
                .foregroundStyle(roles.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(ToaLayout.Space.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .toaCard()
    }

    private func wizardStep(_ number: Int, title: String, detail: String, command: String?, roles: ToaRoles) -> some View {
        HStack(alignment: .top, spacing: ToaLayout.Space.s2) {
            Text(verbatim: "\(number)")
                .font(ToaFont.cairo(12.5, .bold))
                .foregroundStyle(ToaColor.brandIvory)
                .frame(width: 24, height: 24)
                .background(Circle().fill(ToaColor.brandUiGreen))
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: title).font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textPrimary)
                Text(verbatim: detail)
                    .font(ToaFont.plex(12.5))
                    .foregroundStyle(roles.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let command {
                    HStack(spacing: ToaLayout.Space.s2) {
                        Text(verbatim: command)
                            .font(ToaFont.mono(13.5))
                            .foregroundStyle(roles.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(roles.card))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
                        Button {
                            UIPasteboard.general.string = command
                            status = "تم نسخ الأمر."
                        } label: {
                            Label("نسخ", systemImage: "doc.on.doc")
                                .font(ToaFont.cairo(14, .semibold))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(ToaColor.accent)
                    }
                }
            }
        }
    }

    private func testConnection() {
        let mode = activeMode
        let candidates: [String]
        if mode == .local {
            candidates = AgentEndpointStore.connectionCandidateURLs()
        } else {
            candidates = activeURL.isEmpty ? [] : [activeURL]
        }
        guard !candidates.isEmpty else {
            status = "أضف رابط الخدمة أولًا."
            return
        }
        guard candidates.allSatisfy({ raw in
            guard let url = URL(string: raw) else { return false }
            return AgentServerClient.isAllowedServerURL(url)
        }) else {
            status = "أدخل عنوانًا صحيحًا (HTTPS أو عنوان محلي)."
            return
        }
        let passwordSnapshot = password
        let myID = UUID()
        testID = myID
        testTask?.cancel()
        busy = true; status = nil
        testTask = Task {
            defer { if testID == myID { busy = false } }
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 8
            configuration.timeoutIntervalForResource = 12
            configuration.waitsForConnectivity = false
            let shortSession = URLSession(configuration: configuration)
            var lastError: Error?
            for raw in candidates {
                if Task.isCancelled || testID != myID { return }
                guard let url = URL(string: raw) else { continue }
                if mode == .local {
                    let reachable = await AgentEndpointProbe.isReachable(url: url, password: passwordSnapshot)
                    if !reachable { continue }
                }
                do {
                    let client = try AgentServerClient(baseURL: url, password: passwordSnapshot, session: shortSession)
                    let info = try await client.serverInfo()
                    guard testID == myID else { return }
                    if mode == .local || AgentEndpointStore.inferredMode(for: raw) == .local {
                        AgentEndpointStore.rememberWorkingLocalURL(raw)
                        localEndpoints = AgentEndpointStore.localEndpoints(keychain: keychain)
                    }
                    status = "متصل عبر \(modeTitle(mode)) — الإصدار \(info.version)"
                    await loadProjects(url: url, password: passwordSnapshot)
                    return
                } catch {
                    lastError = error
                }
            }
            guard testID == myID else { return }
            if let error = lastError as? AgentClientError {
                switch error {
                case .unauthorized:
                    status = "كلمة السر غير صحيحة."
                case .invalidURL:
                    status = "أدخل عنوانًا صحيحًا (HTTPS أو عنوان محلي)."
                case .incompatibleVersion(let v):
                    status = "إصدار غير متوافق (\(v)). المطلوب \(AgentServerClient.supportedVersion)."
                case .network:
                    DiagnosticsLog.record(category: "اتصال", message: "فشل الاتصال عبر \(mode.title)")
                    status = mode.networkFailureHint
                default:
                    DiagnosticsLog.record(category: "اتصال", message: error.errorDescription ?? "")
                    status = error.errorDescription ?? "تعذّر الاتصال."
                }
            } else {
                DiagnosticsLog.record(category: "اتصال", message: "فشل الاتصال عبر \(mode.title)")
                status = mode.networkFailureHint
            }
        }
    }
}

extension DeviceSettingsView {
    @MainActor private func loadProjects(url: URL, password: String) async {
        do {
            let client = try AgentServerClient(baseURL: url, password: password)
            let all = try await client.projects()
            let legacy = try? await client.legacyVisibleProjectIDs()
            let synced = ProjectCatalog.visibleProjects(all: all, legacyIDs: legacy)
            allProjects = all
            projects = synced
            let fallbackID = synced.first(where: { $0.canonical.hasSuffix("/Default Project") })?.id ?? synced.first?.id
            if let stored = (try? modelContext.fetch(FetchDescriptor<TransferSettings>()))?.first,
               stored.hasConfirmedConsent,
               let targetID = stored.targetProjectID,
               !synced.isEmpty,
               !synced.contains(where: { $0.id == targetID }) {
                stored.hasConfirmedConsent = false
                try? modelContext.save()
                selectedProjectID = fallbackID
                transferStatus = "المشروع السابق لم يعد متاحًا. اختر المشروع ثم اضغط تأكيد إعدادات النقل."
            } else if selectedProjectID == nil || !synced.contains(where: { $0.id == selectedProjectID }) {
                selectedProjectID = fallbackID
            }
        } catch {
            DiagnosticsLog.record(category: "المشاريع", message: (error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            status = (error as? LocalizedError)?.errorDescription ?? "تعذّر تحميل المشاريع."
        }
    }

    @MainActor private func consentMessage() -> String {
        let count = ((try? modelContext.fetch(FetchDescriptor<ChatThread>())) ?? []).filter { TransferPayloadBuilder.isEligible($0) }.count
        let project = projects.first { $0.id == selectedProjectID }
        let path = project?.canonical ?? ""
        return "المشروع: \(project?.displayName ?? "") \(path). عدد المحادثات المؤهلة: \(count). بعد النقل تصبح النسخة المحلية للقراءة فقط وتحتاج المتابعة إلى اتصال الماك، وأول رسالة متابعة ترسل السجل كاملًا للموديل على الماك."
    }

    @MainActor private func confirmTransfer() {
        guard let project = projects.first(where: { $0.id == selectedProjectID }) else { return }
        let coordinator = TransferCoordinator(context: modelContext)
        coordinator.confirmConsent(project: project, autoTransfer: autoTransfer)
        status = "تم اعتماد إعدادات النقل."
        Task { await runTransferNow() }
    }

    @MainActor private func runTransferNow() async {
        guard let url = URL(string: activeURL), AgentServerClient.isAllowedServerURL(url), !password.isEmpty else {
            transferStatus = "تأكد من عنوان الخدمة وكلمة السر أولًا."
            return
        }
        let settings = (try? modelContext.fetch(FetchDescriptor<TransferSettings>()))?.first
        guard let settings, settings.hasConfirmedConsent, settings.targetProjectID != nil else {
            transferStatus = "اضغط تأكيد إعدادات النقل أولًا."
            return
        }
        guard let selectedID = selectedProjectID, let selectedProject = projects.first(where: { $0.id == selectedID }) else {
            transferStatus = "اختر مشروعًا من القائمة أولًا."
            return
        }
        guard settings.targetProjectID == selectedID, settings.targetProjectPath == selectedProject.canonical else {
            transferStatus = "المشروع المختار مختلف عن المشروع المؤكد. اضغط تأكيد إعدادات النقل أولًا."
            return
        }
        guard let client = try? AgentServerClient(baseURL: url, password: password) else { return }
        transferring = true
        transferStatus = "جارٍ النقل..."
        defer { transferring = false }
        for t in ((try? modelContext.fetch(FetchDescriptor<ChatThread>())) ?? []) where t.transferState == .failed {
            t.transferState = .local; t.attemptCount = 0; t.transferError = nil
        }
        try? modelContext.save()
        let coordinator = TransferCoordinator(context: modelContext, client: client)
        await coordinator.enqueueEligible()
        let threads = (try? modelContext.fetch(FetchDescriptor<ChatThread>())) ?? []
        let transferred = threads.filter { $0.transferState == .transferred }.count
        let failed = threads.filter { $0.transferState == .failed }.count
        let excludedCount = threads.filter { $0.transferExcluded }.count
        if failed > 0 {
            let firstError = threads.first(where: { $0.transferState == .failed })?.transferError ?? "سبب غير معروف"
            transferStatus = "تم نقل \(transferred) محادثة، وفشل \(failed): \(firstError)"
        } else if transferred > 0 {
            transferStatus = "تم نقل \(transferred) محادثة إلى الماك."
        } else {
            transferStatus = "لا توجد محادثات مؤهلة للنقل الآن (المستثنى: \(excludedCount))."
        }
    }
}
