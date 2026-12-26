import CoreGraphics
import Foundation

public struct MacroTargetWindow: Sendable {
    public let origin: CGPoint
    public let size: CGSize

    public init(origin: CGPoint, size: CGSize) {
        self.origin = origin
        self.size = size
    }
}

public enum MacroCoordinate {
    public static func relativePoint(for screenPoint: CGPoint, windowOrigin: CGPoint) -> CGPoint {
        CGPoint(x: screenPoint.x - windowOrigin.x, y: screenPoint.y - windowOrigin.y)
    }

    public static func screenPoint(for relativePoint: CGPoint, windowOrigin: CGPoint) -> CGPoint {
        CGPoint(x: relativePoint.x + windowOrigin.x, y: relativePoint.y + windowOrigin.y)
    }

    /// Maps a source-window-relative point into the target window, scaling by size ratio and clamping inside bounds.
    public static func mappedPoint(for relativePoint: CGPoint, sourceSize: CGSize,
                                   target: MacroTargetWindow) -> CGPoint {
        let sx = sourceSize.width > 0 ? target.size.width / sourceSize.width : 1
        let sy = sourceSize.height > 0 ? target.size.height / sourceSize.height : 1
        var x = relativePoint.x * sx
        var y = relativePoint.y * sy
        if target.size.width > 0 { x = min(max(x, 0), target.size.width) }
        if target.size.height > 0 { y = min(max(y, 0), target.size.height) }
        return CGPoint(x: target.origin.x + x, y: target.origin.y + y)
    }
}

public enum MacroTimeline {
    /// Nanosecond gaps between consecutive events; the first gap is the first event's offset.
    public static func gapsNs(for events: [MacroEvent]) -> [UInt64] {
        var gaps: [UInt64] = []
        var previous: UInt64 = 0
        for event in events {
            gaps.append(event.offsetNs >= previous ? event.offsetNs - previous : 0)
            previous = event.offsetNs
        }
        return gaps
    }

    /// Number of iterations for a loop mode, or nil for unbounded.
    public static func loops(from loop: MacroLoop) throws -> Int? {
        switch loop {
        case .once: return 1
        case .infinite: return nil
        case .count(let n):
            guard n > 0 else { throw MacroError.nonPositiveLoopCount }
            return n
        }
    }
}

/// Lock-protected tracker of held keys and mouse buttons, safe for synchronous emergency release.
public final class MacroKeyTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var pressedKeys: Set<UInt16> = []
    private var pressedButtons = [Int: CGPoint]()

    public var pressedKeyCodes: Set<UInt16> {
        lock.lock(); defer { lock.unlock() }
        return pressedKeys
    }

    public func record(keyCode: UInt16, isDown: Bool) {
        lock.lock(); defer { lock.unlock() }
        if isDown { pressedKeys.insert(keyCode) } else { pressedKeys.remove(keyCode) }
    }

    public func record(button: Int, isDown: Bool, point: CGPoint = .zero) {
        lock.lock(); defer { lock.unlock() }
        if isDown { pressedButtons[button] = point } else { pressedButtons.removeValue(forKey: button) }
    }

    public func releaseAllEvents(offsetNs: UInt64) -> [MacroEvent] {
        lock.lock(); defer { lock.unlock() }
        var releases: [MacroEvent] = pressedKeys.sorted().map {
            MacroEvent(kind: .keyUp, keyCode: $0, flags: 0, relativePoint: nil,
                       button: nil, offsetNs: offsetNs)
        }
        for button in pressedButtons.keys.sorted() {
            releases.append(MacroEvent(kind: .mouseUp, keyCode: nil, flags: 0,
                                       relativePoint: pressedButtons[button], button: button,
                                       offsetNs: offsetNs))
        }
        pressedKeys.removeAll()
        pressedButtons.removeAll()
        return releases
    }

    public func reset() { _ = releaseAllEvents(offsetNs: 0) }
}
