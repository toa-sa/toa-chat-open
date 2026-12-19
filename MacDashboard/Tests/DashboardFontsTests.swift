import XCTest
import AppKit
@testable import TOAChatControl

final class DashboardFontsTests: XCTestCase {
    private func expectedPlexFaces() -> [DashboardFonts.PlexWeight: (postScriptName: String, face: String)] {
        [
            .regular: ("IBMPlexSansArabic", "Regular"),
            .medium: ("IBMPlexSansArabic-Medm", "Medium"),
            .semiBold: ("IBMPlexSansArabic-SmBld", "SemiBold"),
            .bold: ("IBMPlexSansArabic-Bold", "Bold")
        ]
    }

    func testPlexFontFilesAreBundledAndRegistered() {
        XCTAssertTrue(DashboardFonts.register())
        for name in [
            "IBMPlexSansArabic-Regular", "IBMPlexSansArabic-Medium",
            "IBMPlexSansArabic-SemiBold", "IBMPlexSansArabic-Bold"
        ] {
            XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: "ttf"), "missing \(name)")
        }
        let expected = expectedPlexFaces()
        for weight in DashboardFonts.PlexWeight.allCases {
            guard let exp = expected[weight] else { XCTFail("missing expected weight"); continue }
            XCTAssertEqual(weight.rawValue, exp.postScriptName)
            let font = NSFont(name: weight.rawValue, size: 13)
            XCTAssertNotNil(font, "missing PostScript face \(weight.rawValue)")
            XCTAssertEqual(font?.fontName, exp.postScriptName)
            XCTAssertEqual(font?.fontDescriptor.object(forKey: .face) as? String, exp.face)
        }
    }

    func testCairoAndMontserratRemainBundled() {
        for name in ["Cairo[slnt,wght]", "Montserrat[wght]"] {
            XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: "ttf"), "missing \(name)")
        }
    }

    func testPlexMonoIsNotPartOfDashboard() {
        XCTAssertFalse(DashboardFonts.files.contains("IBMPlexMono-Regular"))
        XCTAssertNil(Bundle.main.url(forResource: "IBMPlexMono-Regular", withExtension: "ttf"))
    }
}
