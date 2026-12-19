import XCTest
@testable import TOAChat

final class SmokeTests: XCTestCase {
    func testAppLanguageIsArabic() {
        XCTAssertEqual(Bundle.main.preferredLocalizations.first, "ar")
    }
}
