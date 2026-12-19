import SwiftUI
import UIKit
import SwiftData

struct NewAgentSessionSheet: View {
    let store: AgentSessionStore
    var onCreated: (AgentSessionSummary) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme
    @State private var selectedModelKey = ""
    @State private var variantID = ""
    @State private var isCreating = false
    @State private var errorText: String?

    private var visibleModels: [AgentModelInfo] {
        store.visibleModels
    }

    private var pickerItems: [ModelPickerItem] {
        ModelPickerCatalog.agentItems(models: visibleModels)
    }

    private var selectedModel: AgentModelInfo? {
        visibleModels.first(where: { "\($0.providerID)|\($0.id)" == selectedModelKey })
    }

    private var targetProject: AgentProject? {
        store.projects.first(where: { $0.id == store.selectedProjectID }) ?? store.defaultProject
    }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        VStack(spacing: 0) {
            HStack {
                Text(verbatim: "جلسة جديدة")
                    .font(ToaFont.cairo(20, .bold, relativeTo: .title2))
                    .foregroundStyle(scheme == .dark ? roles.textPrimary : ToaColor.brandUiGreen)
                Spacer()
                Button("إلغاء") { dismiss() }
                    .buttonStyle(.plain)
                    .font(ToaFont.cairo(15, .semibold))
                    .foregroundStyle(ToaColor.accent)
            }
            .padding(.horizontal, ToaLayout.Space.s4)
            .padding(.top, ToaLayout.Space.s4)
            .padding(.bottom, ToaLayout.Space.s3)

            ScrollView {
                VStack(alignment: .leading, spacing: ToaLayout.Space.s4) {
                    if let project = targetProject {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: "المشروع").font(ToaFont.cairo(12.5, .semibold)).foregroundStyle(roles.textSecondary)
                            Text(verbatim: project.displayName).font(ToaFont.plex(16, .semiBold)).foregroundStyle(roles.textPrimary)
                            Text(verbatim: "\u{2066}\(project.canonical)\u{2069}").font(ToaFont.montserrat(12.5)).foregroundStyle(roles.textSecondary).lineLimit(1)
                        }
                        .padding(ToaLayout.Space.s3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .toaCard()
                    }

                    VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
                        Text(verbatim: "اختر الموديل").font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textSecondary)
                        if store.models.isEmpty {
                            Text(verbatim: "لا توجد موديلات متاحة لهذا المشروع.")
                                .font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary)
                        } else if visibleModels.isEmpty {
                            Text(verbatim: "لا توجد موديلات ظاهرة من إعدادات الماك.")
                                .font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary)
                        } else {
                            ModelPickerView(
                                items: pickerItems,
                                selectedKey: selectedModelKey,
                                embedded: true,
                                showsLocalNoticeInPicker: false
                            ) { item in
                                if let model = visibleModels.first(where: { $0.providerID == item.providerID && $0.id == item.modelID }) {
                                    select(model)
                                }
                            }
                            if let selectedModel, selectedModel.providerID.lowercased() == ModelPickerCatalog.localProviderID {
                                localNotice(roles: roles)
                            }
                        }
                    }

                    let variants = selectedModel?.variants ?? []
                    if !variants.isEmpty {
                        VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
                            Text(verbatim: "مستوى التفكير").font(ToaFont.cairo(14, .semibold)).foregroundStyle(roles.textSecondary)
                            VStack(spacing: 0) {
                                ForEach(Array(variants.enumerated()), id: \.element.id) { index, variant in
                                    Button {
                                        variantID = variant.id
                                    } label: {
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
                    }

                    if let errorText {
                        Text(verbatim: errorText)
                            .font(ToaFont.plex(14))
                            .foregroundStyle(ToaColor.error)
                    }
                }
                .padding(.horizontal, ToaLayout.Space.s4)
                .padding(.bottom, ToaLayout.Space.s5)
                .toaContentWidth()
            }

            VStack(spacing: ToaLayout.Space.s2) {
                Button {
                    createSession()
                } label: {
                    HStack(spacing: 8) {
                        if isCreating { ProgressView().tint(ToaColor.brandUiGreen) } else { Image(systemName: "plus") }
                        Text(verbatim: isCreating ? "جارٍ إنشاء الجلسة..." : "إنشاء الجلسة")
                    }
                }
                .buttonStyle(.toa(.main))
                .disabled(selectedModel == nil || isCreating)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, ToaLayout.Space.s4)
            .padding(.vertical, ToaLayout.Space.s3)
            .background(roles.page)
            .overlay(alignment: .top) { Rectangle().fill(roles.border).frame(height: 1) }
        }
        .toaPage()
        .onAppear {
            if selectedModelKey.isEmpty, let first = visibleModels.first { select(first) }
        }
        .onChange(of: visibleModels.map { "\($0.providerID)|\($0.id)" }) { _, _ in
            if selectedModel == nil, let first = visibleModels.first { select(first) }
        }
    }

    private func select(_ model: AgentModelInfo) {
        selectedModelKey = "\(model.providerID)|\(model.id)"
        variantID = defaultVariant(for: model)
    }

    private func defaultVariant(for model: AgentModelInfo) -> String {
        let variants = model.variants ?? []
        if let high = variants.first(where: { $0.id == "high" }) { return high.id }
        return variants.first?.id ?? ""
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

    private func createSession() {
        guard let project = targetProject else {
            errorText = "لا يوجد مشروع افتراضي متاح. اختر مشروعًا أولًا."
            return
        }
        guard let model = selectedModel else { errorText = "اختر الموديل أولًا."; return }
        errorText = nil
        isCreating = true
        store.errorMessage = nil
        Task {
            let created = await store.createSession(
                project: project,
                modelID: model.id,
                providerID: model.providerID,
                variant: variantID.isEmpty ? nil : variantID
            )
            isCreating = false
            if let created {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onCreated(created) }
            } else {
                errorText = store.errorMessage ?? "تعذّر إنشاء الجلسة. أعد المحاولة."
            }
        }
    }
}
