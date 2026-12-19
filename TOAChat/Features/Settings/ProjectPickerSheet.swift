import SwiftUI

struct ProjectPickerSheet: View {
    @Binding var projects: [AgentProject]
    let allProjects: [AgentProject]
    @Binding var selectedID: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.toaDark) private var toaDark
    @State private var search = ""
    @State private var showAll = false

    private var visibleProjects: [AgentProject] {
        let base = showAll ? allProjects : projects
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return base }
        return base.filter { $0.displayName.lowercased().contains(query) || $0.canonical.lowercased().contains(query) }
    }

    private func isVisible(_ project: AgentProject) -> Bool {
        projects.contains(where: { $0.id == project.id })
    }

    private func toggleVisibility(_ project: AgentProject) {
        let updated = ProjectCatalog.updatedFavorites(all: allProjects, currentVisible: projects, toggle: project.id)
        projects = updated
        if let selectedID, !updated.contains(where: { $0.id == selectedID }) {
            self.selectedID = updated.first(where: { $0.canonical.hasSuffix("/Default Project") })?.id ?? updated.first?.id
        }
    }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ToaLayout.Space.s3) {
                    TextField("ابحث عن مشروع", text: $search)
                        .font(ToaFont.plex(16))
                        .foregroundStyle(roles.textPrimary)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .padding(ToaLayout.Space.s3)
                        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.card))
                        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
                    Toggle(isOn: $showAll) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: "عرض جميع المجلدات").font(ToaFont.cairo(15, .semibold)).foregroundStyle(roles.textPrimary)
                            Text(verbatim: "أضف أو أزل المشاريع من القائمة بزر التثبيت").font(ToaFont.plex(12.5)).foregroundStyle(roles.textSecondary)
                        }
                    }
                    .tint(ToaColor.accent)
                    if visibleProjects.isEmpty {
                        Text(verbatim: "لا توجد مشاريع مطابقة.").font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(visibleProjects.enumerated()), id: \.element.id) { index, project in
                                HStack(spacing: ToaLayout.Space.s2) {
                                    Button {
                                        selectedID = project.id
                                        dismiss()
                                    } label: {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(verbatim: project.displayName).font(ToaFont.plex(16, .semiBold)).foregroundStyle(roles.textPrimary)
                                            Text(verbatim: "\u{2066}\(project.canonical)\u{2069}").font(ToaFont.montserrat(12.5)).foregroundStyle(roles.textSecondary).lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    if selectedID == project.id {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(ToaColor.accent)
                                    }
                                    Button { toggleVisibility(project) } label: {
                                        Image(systemName: isVisible(project) ? "pin.fill" : "pin")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(isVisible(project) ? ToaColor.accent : roles.textSecondary)
                                            .frame(width: 34, height: 34)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(isVisible(project) ? "إزالة من القائمة" : "إضافة إلى القائمة")
                                }
                                .padding(.horizontal, ToaLayout.Space.s3).padding(.vertical, 10)
                                if index < visibleProjects.count - 1 { ToaRowDivider() }
                            }
                        }
                        .toaCard()
                    }
                }
                .padding(ToaLayout.Space.s4)
                .toaContentWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .toaPage()
            .navigationTitle("اختيار المشروع")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }.buttonStyle(.plain).foregroundStyle(ToaColor.accent)
                }
            }
        }
    }
}
