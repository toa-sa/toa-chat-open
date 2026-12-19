import SwiftUI
import SwiftData

struct ServicesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme
    @Query(sort: \ProviderConfig.createdAt) private var providers: [ProviderConfig]
    @State private var editing: ProviderConfig?
    @State private var showAdd = false
    @State private var errorMessage: String?

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        ScrollView {
            VStack(alignment: .leading, spacing: ToaLayout.Space.s4) {
                HStack {
                    Text(verbatim: "الخدمات").toaHeading()
                    Spacer()
                    Button("إضافة مزوّد", systemImage: "plus") { showAdd = true }
                        .buttonStyle(.toa(.primary, small: true))
                }
                ToaSignature().frame(width: ToaLayout.signatureWidth)
                if let errorMessage {
                    Text(verbatim: errorMessage).font(ToaFont.plex(14)).foregroundStyle(ToaColor.error)
                }
                VStack(spacing: 0) {
                    ForEach(Array(providers.enumerated()), id: \.element.id) { index, provider in
                        Button {
                            editing = provider
                        } label: {
                            ToaListRow(provider.name, subtitle: provider.baseURL, icon: "network") {
                                Text(verbatim: ProviderStore.effectiveDefaultModelID(for: provider) ?? provider.defaultModelID ?? "اختر موديلًا")
                                    .font(ToaFont.montserrat(12.5)).foregroundStyle(roles.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                        if index < providers.count - 1 { ToaRowDivider() }
                    }
                }
                .toaCard()
                Text(verbatim: "المفاتيح محفوظة في Keychain على هذا الجهاز فقط.")
                    .font(ToaFont.plex(12.5)).foregroundStyle(roles.textSecondary)
            }
            .padding(ToaLayout.Space.s4)
            .toaContentWidth()
        }
        .scrollDismissesKeyboard(.interactively)
            .toaPage()
        .navigationTitle("")
        .onAppear { ProviderStore(context: context).seedBuiltInsIfNeeded() }
        .sheet(item: $editing) { provider in
            ProviderEditorView(provider: provider)
        }
        .sheet(isPresented: $showAdd) { ProviderEditorView(provider: nil) }
    }
}

struct ProviderEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme
    let provider: ProviderConfig?
    @State private var name = ""
    @State private var baseURL = ""
    @State private var apiKey = ""
    @State private var models: [RemoteModel] = []
    @State private var defaultModelID: String = ""
    @State private var busy = false
    @State private var message: String?
    @State private var manualModelID = ""

    private var store: ProviderStore { ProviderStore(context: context) }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ToaLayout.Space.s4) {
                    if provider == nil {
                        field("الاسم", text: $name)
                        field("عنوان الخدمة (HTTPS)", text: $baseURL, ltr: true)
                    } else {
                        Text(verbatim: provider?.name ?? "").font(ToaFont.cairo(20, .bold)).foregroundStyle(roles.textPrimary)
                    }
                    secureField("المفتاح", text: $apiKey)
                    if let provider, provider.isBuiltIn {
                        Text(verbatim: "عنوان الخدمة ثابت.").font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary)
                    }
                    HStack(spacing: ToaLayout.Space.s3) {
                        Button("حفظ") { save() }.buttonStyle(.toa(.primary))
                        Button("جلب الموديلات") { fetchModels() }.buttonStyle(.toa(.secondary))
                            .disabled(busy)
                        if let provider, !provider.isBuiltIn {
                            Button("حذف") { delete(provider) }.buttonStyle(.toa(.danger))
                        }
                    }
                    if busy { CombinedLoader(label: "جارٍ العمل", size: .mini) }
                    if let message, !message.isEmpty {
                        Text(verbatim: message).font(ToaFont.plex(14)).foregroundStyle(ToaColor.error)
                    }
                    if !models.isEmpty {
                        Text(verbatim: "الموديل الافتراضي").font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textSecondary)
                        Picker("الموديل الافتراضي", selection: $defaultModelID) {
                            Text(verbatim: "غير محدد").tag("")
                            ForEach(models, id: \.id) { m in Text(verbatim: m.name ?? m.id).tag(m.id) }
                        }
                        .pickerStyle(.menu).tint(ToaColor.accent)
                    }
                    HStack {
                        field("إضافة موديل يدويًا", text: $manualModelID, ltr: true)
                        Button("إضافة") { addManualModel() }.buttonStyle(.toa(.secondary, small: true))
                    }
                }
                .padding(ToaLayout.Space.s4)
                .toaContentWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .toaPage()
            .navigationTitle(provider == nil ? "مزوّد جديد" : "تعديل المزوّد")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("تم") { dismiss() }.buttonStyle(.plain).foregroundStyle(ToaColor.accent) } }
            .onAppear { load() }
        }
        .toaTheme(scheme == .dark ? .charcoal : .ivory)
    }

    private func field(_ title: String, text: Binding<String>, ltr: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).font(ToaFont.cairo(14, .semibold)).foregroundStyle(ToaRoles(dark: toaDark).textSecondary)
            TextField(title, text: text)
                .font(ltr ? ToaFont.montserrat(15) : ToaFont.plex(16))
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(ToaLayout.Space.s3)
                .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(ToaRoles(dark: toaDark).card))
                .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(ToaRoles(dark: toaDark).border, lineWidth: 1))
        }
    }

    private func secureField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).font(ToaFont.cairo(14, .semibold)).foregroundStyle(ToaRoles(dark: toaDark).textSecondary)
            SecureField(title, text: text)
                .font(ToaFont.montserrat(15))
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(ToaLayout.Space.s3)
                .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(ToaRoles(dark: toaDark).card))
                .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(ToaRoles(dark: toaDark).border, lineWidth: 1))
        }
    }

    private func load() {
        guard let provider else { return }
        name = provider.name
        baseURL = provider.baseURL
        apiKey = store.apiKey(for: provider.id)
        models = provider.decodedModels()
        defaultModelID = ProviderStore.effectiveDefaultModelID(for: provider) ?? ""
    }

    private func save() {
        message = nil
        if let provider {
            if !apiKey.isEmpty { try? store.setAPIKey(apiKey, for: provider.id) }
            provider.defaultModelID = defaultModelID.isEmpty ? provider.defaultModelID : defaultModelID
            if !models.isEmpty { provider.setModels(models) }
            try? context.save()
            dismiss()
        } else {
            guard !name.trimmingCharacters(in: .whitespaces).isEmpty, ProviderStore.isValidBaseURL(baseURL) else {
                message = "اكتب اسمًا وعنوان خدمة HTTPS صحيح."
                return
            }
            do {
                let p = try store.addCustom(name: name, baseURL: baseURL, apiKey: apiKey, models: models)
                p.defaultModelID = defaultModelID.isEmpty ? models.first?.id : defaultModelID
                try? context.save()
                dismiss()
            } catch { message = (error as? LocalizedError)?.errorDescription ?? "تعذّر الحفظ." }
        }
    }

    private func fetchModels() {
        guard let provider else {
            guard ProviderStore.isValidBaseURL(baseURL) else { message = "عنوان الخدمة غير صالح."; return }
            Task {
                busy = true; defer { busy = false }
                do {
                    let url = URL(string: baseURL)!
                    models = try await ChatCompletionsClient().fetchModels(baseURL: url, apiKey: apiKey)
                    if defaultModelID.isEmpty { defaultModelID = models.first?.id ?? "" }
                    if models.isEmpty { message = "لم ترجع الخدمة موديلات. أضف موديلًا يدويًا." }
                } catch { message = (error as? LocalizedError)?.errorDescription ?? "تعذّر الجلب." }
            }
            return
        }
        if !apiKey.isEmpty { try? store.setAPIKey(apiKey, for: provider.id) }
        Task {
            busy = true; defer { busy = false }
            do {
                models = try await store.refreshModels(for: provider)
                if defaultModelID.isEmpty { defaultModelID = models.first?.id ?? "" }
                if models.isEmpty { message = "لم ترجع الخدمة موديلات. أضف موديلًا يدويًا." }
            } catch { message = (error as? LocalizedError)?.errorDescription ?? "تعذّر الجلب." }
        }
    }

    private func addManualModel() {
        let id = manualModelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, !models.contains(where: { $0.id == id }) else { return }
        models.append(RemoteModel(id: id, name: nil))
        manualModelID = ""
        if defaultModelID.isEmpty { defaultModelID = id }
    }

    private func delete(_ provider: ProviderConfig) {
        do { try store.delete(providerID: provider.id); dismiss() }
        catch { message = "لا يمكن الحذف الآن: هناك محادثة جارية." }
    }
}
