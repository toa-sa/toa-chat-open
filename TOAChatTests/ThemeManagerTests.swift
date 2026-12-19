import XCTest
@testable import TOAChat

final class ThemeManagerTests: XCTestCase {
    func testDefaultIsSystem() {
        UserDefaults.standard.removeObject(forKey: "themeMode")
        XCTAssertEqual(ThemeManager.current(), .system)
    }
    func testUnknownRawFallsBackToSystem() {
        XCTAssertEqual(ThemeMode(rawValue: "bogus"), nil)
        XCTAssertEqual(ThemeManager.mode(from: "bogus"), .system)
    }
    func testAllCasesOrder() {
        XCTAssertEqual(ThemeMode.allCases, [.system, .ivory, .charcoal])
    }
}
