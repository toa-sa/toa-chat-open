import SwiftUI

private struct VisibleModelGroup: Identifiable {
    let id: String
    let title: String
    let items: [VisibleModelInfo]
}

struct VisibleModelsSheet: View {
    let model: DashboardModel
    let configPath: String
    let session: URLSession

    @Environment(\.dismiss) private var dismiss
    @State private var phase: Phase = .loading
    @State private var catalog: [VisibleModelInfo] = []
    @State private var selected: Set<String> = []
    @State private var originalSelected: Set<String> = []
    @State private var expandedGroups: Set<String> = []
    @State private var query = ""
    @State private var configDirectory: String?
    @State private var warning: String?
    @State private var saveError: String?
    @State private var needsRewrite = false
    @State private var saving = false
    @State private var showDiscardConfirm = false

    private enum Phase: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    init(model: DashboardModel, configPath: String = ServiceTool.configPath, session: URLSession = .shared) {
        self.model = model
        self.configPath = configPath
        self.session = session
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            switch phase {
            case .loading:
                loadingState
            case .failed(let message):
                errorState(message)
            case .loaded:
                tools
                if let warning, !warning.isEmpty { warningBanner(warning) }
                if let saveError, !saveError.isEmpty { errorBanner(saveError) }
                list
            }
            footer
        }
        .padding(ToaLayout.Space.s5)
        .frame(width: 680, height: 610)
        .toaPage()
        .environment(\.toaDark, .green)
        // استثناء الماك الموثّق في هوية TOA v3.1: تطبيق عربي أساس لغته إنجليزية يثبّت اتجاه الجذر فقط.
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.light)
        .task { await load() }
        .alert("إلغاء التغييرات؟", isPresented: $showDiscardConfirm) {
            Button("إلغاء التغييرات", role: .destructive) { dismiss() }
            Button("متابعة التحرير", role: .cancel) {}
        } message: {
            Text(verbatim: "لديك تغييرات غير محفوظة على الموديلات الظاهرة.")
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(ToaPalette.goldInk)
                    Text(verbatim: "الموديلات الظاهرة في التطبيق")
                        .font(DashboardFonts.cairo(20, .bold))
                        .foregroundStyle(ToaPalette.brandGreen)
                }
                Text(verbatim: "اختر الموديلات التي تظهر في «جهازي» على الآيفون. الاختيار يُطبَّق عند اتصال التطبيق بالماك.")
                    .font(DashboardFonts.secondary)
                    .foregroundStyle(ToaPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if phase == .loaded {
                ToaBadge("ظاهر الآن: \(selected.count) موديل", status: .active)
            }
        }
    }

    private var loadingState: some View {
        VStack(spacing: 10) {
            Spacer()
            ProgressView().controlSize(.small).tint(ToaPalette.brandGreen)
            Text(verbatim: "جارٍ تحميل الموديلات من خدمة الماك...")
                .font(DashboardFonts.body)
                .foregroundStyle(ToaPalette.secondaryText)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 22))
                .foregroundStyle(ToaPalette.error)
            Text(verbatim: message)
                .font(DashboardFonts.body)
                .foregroundStyle(ToaPalette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("إعادة المحاولة") { Task { await load() } }
                .buttonStyle(.toa(.secondary, small: true))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 30)
    }

    private var filteredKeys: [String] {
        filteredModels.map(\.key)
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ToaPalette.secondaryText)
                TextField("", text: $query, prompt: Text(verbatim: "ابحث عن موديل أو مزوّد بالاسم").foregroundStyle(ToaPalette.secondaryText))
                    .textFieldStyle(.plain)
                    .font(DashboardFonts.body)
                    .foregroundStyle(ToaPalette.ink)
                    .accessibilityLabel("البحث عن موديل")
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(ToaPalette.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("مسح البحث")
                }
            }
            .padding(.horizontal, ToaLayout.Space.s3)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(ToaPalette.card))
            .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(ToaPalette.border, lineWidth: 1))

            HStack(spacing: 8) {
                Button {
                    selected.formUnion(filteredKeys)
                } label: {
                    Label("تحديد الكل", systemImage: "checkmark.square")
                }
                .buttonStyle(.toa(.secondary, small: true))
                .disabled(filteredModels.isEmpty)

                Button {
                    selected.subtract(filteredKeys)
                } label: {
                    Label("إلغاء الكل", systemImage: "square")
                }
                .buttonStyle(.toa(.secondary, small: true))
                .disabled(filteredModels.isEmpty)

                Button {
                    invertFilteredSelection()
                } label: {
                    Label("عكس التحديد", systemImage: "arrow.left.arrow.right")
                }
                .buttonStyle(.toa(.secondary, small: true))
                .disabled(filteredModels.isEmpty)

                Spacer(minLength: 6)
                Text(verbatim: "المحدد \(selected.count) من \(catalog.count)")
                    .font(DashboardFonts.secondary)
                    .foregroundStyle(ToaPalette.secondaryText)
            }
        }
    }

    private func invertFilteredSelection() {
        for key in filteredKeys {
            if selected.contains(key) { selected.remove(key) } else { selected.insert(key) }
        }
    }

    private func warningBanner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: ToaLayout.Space.s2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(ToaPalette.warning)
            Text(verbatim: text)
                .font(DashboardFonts.secondaryStrong)
                .foregroundStyle(ToaPalette.warningText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(ToaPalette.warningSoft))
        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(ToaPalette.warningBorder, lineWidth: 1))
    }

    private func errorBanner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: ToaLayout.Space.s2) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(ToaPalette.error)
            Text(verbatim: text)
                .font(DashboardFonts.secondaryStrong)
                .foregroundStyle(ToaPalette.error)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(ToaPalette.errorSoft))
        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(ToaPalette.errorBorder, lineWidth: 1))
    }

    private var filteredModels: [VisibleModelInfo] {
        catalog.filter { VisibleModelsStore.matches(query: query, model: $0) }
    }

    private var groups: [VisibleModelGroup] {
        var order: [String] = []
        var titles: [String: String] = [:]
        var buckets: [String: [VisibleModelInfo]] = [:]
        for item in filteredModels {
            if buckets[item.groupID] == nil {
                order.append(item.groupID)
                titles[item.groupID] = item.groupTitle
            }
            buckets[item.groupID, default: []].append(item)
        }
        let sorted = order.sorted { a, b in
            let al = a == "local", bl = b == "local"
            if al != bl { return al }
            return (titles[a] ?? a).localizedCaseInsensitiveCompare(titles[b] ?? b) == .orderedAscending
        }
        return sorted.map { id in
            VisibleModelGroup(id: id, title: titles[id] ?? id, items: buckets[id] ?? [])
        }
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: ToaLayout.Space.s3) {
                if groups.isEmpty {
                    ToaEmptyState(
                        icon: catalog.isEmpty ? "tray" : "magnifyingglass",
                        title: catalog.isEmpty ? "لا توجد موديلات متاحة" : "لا توجد موديلات مطابقة",
                        message: catalog.isEmpty ? "لم ترجع خدمة الماك أي موديلات." : "جرّب كلمة بحث أخرى."
                    )
                } else {
                    ForEach(groups) { group in
                        groupView(group)
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .frame(maxHeight: .infinity)
    }

    private func groupView(_ group: VisibleModelGroup) -> some View {
        let allKeys = Set(catalog.filter { $0.groupID == group.id }.map(\.key))
        let selectedInGroup = selected.intersection(allKeys).count
        let searching = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let expanded = searching || expandedGroups.contains(group.id)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if searching { return }
                if expandedGroups.contains(group.id) { expandedGroups.remove(group.id) }
                else { expandedGroups.insert(group.id) }
            } label: {
                HStack(spacing: ToaLayout.Space.s2) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.forward")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(ToaPalette.secondaryText)
                    Text(verbatim: group.title)
                        .font(DashboardFonts.cairo(14, .bold, relativeTo: .subheadline))
                        .foregroundStyle(ToaPalette.brandGreen)
                    Text(verbatim: "\(allKeys.count)")
                        .font(DashboardFonts.number)
                        .foregroundStyle(ToaPalette.secondaryText)
                    Spacer(minLength: 6)
                    Text(verbatim: selectedInGroup == 0 ? "\(allKeys.count) موديل مخفي" : "محدد \(selectedInGroup) من \(allKeys.count)")
                        .font(DashboardFonts.labelSmall)
                        .foregroundStyle(selectedInGroup == 0 ? ToaPalette.secondaryText : ToaPalette.goldInk)
                }
                .padding(.horizontal, ToaLayout.Space.s4)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if expanded {
                ToaRowDivider(inset: 0)
                ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                    row(item)
                    if index < group.items.count - 1 {
                        ToaRowDivider(inset: 44)
                    }
                }
            }
        }
        .toaCard()
    }

    private func row(_ item: VisibleModelInfo) -> some View {
        let on = selected.contains(item.key)
        return Button {
            if on { selected.remove(item.key) } else { selected.insert(item.key) }
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(on ? ToaPalette.brandGreen : ToaPalette.card)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(on ? ToaPalette.brandGreen : ToaPalette.border, lineWidth: 1.5)
                    if on {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(ToaPalette.ivory)
                    }
                }
                .frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: item.name)
                        .font(DashboardFonts.montserrat(13, .semibold))
                        .foregroundStyle(ToaPalette.ink)
                        .lineLimit(2)
                    Text(verbatim: item.subtitle)
                        .font(DashboardFonts.secondary)
                        .foregroundStyle(ToaPalette.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
            }
            .padding(.horizontal, ToaLayout.Space.s4)
            .padding(.vertical, ToaLayout.Space.s2)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.name)، \(on ? "ظاهر" : "مخفي")")
    }

    private var hasChanges: Bool {
        selected != originalSelected || needsRewrite
    }

    private var footer: some View {
        HStack(spacing: ToaLayout.Space.s3) {
            if phase == .loaded, let warningText = footerNote {
                Text(verbatim: warningText)
                    .font(DashboardFonts.secondary)
                    .foregroundStyle(ToaPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("إلغاء") {
                if hasChanges { showDiscardConfirm = true } else { dismiss() }
            }
            .buttonStyle(.toa(.secondary, small: true))
            if phase == .loaded {
                Button(saving ? "جارٍ الحفظ..." : "حفظ الاختيار") {
                    save()
                }
                .buttonStyle(.toa(.main, small: true))
                .disabled(selected.isEmpty || !hasChanges || saving)
            }
        }
    }

    private var footerNote: String? {
        if selected.isEmpty { return "اختر موديلًا واحدًا على الأقل لتظهر في التطبيق." }
        return "الموديلات المحلية تحتاج تشغيل Splash TOA على الماك قبل إرسال الطلب."
    }

    private func load() async {
        phase = .loading
        saveError = nil
        do {
            let result = try await VisibleModelsStore.fetchCatalog(session: session, configPath: configPath)
            catalog = result.catalog.models
            configDirectory = result.configDirectory
            let catalogKeys = Set(catalog.map(\.key))
            let fileState = VisibleModelsStore.readFileState(configDirectory: result.configDirectory)
            var warnings: [String] = []
            var rewrite = false
            switch fileState {
            case .missing:
                selected = catalogKeys
            case .corrupt:
                selected = catalogKeys
                rewrite = true
                warnings.append("الملف الحالي غير صالح؛ سيُستبدل عند الحفظ.")
            case .valid(let keys, let known):
                let unknown = keys.subtracting(catalogKeys)
                if !unknown.isEmpty {
                    rewrite = true
                    warnings.append("الملف يحتوي \(unknown.count) مفتاحًا لم يعد موجودًا في الخدمة، ولن يُحفظ.")
                }
                selected = VisibleModelsStore.resolvedSelection(for: fileState, catalogKeys: catalogKeys)
                if let known, !catalogKeys.subtracting(known).isEmpty {
                    rewrite = true
                }
            }
            if result.catalog.failedProjectCount > 0 {
                warnings.append("تعذّرت قراءة موديلات \(result.catalog.failedProjectCount) من المشاريع.")
            }
            originalSelected = selected
            needsRewrite = rewrite && fileState != .missing
            warning = warnings.isEmpty ? nil : warnings.joined(separator: " ")
            expandedGroups = Set(catalog.filter { selected.contains($0.key) }.map(\.groupID))
            if catalog.contains(where: { $0.isLocal }) { expandedGroups.insert("local") }
            phase = .loaded
        } catch {
            phase = .failed((error as? LocalizedError)?.errorDescription ?? "تعذّر تحميل الموديلات.")
        }
    }

    private func save() {
        guard !selected.isEmpty, let directory = configDirectory, !saving else { return }
        saving = true
        saveError = nil
        do {
            try VisibleModelsStore.saveAllowlist(keys: selected, known: Set(catalog.map(\.key)), configDirectory: directory)
            saving = false
            model.lastNotice = "تم حفظ الاختيار."
            dismiss()
        } catch {
            saving = false
            saveError = "تعذّر حفظ الاختيار."
        }
    }
}
