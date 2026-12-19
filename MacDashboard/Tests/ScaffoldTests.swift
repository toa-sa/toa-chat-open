import XCTest
import AppKit
import SwiftUI
@testable import TOAChatControl

final class ScaffoldTests: XCTestCase {
    func testPaletteUsesOfficialToaTokens() {
        XCTAssertNotNil(ToaPalette.brandGreen.cgColor)
        XCTAssertNotNil(ToaPalette.gold.cgColor)
        XCTAssertNotNil(ToaPalette.ivory.cgColor)

        XCTAssertEqual(ToaPalette.brandGreen, ToaColor.brandUiGreen)
        XCTAssertEqual(ToaPalette.gold, ToaColor.brandGold)
        XCTAssertEqual(ToaPalette.goldInk, ToaColor.brandGoldInk)
        XCTAssertEqual(ToaPalette.ivory, ToaColor.brandIvory)
        XCTAssertEqual(ToaPalette.page, ToaColor.surfaceSunken)
        XCTAssertEqual(ToaPalette.card, ToaColor.background)
        XCTAssertEqual(ToaPalette.ink, ToaColor.textPrimary)
        XCTAssertEqual(ToaPalette.secondaryText, ToaColor.textSecondary)
        XCTAssertEqual(ToaPalette.border, ToaColor.border)
        XCTAssertEqual(ToaPalette.accentSoft, ToaColor.accentSoft)
        XCTAssertEqual(ToaPalette.success, ToaColor.success)
        XCTAssertEqual(ToaPalette.warning, ToaColor.warning)
        XCTAssertEqual(ToaPalette.warningSoft, ToaColor.warningSoft)
        XCTAssertEqual(ToaPalette.warningBorder, ToaColor.warningBorder)
        XCTAssertEqual(ToaPalette.warningText, ToaColor.warningText)
        XCTAssertEqual(ToaPalette.error, ToaColor.error)
        XCTAssertEqual(ToaPalette.errorSoft, ToaColor.errorSoft)
        XCTAssertEqual(ToaPalette.errorBorder, ToaColor.errorBorder)
        XCTAssertEqual(ToaPalette.info, ToaColor.info)
    }

    func testAppShellAndCardRadiiMatchIdentityV31() {
        XCTAssertEqual(ToaLayout.Radius.card, 16)
        XCTAssertEqual(ToaLayout.Radius.field, 12)
    }

    func testIdentityAssetsAreBundled() {
        XCTAssertNotNil(NSImage(named: "TOASymbolWhiteGold"))
        XCTAssertNotNil(NSImage(named: "TOA-DataTrace-Tile"))
    }

    func testMacDashboardVersionMatchesIdentityRound() {
        let info = Bundle.main.infoDictionary
        XCTAssertEqual(info?["CFBundleShortVersionString"] as? String, "1.3")
        XCTAssertEqual(info?["CFBundleVersion"] as? String, "5")
    }
}
