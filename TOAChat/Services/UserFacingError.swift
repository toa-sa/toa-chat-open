import Foundation

enum PasswordStrength: String {
    case weak, medium, strong
    var title: String {
        switch self {
        case .weak: return "ضعيفة"
        case .medium: return "متوسطة"
        case .strong: return "قوية"
        }
    }
    static func evaluate(_ password: String) -> PasswordStrength {
        let value = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count >= 8 else { return .weak }
        let hasLetter = value.rangeOfCharacter(from: .letters) != nil
        let hasNumber = value.rangeOfCharacter(from: .decimalDigits) != nil
        let hasSymbol = value.rangeOfCharacter(from: CharacterSet.alphanumerics.inverted) != nil
        let hasUpperAndLower = value.rangeOfCharacter(from: .uppercaseLetters) != nil && value.rangeOfCharacter(from: .lowercaseLetters) != nil
        if value.count >= 12 && hasLetter && hasNumber && (hasSymbol || hasUpperAndLower) { return .strong }
        if value.count >= 10 && hasLetter && hasNumber { return .medium }
        return .weak
    }
}

enum UserFacingError {
    private static func hasArabic(_ text: String) -> Bool {
        text.range(of: "[\u{0600}-\u{06FF}]", options: .regularExpression) != nil
    }

    static func friendly(_ message: String) -> String {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "تعذّر إكمال الطلب. أعد المحاولة." }
        let lower = trimmed.lowercased()
        if lower.contains("does not support video") || lower.contains("video input") || (lower.contains("cannot read") && lower.contains("video")) {
            return "هذا الموديل لا يدعم إدخال الفيديو. جرّب موديلًا آخر يدعم الفيديو، أو أرسل الفيديو في المحادثة المباشرة."
        }
        if lower.contains("does not support image") || lower.contains("image input") || (lower.contains("vision") && lower.contains("not support")) {
            return "هذا الموديل لا يدعم الصور. جرّب موديلًا يدعم الصور أو أزل الصورة."
        }
        if lower.contains("modality") && lower.contains("not support") {
            return "هذا الموديل لا يدعم نوع المرفق المرسل. جرّب موديلًا آخر أو أزل المرفق."
        }
        if lower.contains("context length") || lower.contains("context window") || lower.contains("maximum context") || lower.contains("too many tokens") {
            return "المحادثة أطول من سعة الموديل. جرّب تلخيصها أو بدء محادثة جديدة."
        }
        if lower.contains("rate limit") || lower.contains("too many requests") || lower.contains("429") {
            return "المزوّد مضغوط الآن. أعد المحاولة بعد قليل."
        }
        if lower.contains("insufficient") || lower.contains("quota") || lower.contains("credit") || lower.contains("402") {
            return "الرصيد غير كافٍ لدى المزوّد. راجع الرصيد أو بدّل الموديل."
        }
        if lower.contains("invalid api key") || lower.contains("incorrect api key") || lower.contains("unauthorized") || lower.contains("401") {
            return "المفتاح أو كلمة السر غير صحيحة. راجع الإعدادات."
        }
        if lower.contains("session already exists") || lower.contains("already exists") {
            return "هذه الجلسة موجودة مسبقًا على الماك."
        }
        if lower.contains("timeout") || lower.contains("timed out") {
            return "انتهت مهلة الطلب. تأكد من الاتصال ثم أعد المحاولة."
        }
        if hasArabic(trimmed) { return trimmed }
        return "تعذّر إكمال الطلب من خدمة الماك. أعد المحاولة."
    }

    static func friendlyContent(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let explicitModelError = lower.hasPrefix("error:")
            || lower.contains("does not support video input")
            || lower.contains("does not support image input")
            || lower.contains("this model does not support")
            || (lower.contains("cannot read") && (lower.contains("video") || lower.contains("image")) && lower.contains("support"))
        guard explicitModelError else { return text }
        return friendly(trimmed)
    }
}
