import Foundation
import IOKit.pwr_mgt

struct IdleSleepAssertion {
    private let type: String
    private let name: String
    private var id: IOPMAssertionID?

    init(type: String, name: String) {
        self.type = type
        self.name = name
    }

    var isActive: Bool { id != nil }

    mutating func setActive(_ active: Bool) {
        if active, id == nil {
            var newID: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(
                type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                name as CFString, &newID
            )
            if result == kIOReturnSuccess { id = newID }
        } else if !active, let id {
            IOPMAssertionRelease(id)
            self.id = nil
        }
    }
}
