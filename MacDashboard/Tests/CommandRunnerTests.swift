import XCTest
@testable import TOAChatControl

final class CommandRunnerTests: XCTestCase {
    func testCapturesStandardOutput() throws {
        let result = try ProcessRunner().run("/bin/echo", ["مرحبا"])
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertEqual(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), "مرحبا")
    }

    func testReportsNonZeroExitCodeWithoutThrowing() throws {
        let result = try ProcessRunner().run("/usr/bin/false", [])
        XCTAssertNotEqual(result.exitCode, 0)
    }

    func testCapturesStandardError() throws {
        let result = try ProcessRunner().run("/bin/sh", ["-c", "echo خطأ 1>&2"])
        XCTAssertTrue(result.stderr.contains("خطأ"))
    }

    func testThrowsOnMissingExecutable() {
        XCTAssertThrowsError(try ProcessRunner().run("/definitely/not/here", []))
    }

    func testChildProcessGetsTERMEnvironment() throws {
        let result = try ProcessRunner().run("/bin/sh", ["-c", "echo \"$TERM\""])
        XCTAssertFalse(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
