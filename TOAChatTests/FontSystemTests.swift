import XCTest
import SwiftUI
import UIKit
@testable import TOAChat

final class FontSystemTests: XCTestCase {
    override func setUpWithError() throws {
        XCTAssertTrue(ToaFonts.register())
    }

    private func expectedPlexFaces() -> [ToaFont.PlexWeight: (postScriptName: String, face: String)] {
        [
            .regular: ("IBMPlexSansArabic", "Regular"),
            .medium: ("IBMPlexSansArabic-Medm", "Medium"),
            .semiBold: ("IBMPlexSansArabic-SmBld", "SemiBold"),
            .bold: ("IBMPlexSansArabic-Bold", "Bold")
        ]
    }

    func testPlexAndMonoFontFilesAreBundledAndRegistered() {
        for name in [
            "IBMPlexSansArabic-Regular", "IBMPlexSansArabic-Medium",
            "IBMPlexSansArabic-SemiBold", "IBMPlexSansArabic-Bold",
            "IBMPlexMono-Regular"
        ] {
            XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: "ttf"), "missing \(name)")
        }
        let expected = expectedPlexFaces()
        for weight in ToaFont.PlexWeight.allCases {
            guard let exp = expected[weight] else { XCTFail("missing expected weight"); continue }
            XCTAssertEqual(weight.rawValue, exp.postScriptName)
            let font = UIFont(name: weight.rawValue, size: 16)
            XCTAssertNotNil(font, "missing PostScript face \(weight.rawValue)")
            XCTAssertEqual(font?.fontName, exp.postScriptName)
            XCTAssertEqual(font?.fontDescriptor.object(forKey: .face) as? String, exp.face)
        }
        let mono = UIFont(name: ToaFont.monoPostScriptName, size: 13.5)
        XCTAssertNotNil(mono)
        XCTAssertEqual(mono?.fontName, "IBMPlexMono")
        XCTAssertEqual(mono?.fontDescriptor.object(forKey: .face) as? String, "Regular")
    }

    func testCairoPostScriptFontsAreRegisteredForUIKitControls() {
        XCTAssertNotNil(UIFont(name: "Cairo-Regular", size: 15))
        XCTAssertNotNil(UIFont(name: "Cairo-Regular_SemiBold", size: 15))
        XCTAssertNotNil(UIFont(name: "Cairo-Regular_Bold", size: 15))
        XCTAssertNotNil(UIFont(name: "Montserrat", size: 15))
    }

    func testComposerUIFontUsesPlexRegularAndScalesWithDynamicType() {
        let font = ToaFont.plexUIFont(16, .regular, relativeTo: .body, maximumPointSize: 28)
        XCTAssertEqual(font.fontName, "IBMPlexSansArabic")
        XCTAssertGreaterThanOrEqual(font.pointSize, 16)
        XCTAssertLessThanOrEqual(font.pointSize, 28)

        let base = UIFont(name: ToaFont.PlexWeight.regular.rawValue, size: 16)!
        let large = UIFontMetrics(forTextStyle: .body).scaledFont(
            for: base,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraLarge)
        )
        XCTAssertGreaterThan(large.pointSize, 16)
    }

    func testInlineStyledTextKeepsMixedSentenceInOnePlexFont() {
        let attr = InlineStyledText.make("النص English 123 والكود `let x = 1`", size: 16)
        let runs: [(text: String, font: Font)] = attr.runs.compactMap { run in
            guard let font = run.font else { return nil }
            return (String(attr[run.range].characters), font)
        }
        XCTAssertFalse(runs.isEmpty)
        XCTAssertTrue(runs.contains { $0.text.contains("النص") && $0.font == ToaFont.plex(16) })
        XCTAssertTrue(runs.contains { $0.text.contains("English") && $0.font == ToaFont.plex(16) })
        XCTAssertTrue(runs.contains { $0.text.contains("123") && $0.font == ToaFont.plex(16) })
        XCTAssertTrue(runs.contains { $0.text.contains("let x = 1") && $0.font == ToaFont.mono(14) })
        XCTAssertFalse(runs.contains { $0.font == ToaFont.montserrat(16) || $0.font == ToaFont.montserrat(15) })
    }

    func testInlineCodeFollowsSurroundingTextSize() {
        let heading = InlineStyledText.make("عنوان `let x = 1` مهم", size: 20, weight: .bold)
        let headingRuns: [(text: String, font: Font)] = heading.runs.compactMap { run in
            guard let font = run.font else { return nil }
            return (String(heading[run.range].characters), font)
        }
        XCTAssertTrue(headingRuns.contains { $0.text.contains("let x = 1") && $0.font == ToaFont.mono(18) })

        let quote = InlineStyledText.make("اقتباس `let y = 2` هنا", size: 14.5)
        let quoteRuns: [(text: String, font: Font)] = quote.runs.compactMap { run in
            guard let font = run.font else { return nil }
            return (String(quote[run.range].characters), font)
        }
        XCTAssertTrue(quoteRuns.contains { $0.text.contains("let y = 2") && $0.font == ToaFont.mono(12.5) })

        let tiny = InlineStyledText.make("`x`", size: 12)
        let tinyRuns: [(text: String, font: Font)] = tiny.runs.compactMap { run in
            guard let font = run.font else { return nil }
            return (String(tiny[run.range].characters), font)
        }
        XCTAssertTrue(tinyRuns.contains { $0.font == ToaFont.mono(12) })
    }

    func testInlineStyledTextUsesRealPlexWeightsForStrongText() {
        let attr = InlineStyledText.make("عادي **ثقيل** ومائل", size: 16)
        let runs: [(text: String, font: Font)] = attr.runs.compactMap { run in
            guard let font = run.font else { return nil }
            return (String(attr[run.range].characters), font)
        }
        XCTAssertTrue(runs.contains { $0.text.contains("عادي") && $0.font == ToaFont.plex(16, .regular) })
        XCTAssertTrue(runs.contains { $0.text.contains("ثقيل") && $0.font == ToaFont.plex(16, .bold) })
    }

    func testProductTypeLiteralsUseIdentityV3MinimumSize() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let features = repo.appendingPathComponent("TOAChat/Features")
        let regex = try NSRegularExpression(pattern: #"ToaFont\.(cairo|plex|montserrat)\(([0-9]+(?:\.[0-9]+)?)"#)
        let enumerator = FileManager.default.enumerator(at: features, includingPropertiesForKeys: nil)
        var checked = 0
        while let url = enumerator?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            let text = try String(contentsOf: url, encoding: .utf8)
            let ns = text as NSString
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let size = Double(ns.substring(with: match.range(at: 2))) ?? 0
                XCTAssertGreaterThanOrEqual(size, 12.5, "\(url.lastPathComponent): \(ns.substring(with: match.range))")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 100)
    }

    func testDatesUseLatinDigitsWithArabicNames() {
        let date = Date(timeIntervalSince1970: 1_765_830_000)
        let output = ToaFormatting.date(date)
        XCTAssertTrue(output.contains("15"))
        XCTAssertFalse(output.unicodeScalars.contains { (0x0660...0x0669).contains($0.value) })
        let time = ToaFormatting.time(date)
        XCTAssertFalse(time.unicodeScalars.contains { (0x0660...0x0669).contains($0.value) })
    }
}
