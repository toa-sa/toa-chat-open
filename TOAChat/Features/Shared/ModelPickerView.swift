import SwiftUI

struct ModelPickerView: View {
    let items: [ModelPickerItem]
    let selectedKey: String?
    var showsHeader: Bool = false
    var embedded: Bool = false
    var showsLocalNoticeInPicker: Bool = true
    var onClose: (() -> Void)? = nil
    let onSelect: (ModelPickerItem) -> Void

    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    @State private var filter: ModelPickerFilter = .all
    @State private var catalogMeta: [String: OpenRouterModelMeta] = OpenRouterCatalog.cached() ?? [:]

    /// يدمج بيانات كتالوج OpenRouter العامة مع الموديلات المحفوظة (لأن القوائم القديمة بلا سعر أو تاريخ).
    private var effectiveItems: [ModelPickerItem] {
        guard !catalogMeta.isEmpty else { return items }
        return items.map { item in
            guard let meta = OpenRouterCatalog.lookup(item.modelID, in: catalogMeta) else { return item }
            return item.merging(meta)
        }
    }

    private var options: [ModelPickerFilterOption] {
        ModelPickerCatalog.filterOptions(for: effectiveItems)
    }

    private var groups: [ModelPickerGroup] {
        ModelPickerCatalog.filteredGroups(items: effectiveItems, query: query, filter: filter)
    }

    private var resultCount: Int {
        groups.reduce(0) { $0 + $1.items.count }
    }

    private var selectedItem: ModelPickerItem? {
        ModelPickerCatalog.selectedItem(in: effectiveItems, key: selectedKey)
    }

    private var showsLocalNotice: Bool {
        guard showsLocalNoticeInPicker else { return false }
        if case .local = filter { return true }
        return selectedItem?.isLocal == true
    }

    private var filterID: String {
        switch filter {
        case .all: return "all"
        case .local: return "local"
        case .provider(let id): return "provider:\(id)"
        }
    }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        let horizontalPadding = embedded ? 0 : ToaLayout.Space.s4
        VStack(alignment: .leading, spacing: 0) {
            if showsHeader {
                HStack(spacing: ToaLayout.Space.s3) {
                    Text(verbatim: "اختر الموديل")
                        .font(ToaFont.cairo(20, .bold, relativeTo: .title3))
                        .foregroundStyle(scheme == .dark ? roles.textPrimary : ToaColor.brandUiGreen)
                    Spacer(minLength: 8)
                    Button {
                        onClose?()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(roles.textPrimary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(roles.page))
                            .overlay(Circle().strokeBorder(roles.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("إغلاق")
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.top, embedded ? 0 : 10)
                .padding(.bottom, 12)
            }

            VStack(alignment: .leading, spacing: 12) {
                searchField(roles: roles)
                chips(roles: roles)
                if !items.isEmpty {
                    Text(verbatim: summaryTitle)
                        .font(ToaFont.cairo(13, .semibold))
                        .foregroundStyle(roles.textSecondary)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, horizontalPadding)

            if embedded {
                listContent(roles: roles, horizontalPadding: horizontalPadding)
                    .padding(.top, 10)
            } else {
                ScrollView {
                    listContent(roles: roles, horizontalPadding: horizontalPadding)
                        .padding(.top, 10)
                        .padding(.bottom, ToaLayout.Space.s5)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .onChange(of: options.map(\.id)) { _, ids in
            if !ids.contains(filterID) { filter = .all }
        }
        .task {
            let fresh = await OpenRouterCatalog.loadIfNeeded()
            if !fresh.isEmpty { catalogMeta = fresh }
        }
    }

    private var summaryTitle: String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if case .local = filter, trimmed.isEmpty { return "موديلاتك المحلية على الماك" }
        return "\(resultCount) نتيجة"
    }

    private func searchField(roles: ToaRoles) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(roles.textSecondary)
            TextField(
                "",
                text: $query,
                prompt: Text(verbatim: "ابحث عن موديل أو مزوّد").foregroundStyle(roles.textSecondary)
            )
            .font(ToaFont.plex(16))
            .foregroundStyle(roles.textPrimary)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityLabel("البحث عن موديل")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(roles.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("مسح البحث")
            }
        }
        .padding(.horizontal, 13)
        .frame(minHeight: 46)
        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.page))
        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
    }

    private func chips(roles: ToaRoles) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(options) { option in
                    let isSelected = option.filter == filter
                    Button {
                        filter = option.filter
                    } label: {
                        HStack(spacing: 5) {
                            Text(verbatim: option.title)
                                .font(ToaFont.cairo(12.5, .semibold))
                            Text(verbatim: "\(option.count)")
                                .font(ToaFont.montserrat(12.5, .semibold))
                        }
                        .foregroundStyle(isSelected ? ToaColor.Gold.s200 : roles.textSecondary)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .background(Capsule().fill(isSelected ? ToaColor.brandUiGreen : roles.page))
                        .overlay(Capsule().strokeBorder(isSelected ? Color.clear : roles.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(option.title) \(option.count)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder
    private func listContent(roles: ToaRoles, horizontalPadding: CGFloat) -> some View {
        if items.isEmpty {
            emptyState(roles: roles, title: "لا توجد موديلات متاحة", message: "أضف مزوّدًا أو موديلًا من الإعدادات.")
                .padding(.horizontal, horizontalPadding)
        } else if groups.isEmpty {
            emptyState(roles: roles, title: "لا توجد موديلات مطابقة", message: "جرّب كلمة ثانية أو غيّر المزوّد.")
                .padding(.horizontal, horizontalPadding)
        } else {
            VStack(alignment: .leading, spacing: ToaLayout.Space.s4) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: group.title)
                            .font(ToaFont.cairo(12.5, .semibold))
                            .foregroundStyle(roles.textSecondary)
                            .padding(.horizontal, 4)
                        LazyVStack(spacing: 0) {
                            ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                                row(item, roles: roles)
                                if index < group.items.count - 1 {
                                    ToaRowDivider(inset: 14)
                                }
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.card, style: .continuous).fill(roles.raised))
                        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.card, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
                    }
                }
                if showsLocalNotice {
                    localNotice(roles: roles)
                }
            }
            .padding(.horizontal, horizontalPadding)
        }
    }

