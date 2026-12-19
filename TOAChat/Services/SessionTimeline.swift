import Foundation

struct SessionDayGroup: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let sessions: [AgentSessionSummary]
}

enum SessionTimeline {
    static func activityDate(_ session: AgentSessionSummary, fallback: Date = Date()) -> Date {
        if let milliseconds = session.time?.updated ?? session.time?.created, milliseconds > 0 {
            return Date(timeIntervalSince1970: milliseconds / 1000)
        }
        return fallback
    }

    static func groups(
        sessions: [AgentSessionSummary],
        calendar: Calendar = .current,
        now: Date = Date()
    ) -> [SessionDayGroup] {
        var buckets: [Date: [AgentSessionSummary]] = [:]
        for session in sessions {
            let day = calendar.startOfDay(for: activityDate(session, fallback: now))
            buckets[day, default: []].append(session)
        }
        let sortedDays = buckets.keys.sorted(by: >)
        return sortedDays.map { day in
            let ordered = (buckets[day] ?? []).sorted { activityDate($0, fallback: now) > activityDate($1, fallback: now) }
            let key: String
            let title: String
            if calendar.isDate(day, inSameDayAs: now) {
                key = "today"
                title = "اليوم"
            } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
                      calendar.isDate(day, inSameDayAs: yesterday) {
                key = "yesterday"
                title = "أمس"
            } else {
                key = "day-\(day.timeIntervalSince1970)"
                title = ToaFormatting.date(day)
            }
            return SessionDayGroup(id: key, title: title, sessions: ordered)
        }
    }
}
