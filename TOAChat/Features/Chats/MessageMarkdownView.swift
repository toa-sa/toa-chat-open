import SwiftUI

enum InlineStyledText {
    static func make(_ raw: String, size: CGFloat, weight: ToaFont.PlexWeight = .regular) -> AttributedString {
        var attr: AttributedString
        if raw.contains("<") && raw.contains(">") {
            attr = AttributedString(raw)
        } else {
            do {
                attr = try AttributedString(markdown: raw, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
            } catch {
                attr = AttributedString(raw)
            }
        }
        let snapshot = attr
        for run in snapshot.runs {
            let range = run.range
            let text = String(snapshot[range].characters)
            if text.isEmpty { continue }
            let intent = run.inlinePresentationIntent
            let isCode = intent?.contains(.code) == true
            let isStrong = intent?.contains(.stronglyEmphasized) == true
            if isCode {
                attr[range].font = ToaFont.mono(max(12, size - 2))
                attr[range].inlinePresentationIntent = nil
            } else {
                attr[range].font = ToaFont.plex(size, isStrong ? .bold : weight)
                if isStrong { attr[range].inlinePresentationIntent = nil }
            }
        }
        return attr
    }
}

struct MessageMarkdownView: View {
    let text: String
    var onOpenFile: ((URL) -> Void)? = nil
    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(MarkdownBlockParser.parse(text).enumerated()), id: \.offset) { _, block in
                switch block {
                case .paragraph(let value):
                    Text(InlineStyledText.make(value, size: 16, weight: .regular))
                        .foregroundStyle(roles.textPrimary)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                case .heading(let level, let value):
                    Text(InlineStyledText.make(value, size: level <= 2 ? 20 : 18, weight: level <= 2 ? .bold : .semiBold))
                        .foregroundStyle(scheme == .dark ? roles.textPrimary : ToaColor.brandUiGreen)
                        .lineSpacing(0)
                        .fixedSize(horizontal: false, vertical: true)
                case .listItem(_, let value):
                    HStack(alignment: .top, spacing: ToaLayout.Space.s2) {
                        Text(verbatim: "•").font(ToaFont.plex(16, .bold)).foregroundStyle(ToaColor.accent)
                        Text(InlineStyledText.make(value, size: 16, weight: .regular))
                            .foregroundStyle(roles.textPrimary)
                            .lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                case .quote(let value):
                    HStack(alignment: .top, spacing: ToaLayout.Space.s2) {
                        RoundedRectangle(cornerRadius: 2).fill(ToaColor.brandGold).frame(width: 3)
                        Text(InlineStyledText.make(value, size: 14.5, weight: .regular))
                            .foregroundStyle(roles.textSecondary)
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 2)
                case .code(let language, let code):
                    VStack(alignment: .leading, spacing: 4) {
                        if let language, !language.isEmpty {
                            Text(verbatim: language).font(ToaFont.montserrat(12.5, .semibold)).foregroundStyle(roles.textSecondary)
                        }
                        ScrollView(.horizontal, showsIndicators: true) {
                            Text(verbatim: "\u{2066}\(code)\u{2069}")
                                .font(ToaFont.mono(13.5))
                                .foregroundStyle(roles.textPrimary)
                                .lineSpacing(3)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: true, vertical: true)
                        }
                    }
                    .padding(ToaLayout.Space.s3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(roles.page))
                    .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
                }
            }
        }
        .environment(\.openURL, OpenURLAction { url in
            if url.isFileURL {
                if let onOpenFile {
                    onOpenFile(url)
                    return .handled
                }
                return .discarded
            }
            return .systemAction
        })
    }
}
