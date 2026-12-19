import XCTest
@testable import TOAChat

final class AboutContentTests: XCTestCase {
    func testCreditsUseOwnerAndBrandAccount() {
        XCTAssertEqual(Credits.owner, "Turki Bin Obaid")
        XCTAssertEqual(Credits.xHandle, "TOADigitalsa")
        XCTAssertEqual(Credits.xURL.absoluteString, "https://x.com/TOADigitalsa")
    }
    func testAboutCopyIsNeutral() {
        let all = [AboutContent.arabicName, AboutContent.englishName, AboutContent.tagline, AboutContent.ideaRow].joined(separator: " ")
        let toolName = String(data: Data(base64Encoded: "T3BlbkNsb2Rl")!, encoding: .utf8)!
        for banned in ["OpenRouter", "Venice", toolName, "AI"] {
            XCTAssertFalse(all.contains(banned))
        }
        XCTAssertEqual(AboutContent.tagline, "محادثات وأدوات في مكان واحد")
    }
}
