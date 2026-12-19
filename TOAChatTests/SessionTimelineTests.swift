import XCTest
@testable import TOAChat

final class SessionTimelineTests: XCTestCase {
    private func session(id: String, created: Double, updated: Double? = nil) -> AgentSessionSummary {
        AgentSessionSummary(
            id: id,
            projectID: nil,
            title: id,
            agent: nil,
            model: nil,
            time: AgentTime(created: created, updated: updated, completed: nil, ran: nil),
            location: nil
        )
    }

    func testUsesUpdatedTimeAndSortsTodayFirst() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_797_490_000) // 2026-12-17 ~
        let ms: (Double) -> Double = { $0 }
        let yesterday = now.addingTimeInterval(-86_400)
        let threeDaysAgo = now.addingTimeInterval(-3 * 86_400)
        let sessions = [
            session(id: "old-created-recent-update", created: threeDaysAgo.timeIntervalSince1970 * 1000, updated: now.timeIntervalSince1970 * 1000),
            session(id: "today-older", created: now.addingTimeInterval(-7200).timeIntervalSince1970 * 1000, updated: now.addingTimeInterval(-3600).timeIntervalSince1970 * 1000),
            session(id: "yesterday", created: yesterday.timeIntervalSince1970 * 1000, updated: yesterday.timeIntervalSince1970 * 1000)
        ]
        let groups = SessionTimeline.groups(sessions: sessions, calendar: calendar, now: now)
        XCTAssertEqual(groups.map(\.id), ["today", "yesterday"])
        XCTAssertEqual(groups[0].title, "اليوم")
        XCTAssertEqual(groups[1].title, "أمس")
        XCTAssertEqual(groups[0].sessions.map(\.id), ["old-created-recent-update", "today-older"])
    }

    func testMissingTimesFallBackToToday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_797_490_000)
        let s = AgentSessionSummary(id: "s", projectID: nil, title: "s", agent: nil, model: nil, time: nil, location: nil)
        let groups = SessionTimeline.groups(sessions: [s], calendar: calendar, now: now)
        XCTAssertEqual(groups.map(\.id), ["today"])
    }
}
