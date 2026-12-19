import SwiftUI

struct ModelThinkingBar: View {
    let modelTitle: String
    let thinkingTitle: String
    let onTapModel: () -> Void
    let onTapThinking: () -> Void
    @Environment(\.toaDark) private var toaDark

    var body: some View {
        let roles = ToaRoles(dark: fromDark)
        HStack(spacing: 6) {
            Button(action: onTapModel) {
                HStack(spacing: 5) {
                    Text(verbatim: modelTitle)
                        .font(ToaFont.montserrat(12.5, .semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(roles.textSecondary)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(roles.card))
                .overlay(Capsule().strokeBorder(roles.border, lineWidth: 1))
                .frame(maxWidth: 225, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("تغيير الموديل")

            Button(action: onTapThinking) {
                HStack(spacing: 4) {
                    Image(systemName: "brain").font(.system(size: 11, weight: .semibold))
                    Text(verbatim: "التفكير: \(thinkingTitle)")
                        .font(ToaFont.cairo(12.5, .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(roles.textSecondary)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().fill(roles.card))
                .overlay(Capsule().strokeBorder(roles.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("تغيير مستوى التفكير")
        }
    }

    private var fromDark: ToaDark { toaDark }
}
