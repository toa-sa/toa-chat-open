import Foundation

enum HealthLevel: Equatable, Sendable {
    case ok
    case warn
    case bad
}

/// يجمع حالات الأجزاء في سطر واحد عربي يشرح السبب. الأولوية: مشكلة تمنع الاتصال أولًا.
enum HealthSummary {
    static let sleepWarningThresholdMinutes = 5

    static func evaluate(
        service: ServiceHealth,
        tailscale: TailscaleInfo?,
        tunnelOpen: Bool,
        sleepSuspended: Bool,
        power: PowerInfo?,
        localAvailable: Bool = false
    ) -> (level: HealthLevel, text: String) {
        switch service {
        case .unreachable:
            return (.bad, "خدمة الماك ما ترد. تأكد أنها شغالة على هذا الجهاز.")
        case .unauthorized:
            return (.bad, "الخدمة ترد لكن كلمة السر غير مطابقة. راجع الإعدادات.")
        case .running:
            break
        }

        if tunnelOpen, let tailscale, tailscale.backend == .running {
            return (.warn, "Tailscale وOpenTunnel شغالان معًا والباب العام مفتوح. أوقف OpenTunnel.")
        }

        if tunnelOpen {
            return (.warn, "الباب العام مفتوح على الإنترنت. يفضّل تقفله.")
        }

        if let tailscale, tailscale.backend != .running, !localAvailable {
            switch tailscale.backend {
            case .stopped:
                return (.warn, "Tailscale متوقف. الجوال ما يوصل الماك.")
            case .needsLogin:
                return (.warn, "Tailscale يحتاج تسجيل دخول.")
            case .unknown(let value):
                return (.warn, "Tailscale في حالة غير معروفة (\(value)).")
            case .running:
                break
            }
        }

        if !sleepSuspended, let power, power.preventedBy.isEmpty, let minutes = power.sleepMinutes, minutes < sleepWarningThresholdMinutes {
            return (.warn, "الماك ينام بعد \(minutes) دقيقة. شغّل منع النوم.")
        }

        if let tailscale, tailscale.backend == .running, !tailscale.httpsEnabled, !localAvailable {
            return (.warn, "Tailscale جاهز لكن شهادات HTTPS مو مفعّلة، فالجوال ما يوصل.")
        }

        return (.ok, "كل شي سليم. الاتصال جاهز.")
    }
}
