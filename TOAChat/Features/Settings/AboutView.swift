import SwiftUI

enum AboutContent {
    static let arabicName = "تُوَا شات"
    static let englishName = "TOA Chat"
    static let tagline = "محادثات وأدوات في مكان واحد"
    static let ideaRow = "الفكرة والتطوير"
}

enum Credits {
    static let owner = "Turki Bin Obaid"
    static let xHandle = "TOADigitalsa"
    static let xURL = URL(string: "https://x.com/TOADigitalsa")!
    static var copyright: String {
        let year = Calendar(identifier: .gregorian).component(.year, from: Date())
        return "© \(year) Turki Bin Obaid — جميع الحقوق محفوظة"
    }
}

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme

    private var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let b = info?["CFBundleVersion"] as? String ?? ""
        return "\u{2066}v\(v)\(b.isEmpty ? "" : " (\(b))")\u{2069}"
    }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        NavigationStack {
            ScrollView {
                VStack(spacing: ToaLayout.Space.s3) {
                    Image("AppMark")
                        .resizable().scaledToFit().frame(width: 110, height: 110)
                        .clipShape(.rect(cornerRadius: 26, style: .continuous))
                        .accessibilityLabel("أيقونة التطبيق")
                    Text(verbatim: AboutContent.arabicName)
                        .font(ToaFont.cairo(20, .bold, relativeTo: .title2))
                        .foregroundStyle(scheme == .dark ? roles.textPrimary : ToaColor.brandUiGreen)
                    Text(verbatim: "\u{2066}\(AboutContent.englishName)\u{2069}")
                        .font(ToaFont.montserrat(13, .semibold, relativeTo: .footnote))
                        .foregroundStyle(ToaColor.brandGoldInk)
                    Text(verbatim: AboutContent.tagline)
                        .font(ToaFont.plex(16, .regular, relativeTo: .body))
                        .foregroundStyle(roles.textSecondary)
                    Text(verbatim: "الإصدار \(version)")
                        .font(ToaFont.plex(12.5, .regular, relativeTo: .caption))
                        .foregroundStyle(roles.textSecondary)

                    VStack(alignment: .leading, spacing: ToaLayout.Space.s3) {
                        Text(verbatim: "الحقوق")
                            .font(ToaFont.cairo(14, .semibold))
                            .foregroundStyle(roles.textSecondary)
                        VStack(spacing: 0) {
                            HStack {
                                Text(verbatim: AboutContent.ideaRow).font(ToaFont.plex(16, .semiBold)).foregroundStyle(roles.textPrimary)
                                Spacer()
                                Text(verbatim: Credits.owner).font(ToaFont.montserrat(13)).foregroundStyle(roles.textSecondary)
                            }
                            .padding(ToaLayout.Space.s3)
                            ToaRowDivider()
                            accountLink(title: "إكس (تويتر)", logo: "XLogo", handle: "@\(Credits.xHandle)", url: Credits.xURL)
                        }
                        .toaCard()
                    }
                    .padding(.top, ToaLayout.Space.s3)

                    Text(verbatim: Credits.copyright)
                        .font(ToaFont.plex(12.5, .regular, relativeTo: .footnote))
                        .foregroundStyle(roles.textSecondary)
                        .padding(.top, ToaLayout.Space.s2)
                }
                .frame(maxWidth: .infinity)
                .padding(ToaLayout.Space.s4)
                .toaContentWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .toaPage()
            .navigationTitle("عن التطبيق")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }.buttonStyle(.plain).font(ToaFont.cairo(15, .semibold)).foregroundStyle(ToaColor.accent)
                }
            }
        }
        .toaTheme(scheme == .dark ? .charcoal : .ivory)
    }

    private func accountLink(title: String, logo: String, handle: String, url: URL) -> some View {
        let roles = ToaRoles(dark: toaDark)
        return Link(destination: url) {
            HStack(spacing: ToaLayout.Space.s3) {
                Image(logo).resizable().frame(width: 28, height: 28).clipShape(.rect(cornerRadius: 7, style: .continuous))
                Text(verbatim: title).font(ToaFont.cairo(16, .semibold)).foregroundStyle(roles.textPrimary)
                Spacer()
                Text(verbatim: "\u{2066}\(handle)\u{2069}").font(ToaFont.montserrat(13)).foregroundStyle(roles.textSecondary)
            }
            .padding(ToaLayout.Space.s3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
