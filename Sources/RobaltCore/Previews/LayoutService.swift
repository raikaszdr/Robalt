import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

public enum LayoutService {
    /// Pure layout calculation used by `tile` and unit tests.
    public static func layoutDescription(instances: [RobloxInstance], screenFrame: NSRect) -> [CGRect] {
        guard !instances.isEmpty else { return [] }
        let count = instances.count
        let width = screenFrame.width / CGFloat(count)
        return (0..<count).map { i in
            NSRect(
                x: screenFrame.origin.x + CGFloat(i) * width,
                y: screenFrame.origin.y,
                width: width,
                height: screenFrame.height
            )
        }
    }

    /// Exits fullscreen and sets equal AX frames for running instances.
    /// Converts a top-left-origin CG frame into AX screen coordinates (top-left origin).
    public static func axPosition(for frame: CGRect, screenFrame: NSRect) -> CGPoint {
        CGPoint(
            x: screenFrame.origin.x + frame.origin.x,
            y: screenFrame.origin.y + screenFrame.height - frame.origin.y - frame.height
        )
    }

    public static func tile(instances: [RobloxInstance], screenFrame: NSRect) throws {
        try tile(instances: instances, screenFrame: screenFrame, preset: .equal)
    }

    public static func tile(instances: [RobloxInstance], screenFrame: NSRect, preset: LayoutPreset) throws {
        // Prime the window-server connection before touching AX/ScreenCaptureKit.
        _ = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
        let frames = preset == .equal
            ? layoutDescription(instances: instances, screenFrame: screenFrame)
            : LayoutPreset.frames(for: preset, instances: instances.count, screenFrame: screenFrame)
        for (instance, frame) in zip(instances, frames) {
            guard let pid = instance.pid,
                  let app = NSRunningApplication(processIdentifier: pid) else { continue }
            let ax = AXUIElementCreateApplication(pid)
            var windows: CFTypeRef?
            guard AXUIElementCopyAttributeValue(ax, kAXWindowsAttribute as CFString, &windows) == .success,
                  let list = windows as? [AXUIElement] else { continue }
            for window in list {
                var fs: CFTypeRef?
                if AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &fs) == .success,
                   let isFullscreen = fs as? Bool, isFullscreen {
                    _ = AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanFalse!)
                    continue
                }
                var pos = axPosition(for: frame, screenFrame: screenFrame)
                var size = CGSize(width: frame.width, height: frame.height)
                guard let pv = AXValueCreate(.cgPoint, &pos), let sv = AXValueCreate(.cgSize, &size) else { continue }
                _ = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, pv)
                _ = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sv)
            }
            _ = app
        }
    }
}
