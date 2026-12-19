import XCTest
@testable import TOAChatControl

final class PowerInfoTests: XCTestCase {
    func testParsesSleepValueAndHolders() {
        let text = """
        System-wide power settings:
        Currently in use:
         sleep                1 (sleep prevented by powerd, coreaudiod)
         displaysleep         60
        """
        let info = PowerInfoReader.parse(text)
        XCTAssertEqual(info.sleepMinutes, 1)
        XCTAssertEqual(info.preventedBy, ["powerd", "coreaudiod"])
    }

    func testParsesZeroSleep() {
        XCTAssertEqual(PowerInfoReader.parse(" sleep                0").sleepMinutes, 0)
    }

    func testNoHoldersWhenNoParentheses() {
        XCTAssertTrue(PowerInfoReader.parse(" sleep                1").preventedBy.isEmpty)
    }

    func testUnknownWhenSleepLineMissing() {
        XCTAssertNil(PowerInfoReader.parse("Standby Enabled: 0").sleepMinutes)
    }

    func testDoesNotConfuseDisplaysleep() {
        XCTAssertNil(PowerInfoReader.parse(" displaysleep         60").sleepMinutes)
    }

    func testReadUsesPmset() throws {
        let runner = FakeRunner(results: [CommandResult(exitCode: 0, stdout: " sleep                0", stderr: "")])
        _ = try PowerInfoReader.read(runner: runner)
        XCTAssertEqual(runner.lastCall?.executable, "/usr/bin/pmset")
        XCTAssertEqual(runner.lastCall?.arguments, ["-g"])
    }

    func testSleepGuardTogglesRealAssertion() throws {
        let guardHolder = IOPMSleepGuard()
        XCTAssertFalse(guardHolder.isHolding)
        try guardHolder.start()
        XCTAssertTrue(guardHolder.isHolding)
        try guardHolder.start() // idempotent
        XCTAssertTrue(guardHolder.isHolding)
        guardHolder.stop()
        XCTAssertFalse(guardHolder.isHolding)
    }
}
