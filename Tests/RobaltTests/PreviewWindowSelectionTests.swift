import CoreGraphics
import Foundation
@testable import RobaltCore

func runPreviewWindowSelectionTests() {
    test("bestWindowIDChoosesLargestWindowForTargetPID") {
        let entries: [[String: Any]] = [
            [kCGWindowOwnerPID as String: 20315, kCGWindowNumber as String: 111,
             kCGWindowBounds as String: ["Height": 32, "Width": 1440]],
            [kCGWindowOwnerPID as String: 9999, kCGWindowNumber as String: 222,
             kCGWindowBounds as String: ["Height": 900, "Width": 1440]],
            [kCGWindowOwnerPID as String: 20315, kCGWindowNumber as String: 333,
             kCGWindowBounds as String: ["Height": 900, "Width": 1440]]
        ]
        try expect(PreviewWindowSelection.bestWindowID(in: entries, for: 20315) == 333,
                   "expected window 333, got \(String(describing: PreviewWindowSelection.bestWindowID(in: entries, for: 20315)))")
    }

    test("bestWindowIDIgnoresSmallAndOtherPIDWindows") {
        let entries: [[String: Any]] = [
            [kCGWindowOwnerPID as String: 20315, kCGWindowNumber as String: 111,
             kCGWindowBounds as String: ["Height": 32, "Width": 1440]],
            [kCGWindowOwnerPID as String: 9999, kCGWindowNumber as String: 222,
             kCGWindowBounds as String: ["Height": 900, "Width": 1440]]
        ]
        try expect(PreviewWindowSelection.bestWindowID(in: entries, for: 20315) == nil,
                   "expected no capturable window for pid 20315")
    }
}
