import XCTest
@testable import TOAChat

final class MarkdownBlockParserTests: XCTestCase {
    func testParsesHeadingCodeAndList() {
        let blocks = MarkdownBlockParser.parse("# عنوان\n\nفقرة\n\n```swift\nlet x = 1\n```\n\n- عنصر")
        XCTAssertEqual(blocks, [
            .heading(1, "عنوان"),
            .paragraph("فقرة"),
            .code(language: "swift", text: "let x = 1"),
            .listItem(ordered: false, text: "عنصر")
        ])
    }
    func testSquareBulletLinesAreListItems() {
        let blocks = MarkdownBlockParser.parse("■ عنصر أول\n■ عنصر ثاني")
        XCTAssertEqual(blocks, [.listItem(ordered: false, text: "عنصر أول"), .listItem(ordered: false, text: "عنصر ثاني")])
    }

    func testRawHTMLStaysPlainText() {
        let blocks = MarkdownBlockParser.parse("<b>نص</b>")
        XCTAssertEqual(blocks, [.paragraph("<b>نص</b>")])
        XCTAssertEqual(MarkdownBlockParser.inline("<b>نص</b>"), "<b>نص</b>")
    }
}
