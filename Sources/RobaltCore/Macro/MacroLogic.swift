import CoreGraphics
import Foundation

public enum MacroCoordinate {
    public static func relativePoint(for screenPoint: CGPoint, windowOrigin: CGPoint) -> CGPoint {
        CGPoint(x: screenPoint.x - windowOrigin.x, y: screenPoint.y - windowOrigin.y)
    }

    public static func screenPoint(for relativePoint: CGPoint, windowOrigin: CGPoint) -> CGPoint {
        CGPoint(x: relativePoint.x + windowOrigin.x, y: relativePoint.y + windowOrigin.y)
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

/// Tracks held keys during replay so `releaseAllEvents` can lift every key safely.
public final class MacroKeyTracker {
    private var pressed: Set<UInt16> = []

    public var pressedKeyCodes: Set<UInt16> { pressed }

    public func record(keyCode: UInt16, isDown: Bool) {
        if isDown { pressed.insert(keyCode) } else { pressed.remove(keyCode) }
    }

    public func releaseAllEvents(offsetNs: UInt64) -> [MacroEvent] {
        let keys = pressed.sorted()
        pressed.removeAll()
        return keys.map { MacroEvent(kind: .keyUp, keyCode: $0, flags: 0, relativePoint: nil,
                                     button: nil, offsetNs: offsetNs) }
    }

    public func reset() { pressed.removeAll() }
}
