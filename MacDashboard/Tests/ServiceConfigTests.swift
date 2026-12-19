import XCTest
@testable import TOAChatControl

final class ServiceConfigTests: XCTestCase {
    func testReadsRemotePresentAndCustomPort() throws {
        let config = try ServiceConfigReader.read(json: #"{"password":"p","remote":{"route":"abc"},"port":5050}"#)
        XCTAssertTrue(config.hasRemote)
        XCTAssertEqual(config.port, 5050)
        XCTAssertEqual(config.password, "p")
    }

    func testDefaultsPortAndReportsRemoteAbsent() throws {
        let config = try ServiceConfigReader.read(json: #"{"password":"p","remoteAccepted":true}"#)
        XCTAssertFalse(config.hasRemote)
        XCTAssertEqual(config.port, ServiceTool.defaultPort)
    }

    func testEmptyRemoteObjectCountsAsClosed() throws {
        let config = try ServiceConfigReader.read(json: #"{"remote":{}}"#)
        XCTAssertFalse(config.hasRemote)
    }

    func testMalformedJSONThrows() {
        XCTAssertThrowsError(try ServiceConfigReader.read(json: "ليس JSON"))
    }

    func testReadFromFileAndMissingFileThrows() throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("cfg-\(UUID().uuidString).json")
        try #"{"password":"x","remote":{"route":"abc"}}"#.write(to: temp, atomically: true, encoding: .utf8)
        XCTAssertTrue(try ServiceConfigReader.read(fromFile: temp.path).hasRemote)
        try? FileManager.default.removeItem(at: temp)
        XCTAssertThrowsError(try ServiceConfigReader.read(fromFile: "/definitely/not/here.json"))
    }
}
