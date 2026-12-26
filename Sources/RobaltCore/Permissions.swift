import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

public struct PermissionState: Equatable, Sendable {
    public var screenRecording: Bool
    public var accessibility: Bool

    public init(screenRecording: Bool, accessibility: Bool) {
        self.screenRecording = screenRecording
        self.accessibility = accessibility
    }

    public var allGranted: Bool { screenRecording && accessibility }

    public var remediation: [String] {
        var messages: [String] = []
        if !screenRecording {
            messages.append("Screen Recording is off. Open System Settings → Privacy & Security → Screen Recording, turn on Robalt, then relaunch.")
        }
        if !accessibility {
            messages.append("Accessibility is off. Open System Settings → Privacy & Security → Accessibility, turn on Robalt, then relaunch.")
        }
        return messages
    }
}

public enum Permissions {
    public static func current() -> PermissionState {
        PermissionState(
            screenRecording: CGPreflightScreenCaptureAccess(),
            accessibility: AXIsProcessTrusted()
        )
    }

    /// Triggers the system permission prompts when missing and returns the resulting state.
    /// Calling the request API is what registers the app in System Settings → Privacy & Security.
    public static func requestIfNeeded() -> PermissionState {
        for kind in PermissionRequests.needed(for: current()) {
            switch kind {
            case .screenRecording:
                _ = CGRequestScreenCaptureAccess()
            case .accessibility:
                let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(options)
            }
        }
        return current()
    }

    public static func openSettings(for permission: PermissionKind) {
        let urlString: String
        switch permission {
        case .screenRecording:
            urlString = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        case .accessibility:
            urlString = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        }
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }

    public enum PermissionKind {
        case screenRecording, accessibility
    }
}

/// Which system permission prompts still need to be triggered for the given state.
public enum PermissionRequests {
    public static func needed(for state: PermissionState) -> [Permissions.PermissionKind] {
        var result: [Permissions.PermissionKind] = []
        if !state.screenRecording { result.append(.screenRecording) }
        if !state.accessibility { result.append(.accessibility) }
        return result
    }
}
