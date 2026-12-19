import Foundation

enum FormRules {
    static func isActive(_ field: AgentFormField, answers: [String: AgentFormValue]) -> Bool {
        if field.hidden == true { return false }
        guard let conditions = field.when, !conditions.isEmpty else { return true }
        return conditions.allSatisfy { cond in
            let answer = answers[cond.key]
            let matches: Bool
            switch (cond.value, cond.boolValue, cond.numberValue, answer) {
            case (let s?, _, _, .string(let a)): matches = s == a
            case (_, let b?, _, .bool(let a)): matches = b == a
            case (_, _, let n?, .number(let a)): matches = n == a
            case (let s?, _, _, nil): matches = false
            case (_, _, _, nil): matches = false
            default: matches = false
            }
            return cond.op == "neq" ? !matches : matches
        }
    }
    static func activeFields(_ form: AgentFormInfo, answers: [String: AgentFormValue]) -> [AgentFormField] {
        form.fields.filter { isActive($0, answers: answers) }
    }
    static func answerPayload(_ form: AgentFormInfo, answers: [String: AgentFormValue]) -> [String: AgentFormValue] {
        var out: [String: AgentFormValue] = [:]
        for field in activeFields(form, answers: answers) {
            if field.type == "external" || !["string", "number", "integer", "boolean", "multiselect"].contains(field.type) { continue }
            if let value = answers[field.key] { out[field.key] = value }
        }
        return out
    }
    static func validate(_ form: AgentFormInfo, answers: [String: AgentFormValue]) -> [String: String] {
        var errors: [String: String] = [:]
        for field in activeFields(form, answers: answers) {
            let value = answers[field.key]
            if field.required == true {
                let missing: Bool
                switch value {
                case .none: missing = true
                case .string(let s): missing = s.trimmingCharacters(in: .whitespaces).isEmpty
                case .strings(let a): missing = a.isEmpty
                default: missing = false
                }
                if missing { errors[field.key] = "هذا الحقل مطلوب."; continue }
            }
            if let value {
                switch (field.type, value) {
                case ("string", .string(let s)):
                    if let minL = field.minLength, s.count < minL { errors[field.key] = "النص أقصر من المطلوب." }
                    if let maxL = field.maxLength, s.count > maxL { errors[field.key] = "النص أطول من المسموح." }
                    if let pattern = field.pattern, let regex = try? NSRegularExpression(pattern: pattern), regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) == nil { errors[field.key] = "الصيغة غير صحيحة." }
                    if field.format == "email", !s.contains("@") { errors[field.key] = "بريد غير صالح." }
                    if field.format == "uri", URL(string: s) == nil { errors[field.key] = "رابط غير صالح." }
                case ("number", .number(let n)), ("integer", .number(let n)):
                    if let minV = field.minimum, n < minV { errors[field.key] = "القيمة أقل من الحد." }
                    if let maxV = field.maximum, n > maxV { errors[field.key] = "القيمة أكبر من الحد." }
                case ("multiselect", .strings(let a)):
                    if let minI = field.minItems, a.count < minI { errors[field.key] = "اختر عنصرًا واحدًا على الأقل." }
                    if let maxI = field.maxItems, a.count > maxI { errors[field.key] = "اخترت عناصر أكثر من المسموح." }
                default: break
                }
            }
        }
        return errors
    }
}
