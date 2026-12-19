import Foundation

/// يتتبع المحادثات المفتوحة حاليًا حتى لا ينقلها الطابور التلقائي أثناء العمل عليها.
@MainActor
final class ActiveChatRegistry {
    static let shared = ActiveChatRegistry()
    private var activeIDs: Set<UUID> = []

    func enter(_ threadID: UUID) { activeIDs.insert(threadID) }
    func leave(_ threadID: UUID) { activeIDs.remove(threadID) }
    func isActive(_ threadID: UUID) -> Bool { activeIDs.contains(threadID) }
}
