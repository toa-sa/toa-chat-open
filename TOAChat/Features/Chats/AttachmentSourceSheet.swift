import SwiftUI

enum AttachmentSource: String, Identifiable {
    case photos, camera, files
    var id: String { rawValue }
}

struct AttachmentSourceSheet: View {
    let hasCamera: Bool
    let onSelect: (AttachmentSource) -> Void
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        VStack(alignment: .leading, spacing: ToaLayout.Space.s3) {
            Text(verbatim: "إضافة مرفق")
                .font(ToaFont.cairo(20, .bold, relativeTo: .title3))
                .foregroundStyle(scheme == .dark ? roles.textPrimary : ToaColor.brandUiGreen)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, ToaLayout.Space.s3)

            VStack(spacing: 0) {
                option(source: .photos, icon: "photo.on.rectangle", title: "الصور", subtitle: "صور أو فيديو من مكتبتك حتى 14 ميجا", roles: roles)
                ToaRowDivider()
                if hasCamera {
                    option(source: .camera, icon: "camera", title: "الكاميرا", subtitle: "التقط صورة جديدة وأرفقها", roles: roles)
                    ToaRowDivider()
                }
                option(source: .files, icon: "folder", title: "الملفات", subtitle: "ملفات PDF ونصوص وصور وفيديو حتى 14 ميجا", roles: roles)
            }
            .toaCard()

            Button("إلغاء") {
                onSelect(.files)
            }
            .buttonStyle(.toa(.secondary))
            .frame(maxWidth: .infinity)
            .hidden()
            .accessibilityHidden(true)

            Text(verbatim: "الفيديو يُضغط تلقائيًا. في «جهازي» يلزم موديل يدعم الفيديو، وفي المحادثة المباشرة تُرسل إطارات من الفيديو.")
                .font(ToaFont.plex(12.5))
                .foregroundStyle(roles.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, ToaLayout.Space.s3)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, ToaLayout.Space.s4)
        .padding(.bottom, ToaLayout.Space.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .toaPage()
        .toaDark(.charcoal)
    }

    private func option(source: AttachmentSource, icon: String, title: String, subtitle: String, roles: ToaRoles) -> some View {
        Button {
            onSelect(source)
        } label: {
            HStack(spacing: ToaLayout.Space.s3) {
                ZStack {
                    Circle().fill(ToaColor.accentSoft)
                    Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(ToaColor.accent)
                }
                .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title).font(ToaFont.cairo(16, .semibold)).foregroundStyle(roles.textPrimary)
                    Text(verbatim: subtitle).font(ToaFont.plex(12.5)).foregroundStyle(roles.textSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: ToaLayout.Space.s2)
                Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(roles.textSecondary)
            }
            .padding(.horizontal, ToaLayout.Space.s4)
            .padding(.vertical, ToaLayout.Space.s3)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
    }
}
