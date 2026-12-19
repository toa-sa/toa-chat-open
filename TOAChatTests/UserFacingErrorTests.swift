import XCTest
@testable import TOAChat

final class UserFacingErrorTests: XCTestCase {
    func testVideoUnsupportedIsLocalized() {
        let raw = "ERROR: Cannot read video.mp4 (this model does not support video input). Inform the user."
        let result = UserFacingError.friendlyContent(raw)
        XCTAssertTrue(result.contains("لا يدعم إدخال الفيديو"))
    }

    func testNormalTextIsUntouched() {
        let text = "هذه رسالة عادية من الموديل."
        XCTAssertEqual(UserFacingError.friendlyContent(text), text)
    }

    func testNormalTextWithTechnicalTermsIsUntouched() {
        let text = "The context window and timeout settings are explained here."
        XCTAssertEqual(UserFacingError.friendlyContent(text), text)
        let explain = "إذا ظهر error: timeout فهذا يعني انتهاء المهلة."
        XCTAssertEqual(UserFacingError.friendlyContent(explain), explain)
    }

    func testServerErrorsAreLocalized() {
        XCTAssertTrue(UserFacingError.friendly("429 Too Many Requests").contains("مضغوط"))
        XCTAssertTrue(UserFacingError.friendly("401 Unauthorized").contains("غير صحيحة"))
        XCTAssertTrue(UserFacingError.friendly("maximum context length exceeded").contains("أطول من سعة"))
        XCTAssertTrue(UserFacingError.friendly("something unexpected in English").contains("تعذّر"))
    }

    func testPasswordStrength() {
        XCTAssertEqual(PasswordStrength.evaluate("12345678"), .weak)
        XCTAssertEqual(PasswordStrength.evaluate("Aa12345678"), .medium)
        XCTAssertEqual(PasswordStrength.evaluate("Aa123456789!"), .strong)
    }
}
