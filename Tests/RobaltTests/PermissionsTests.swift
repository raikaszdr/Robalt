import Foundation
@testable import RobaltCore

func runPermissionsTests() {
    test("missingScreenRecordingIsReportedWithRemediation") {
        let state = PermissionState(screenRecording: false, accessibility: true)
        try expect(!state.allGranted, "allGranted should be false")
        try expect(state.remediation.count == 1, "expected 1 remediation")
        try expect(state.remediation[0].localizedCaseInsensitiveContains("screen recording"),
                   "remediation should name Screen Recording: \(state.remediation)")
        try expect(state.remediation[0].localizedCaseInsensitiveContains("system settings"),
                   "remediation should point to System Settings")
    }

    test("missingAccessibilityIsReportedWithRemediation") {
        let state = PermissionState(screenRecording: true, accessibility: false)
        try expect(!state.allGranted, "allGranted should be false")
        try expect(state.remediation.count == 1, "expected 1 remediation")
        try expect(state.remediation[0].localizedCaseInsensitiveContains("accessibility"),
                   "remediation should name Accessibility: \(state.remediation)")
    }

    test("bothMissingReportsTwoRemediations") {
        let state = PermissionState(screenRecording: false, accessibility: false)
        try expect(!state.allGranted, "allGranted should be false")
        try expect(state.remediation.count == 2, "expected 2 remediations")
    }

    test("allGrantedHasNoRemediation") {
        let state = PermissionState(screenRecording: true, accessibility: true)
        try expect(state.allGranted, "allGranted should be true")
        try expect(state.remediation.isEmpty, "expected no remediations")
    }

    test("missingScreenRecordingRequestsOnlyScreenRecording") {
        let needed = PermissionRequests.needed(for: PermissionState(screenRecording: false, accessibility: true))
        try expect(needed == [.screenRecording], "expected only .screenRecording, got \(needed)")
    }

    test("bothMissingRequestsScreenRecordingBeforeAccessibility") {
        let needed = PermissionRequests.needed(for: PermissionState(screenRecording: false, accessibility: false))
        try expect(needed == [.screenRecording, .accessibility], "expected screen recording first, got \(needed)")
    }

    test("allGrantedRequestsNothing") {
        let needed = PermissionRequests.needed(for: PermissionState(screenRecording: true, accessibility: true))
        try expect(needed.isEmpty, "expected no requests, got \(needed)")
    }
}
