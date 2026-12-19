import XCTest
@testable import TOAChatControl

final class ToolLocatorTests: XCTestCase {
    func testDirectoryNameIsDerivedNotLiteral() {
        let decoded = String(data: Data(base64Encoded: "b3BlbmNvZGU=")!, encoding: .utf8)
        XCTAssertEqual(ServiceTool.directoryName, decoded)
        XCTAssertFalse(ServiceTool.directoryName.isEmpty)
    }

    func testConfigPathIsUnderHomeConfig() {
        XCTAssertTrue(ServiceTool.configPath.hasSuffix("/.config/\(ServiceTool.directoryName)/service.json"))
    }

    func testDefaultPort() {
        XCTAssertEqual(ServiceTool.defaultPort, 49374)
    }

    func testAppSupportDirectoryUsesServiceName() {
        XCTAssertTrue(ServiceTool.appSupportDirectory.hasSuffix("/Library/Application Support/ai.\(ServiceTool.directoryName).desktop"))
    }

    func testPicksNewestCLIUnderVersionDirectories() throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("tool-locator-\(UUID().uuidString)")
        let cliDir = temp.appendingPathComponent("cli/2.5.1-arm64")
        try FileManager.default.createDirectory(at: cliDir, withIntermediateDirectories: true)
        let executable = cliDir.appendingPathComponent("\(ServiceTool.directoryName)-cli")
        try Data().write(to: executable)

        let found = ServiceTool.cliPath(inAppSupport: temp.path, lookupInPath: false)
        XCTAssertEqual(found, executable.path)

        try? FileManager.default.removeItem(at: temp)
    }

    func testReturnsNilWhenNothingFoundAndPathLookupDisabled() {
        XCTAssertNil(ServiceTool.cliPath(inAppSupport: "/definitely/not/here", lookupInPath: false))
    }
}
