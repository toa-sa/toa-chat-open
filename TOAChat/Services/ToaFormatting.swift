import Foundation

/// تنسيقات العرض الموحدة: أرقام لاتينية دائمًا مع أسماء عربية.
enum ToaFormatting {
    static let arabicLatinDigits = Locale(identifier: "ar_SA@numbers=latn")
    static let gregorian = Calendar(identifier: .gregorian)

    private static var style: Date.FormatStyle {
        Date.FormatStyle(locale: arabicLatinDigits, calendar: gregorian)
    }

    static func date(_ date: Date) -> String {
        date.formatted(style.day().month().year())
    }

    static func time(_ date: Date) -> String {
        date.formatted(style.hour().minute())
    }
}