    private func row(_ item: ModelPickerItem, roles: ToaRoles) -> some View {
        let selected = item.key == selectedKey
        let meta = OpenRouterCatalog.lookup(item.modelID, in: catalogMeta)
        let input = item.priceInputPerMillion ?? meta?.inputPerMillion
        let output = item.priceOutputPerMillion ?? meta?.outputPerMillion
        let releasedAt = item.releasedAt ?? meta?.releasedAt
        let size = item.modelSizeBillions ?? meta?.sizeBillions
        let detail = item.detail ?? ModelPickerCatalog.contextLabel(meta?.contextTokens)
        let isNew = ModelPickerCatalog.isNew(releasedAt: releasedAt)
        let titleFont: Font = ModelPickerCatalog.containsArabic(item.title)
            ? ToaFont.plex(16, .semiBold)
            : ToaFont.montserrat(15, .semibold)
        return Button {
            onSelect(item)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(verbatim: item.title)
                            .font(titleFont)
                            .foregroundStyle(roles.textPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        if isNew {
                            newBadge(roles: roles)
                        }
                    }
                    Text(verbatim: subtitleText(for: item, releasedAt: releasedAt))
                        .font(ToaFont.plex(12.5))
                        .foregroundStyle(roles.textSecondary)
                        .lineLimit(1)
                    metadataLine(input: input, output: output, sizeBillions: size, detail: detail, roles: roles)
                }
                Spacer(minLength: 8)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(selected ? ToaColor.accent : roles.border)
                    .padding(.top, 1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(for: item, input: input, output: output, size: size))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func newBadge(roles: ToaRoles) -> some View {
        Text(verbatim: "جديد")
            .font(ToaFont.cairo(12.5, .bold))
            .foregroundStyle(ToaColor.accentText)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(ToaColor.goldSoft))
    }

    @ViewBuilder
    private func metadataLine(input: Double?, output: Double?, sizeBillions: Double?, detail: String?, roles: ToaRoles) -> some View {
        if sizeBillions != nil || input != nil || output != nil || detail != nil {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    if let sizeBillions { sizeChip(sizeBillions, roles: roles) }
                    priceChip(input: input, output: output, roles: roles)
                    if let detail { contextChip(detail, roles: roles) }
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 4) {
                    if sizeBillions != nil || detail != nil {
                        HStack(spacing: 10) {
                            if let sizeBillions { sizeChip(sizeBillions, roles: roles) }
                            if let detail { contextChip(detail, roles: roles) }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    priceChip(input: input, output: output, roles: roles)
                }
            }
        }
    }

