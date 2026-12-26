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
    public static func tile(instances: [RobloxInstance], screenFrame: NSRect) throws {
        // Prime the window-server connection before touching AX/ScreenCaptureKit.
        _ = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
        let frames = layoutDescription(instances: instances, screenFrame: screenFrame)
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
                var pos = CGPoint(x: frame.origin.x, y: frame.origin.y + (screenFrame.height - frame.height))
                var size = CGSize(width: frame.width, height: frame.height)
                guard let pv = AXValueCreate(.cgPoint, &pos), let sv = AXValueCreate(.cgSize, &size) else { continue }
                _ = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, pv)
                _ = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sv)
            }
            _ = app
        }
    }
}
