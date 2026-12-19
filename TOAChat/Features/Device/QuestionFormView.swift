import SwiftUI
import UIKit
import SwiftData

struct QuestionFormView: View {
    let form: AgentFormInfo
    let store: AgentSessionStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.toaDark) private var toaDark
    @State private var answers: [String: AgentFormValue] = [:]
    @State private var errors: [String: String] = [:]
    @State private var textValues: [String: String] = [:]

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ToaLayout.Space.s4) {
                    Text(verbatim: form.title).font(ToaFont.cairo(20, .bold)).foregroundStyle(roles.textPrimary)
                    ForEach(FormRules.activeFields(form, answers: answers)) { field in
                        fieldView(field, roles: roles)
                    }
                }.padding(ToaLayout.Space.s4).toaContentWidth()
            }
            .toaPage()
            .navigationTitle("سؤال")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { Task { await store.cancelForm(sessionID: form.sessionID, formID: form.id); dismiss() } }
                        .buttonStyle(.plain).foregroundStyle(ToaColor.accent)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("إرسال") {
                        errors = FormRules.validate(form, answers: answers)
                        guard errors.isEmpty else { return }
                        let payload = FormRules.answerPayload(form, answers: answers)
                        Task { await store.replyForm(sessionID: form.sessionID, formID: form.id, answer: payload); dismiss() }
                    }.buttonStyle(.toa(.primary, small: true))
                }
            }
        }
    }

    @ViewBuilder private func fieldView(_ field: AgentFormField, roles: ToaRoles) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: field.title ?? field.key).font(ToaFont.cairo(15, .semibold)).foregroundStyle(roles.textPrimary)
            if let desc = field.description { Text(verbatim: desc).font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary) }
            switch field.type {
            case "boolean":
                Toggle("نعم", isOn: Binding(get: { if case .bool(let b) = answers[field.key] { return b }; return false }, set: { answers[field.key] = .bool($0) }))
                    .tint(ToaColor.accent)
            case "multiselect":
                ForEach(field.options ?? [], id: \.value) { option in
                    let selected: Bool = { if case .strings(let a) = answers[field.key] { return a.contains(option.value) }; return false }()
                    Button {
                        var current: [String] = { if case .strings(let a) = answers[field.key] { return a }; return [] }()
                        if current.contains(option.value) { current.removeAll { $0 == option.value } } else { current.append(option.value) }
                        answers[field.key] = .strings(current)
                    } label: { Text(verbatim: (selected ? "✓ " : "") + option.label) }.buttonStyle(.plain).foregroundStyle(selected ? ToaColor.accent : roles.textPrimary)
                }
            case "external":
                if let urlString = field.url, let url = URL(string: urlString) {
                    Link("فتح الرابط", destination: url).buttonStyle(.toa(.secondary, small: true))
                }
                Text(verbatim: "يُكمل هذا الحقل خارج التطبيق.").font(ToaFont.plex(12.5)).foregroundStyle(roles.textSecondary)
            case "string", "number", "integer":
                if let options = field.options, !options.isEmpty {
                    Picker(field.key, selection: Binding(get: { textValues[field.key] ?? "" }, set: { v in textValues[field.key] = v; answers[field.key] = field.type == "string" ? .string(v) : .number(Double(v) ?? 0) })) {
                        Text(verbatim: "اختر").tag("")
                        ForEach(options, id: \.value) { o in Text(verbatim: o.label).tag(o.value) }
                    }.pickerStyle(.menu).tint(ToaColor.accent)
                } else {
                    TextField("", text: Binding(get: { textValues[field.key] ?? "" }, set: { v in
                        textValues[field.key] = v
                        if field.type == "string" { answers[field.key] = .string(v) } else if let n = Double(v) { answers[field.key] = .number(n) }
                    }))
                    .font(field.type == "string" ? ToaFont.plex(16) : ToaFont.montserrat(15))
                    .padding(ToaLayout.Space.s3)
                    .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.card))
                    .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
                }
            default:
                Text(verbatim: "هذا الحقل غير مدعوم في التطبيق.").font(ToaFont.plex(14)).foregroundStyle(ToaColor.warning)
            }
            if let err = errors[field.key] { Text(verbatim: err).font(ToaFont.plex(12.5)).foregroundStyle(ToaColor.error) }
        }
    }
}