    private func sizeChip(_ billions: Double, roles: ToaRoles) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "brain")
                .font(.system(size: 11, weight: .semibold))
            Text(verbatim: ModelPickerCatalog.parametersLabel(billions))
                .font(ToaFont.montserrat(12.5, .medium))
        }
        .foregroundStyle(roles.textSecondary)
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private func priceChip(input: Double?, output: Double?, roles: ToaRoles) -> some View {
        if ModelPickerCatalog.isFree(input: input, output: output) {
            Text(verbatim: "مجاني")
                .font(ToaFont.cairo(12.5, .semibold))
                .foregroundStyle(roles.textSecondary)
        } else if input != nil || output != nil {
            HStack(spacing: 3) {
                if let input {
                    Text(verbatim: "دخل")
                        .font(ToaFont.plex(12.5))
                        .foregroundStyle(roles.textSecondary)
                    Text(verbatim: ModelPickerCatalog.priceText(input))
                        .font(ToaFont.montserrat(12.5, .medium))
                        .foregroundStyle(roles.textSecondary)
                }
                if input != nil && output != nil {
                    Text(verbatim: "·")
                        .font(ToaFont.plex(12.5))
                        .foregroundStyle(roles.textSecondary)
                }
                if let output {
                    Text(verbatim: "خرج")
                        .font(ToaFont.plex(12.5))
                        .foregroundStyle(roles.textSecondary)
                    Text(verbatim: ModelPickerCatalog.priceText(output))
                        .font(ToaFont.montserrat(12.5, .medium))
                        .foregroundStyle(roles.textSecondary)
                    Text(verbatim: "/1M")
                        .font(ToaFont.montserrat(12.5, .medium))
                        .foregroundStyle(roles.textSecondary)
                }
            }
        }
    }

    private func contextChip(_ detail: String, roles: ToaRoles) -> some View {
        Text(verbatim: detail)
            .font(ToaFont.plex(12.5))
            .foregroundStyle(roles.textSecondary)
    }

    private func subtitleText(for item: ModelPickerItem, releasedAt: Date?) -> String {
        let provider = "\u{2066}\(item.providerName)\u{2069}"
        var parts: [String] = []
        if item.isLocal {
            parts.append("محلي")
            parts.append(provider)
        } else {
            parts.append("\u{200F}" + provider)
        }
        if let releasedAt {
            parts.append(ModelPickerCatalog.addedLabel(releasedAt))
        }
        return parts.joined(separator: " · ")
    }

    private func accessibilityLabel(for item: ModelPickerItem, input: Double?, output: Double?, size: Double?) -> String {
        var parts = ["اختيار \(item.title)", item.providerName]
        if let size { parts.append("الحجم \(ModelPickerCatalog.parametersLabel(size))") }
        if ModelPickerCatalog.isFree(input: input, output: output) {
            parts.append("مجاني")
        } else if let input, let output {
            parts.append("دخل \(ModelPickerCatalog.priceText(input))")
            parts.append("خرج \(ModelPickerCatalog.priceText(output))")
        }
        return parts.joined(separator: "، ")
    }

    private func emptyState(roles: ToaRoles, title: String, message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ToaColor.accent)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(ToaFont.cairo(14, .semibold))
                    .foregroundStyle(roles.textPrimary)
                Text(verbatim: message)
                    .font(ToaFont.plex(12.5))
                    .foregroundStyle(roles.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.card, style: .continuous).fill(roles.raised))
        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.card, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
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

}

struct ModelPickerSheet: View {
    let items: [ModelPickerItem]
    let selectedKey: String?
    let onSelect: (ModelPickerItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.toaDark) private var toaDark

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        ModelPickerView(
            items: items,
            selectedKey: selectedKey,
            showsHeader: true,
            embedded: false,
            onClose: { dismiss() }
        ) { item in
            onSelect(item)
            dismiss()
        }
        .background(roles.card.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .presentationBackground(roles.card)
    }
}
