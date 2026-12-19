import XCTest

final class TOAChatUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testHomeTabsSettingsAndAbout() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["المحادثات"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["جهازي"].exists)
        XCTAssertTrue(app.buttons["الإعدادات"].exists)

        app.buttons["الإعدادات"].tap()
        XCTAssertTrue(app.staticTexts["الخدمات"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["البحث في الويب"].exists)
        XCTAssertTrue(app.staticTexts["لغات الرد: العربية والإنجليزية"].exists)

        app.swipeUp()
        let about = app.staticTexts["عن التطبيق"].firstMatch
        about.tap()
        XCTAssertTrue(app.staticTexts["عن التطبيق"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["تُوَا شات"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "TOA Chat")).firstMatch.exists)
        app.buttons["تم"].firstMatch.tap()
    }

    func testComposerAttachmentSheetAndModelSetupPrompt() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["المحادثات"].waitForExistence(timeout: 10))
        let plus = app.buttons["إضافة مرفق"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        plus.tap()
        XCTAssertTrue(app.staticTexts["إضافة مرفق"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["الصور"].exists)
        XCTAssertTrue(app.staticTexts["الملفات"].exists)
        app.swipeDown()
        XCTAssertTrue(app.buttons["تسجيل صوتي"].waitForExistence(timeout: 5))
    }
    func testDarkThemeWithLargeTextRenders() {
        let app = XCUIApplication()
        app.launchEnvironment["UITEST_THEME"] = "charcoal"
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        XCTAssertTrue(app.buttons["المحادثات"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["جهازي"].exists)
        app.buttons["الإعدادات"].tap()
        XCTAssertTrue(app.staticTexts["الخدمات"].waitForExistence(timeout: 5))
    }

    func testDeviceSetupGuideIsVisible() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["الإعدادات"].waitForExistence(timeout: 10))
        app.buttons["الإعدادات"].tap()
        let deviceRow = app.staticTexts["عنوان الخدمة وكلمة السر والنقل"].firstMatch
        XCTAssertTrue(deviceRow.waitForExistence(timeout: 5))
        deviceRow.tap()
        XCTAssertTrue(app.staticTexts["ما هو OpenTunnel؟"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "فعّل الربط البعيد")).firstMatch.exists)
    }

}

extension TOAChatUITests {
    func testMicrophoneButtonDoesNotCrash() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["المحادثات"].waitForExistence(timeout: 10))
        let mic = app.buttons["تسجيل صوتي"].firstMatch
        XCTAssertTrue(mic.waitForExistence(timeout: 5))
        mic.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<3 {
            if springboard.alerts.firstMatch.waitForExistence(timeout: 2) {
                let alert = springboard.alerts.firstMatch
                let allow = alert.buttons.matching(NSPredicate(format: "label IN %@", ["السماح", "موافق", "OK", "Allow", "Allow While Using App", "السماح أثناء استخدام التطبيق"])).firstMatch
                if allow.exists { allow.tap() } else if alert.buttons.count > 0 { alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
                sleep(1)
            }
        }
        sleep(2)
        XCTAssertEqual(app.state, .runningForeground)
        if app.buttons["إيقاف التسجيل"].firstMatch.exists {
            app.buttons["إيقاف التسجيل"].firstMatch.tap()
            sleep(1)
        }
        XCTAssertEqual(app.state, .runningForeground)
    }
}
