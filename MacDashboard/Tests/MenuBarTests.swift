import XCTest
import AppKit
@testable import TOAChatControl

@MainActor
final class MenuBarTests: XCTestCase {
    func testMenuBarSymbolIsConstant() {
        XCTAssertEqual(DashboardMenuBar.symbolName, "antenna.radiowaves.left.and.right")
        XCTAssertFalse(DashboardMenuBar.symbolName.isEmpty)
    }

    func testFindDashboardWindowByIdentifierOrTitle() {
        let other = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        other.identifier = NSUserInterfaceItemIdentifier("preferences")
        other.title = "الإعدادات"

        let byIdentifier = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        byIdentifier.identifier = NSUserInterfaceItemIdentifier("dashboard")
        byIdentifier.title = ""

        let bySuffix = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        bySuffix.identifier = NSUserInterfaceItemIdentifier("main-dashboard")
        bySuffix.title = ""

        let byTitle = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        byTitle.identifier = NSUserInterfaceItemIdentifier("unknown")
        byTitle.title = DashboardMenuBar.windowTitle

        XCTAssertNil(DashboardMenuBar.findDashboardWindow(in: [other]))
        XCTAssertTrue(DashboardMenuBar.findDashboardWindow(in: [other, byIdentifier]) === byIdentifier)
        XCTAssertTrue(DashboardMenuBar.findDashboardWindow(in: [byTitle]) === byTitle)
        XCTAssertTrue(DashboardMenuBar.findDashboardWindow(in: [other, byTitle, bySuffix]) === byTitle)
        XCTAssertTrue(DashboardMenuBar.findDashboardWindow(in: [other, bySuffix]) === bySuffix)
    }
}
