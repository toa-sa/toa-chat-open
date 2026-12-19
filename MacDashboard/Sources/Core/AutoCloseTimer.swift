import Foundation

/// مؤقت الإغلاق التلقائي لـ OpenTunnel. نموذج محض: لا يعرف شيئًا عن الوقت الحقيقي.
struct AutoCloseTimer: Equatable, Sendable {
    let deadline: Date

    static func starting(minutes: Int, now: Date) -> AutoCloseTimer {
        AutoCloseTimer(deadline: now.addingTimeInterval(TimeInterval(minutes) * 60))
    }

    func remaining(now: Date) -> TimeInterval {
        max(0, deadline.timeIntervalSince(now))
    }

    func isExpired(now: Date) -> Bool {
        now >= deadline
    }

    /// نص العدّاد بصيغة `د:ثث` بالأرقام اللاتينية.
    static func format(_ remaining: TimeInterval) -> String {
        let total = max(0, Int(remaining.rounded(.up)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
