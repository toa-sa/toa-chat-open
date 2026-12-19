import Foundation
import IOKit.pwr_mgt

protocol SleepHolding: AnyObject {
    var isHolding: Bool { get }
    func start() throws
    func stop()
}

enum SleepGuardError: Error, Equatable {
    case assertionFailed(Int32)
}

/// يمنع نوم الماك عبر IOPMAssertion — بلا صلاحيات مدير وبلا طرفية.
final class IOPMSleepGuard: SleepHolding {
    private var assertionID: IOPMAssertionID = 0
    private(set) var isHolding = false

    func start() throws {
        guard !isHolding else { return }
        var id: IOPMAssertionID = 0
        let reason = "TOA connection dashboard keeping the Mac awake" as CFString
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &id
        )
        guard result == kIOReturnSuccess else { throw SleepGuardError.assertionFailed(result) }
        assertionID = id
        isHolding = true
    }

    func stop() {
        guard isHolding else { return }
        IOPMAssertionRelease(assertionID)
        assertionID = 0
        isHolding = false
    }

    deinit {
        if isHolding { IOPMAssertionRelease(assertionID) }
    }
}
