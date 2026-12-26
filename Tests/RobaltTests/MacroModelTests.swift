import CoreGraphics
import Foundation
@testable import RobaltCore

func runMacroModelTests() {
    test("gapsNsForEventsPreservesOriginalRhythm") {
        let events = [
            MacroEvent(kind: .keyDown, keyCode: 17, flags: 0, relativePoint: nil, button: nil, offsetNs: 0),
            MacroEvent(kind: .keyUp, keyCode: 17, flags: 0, relativePoint: nil, button: nil, offsetNs: 120_000_000),
            MacroEvent(kind: .mouseDown, keyCode: nil, flags: 0, relativePoint: .init(x: 40, y: 50), button: 0, offsetNs: 450_000_000)
        ]
        let gaps = MacroTimeline.gapsNs(for: events)
        try expect(gaps == [0, 120_000_000, 330_000_000], "expected original rhythm gaps, got \(gaps)")
    }

    test("loopsFromMacroLoopRejectsNonPositiveCounts") {
        let once = try MacroTimeline.loops(from: .once)
        let infinite = try MacroTimeline.loops(from: .infinite)
        try expect(once == 1, ".once should be one iteration")
        try expect(infinite == nil, ".infinite should be unbounded")
        var threw = false
        do { _ = try MacroTimeline.loops(from: .count(0)) } catch { threw = true }
        try expect(threw, ".count(0) should throw")
    }

    test("screenPointOffsetsRelativePointByTargetWindowOrigin") {
        let point = MacroCoordinate.screenPoint(for: .init(x: 120, y: 80), windowOrigin: .init(x: 200, y: 100))
        try expect(point == .init(x: 320, y: 180), "expected (320, 180), got \(point)")
    }

    test("relativePointSubtractsWindowOrigin") {
        let point = MacroCoordinate.relativePoint(for: .init(x: 320, y: 180), windowOrigin: .init(x: 200, y: 100))
        try expect(point == .init(x: 120, y: 80), "expected (120, 80), got \(point)")
    }

    test("keyTrackerReleaseAllPostsKeyUpForEveryPressedKey") {
        let tracker = MacroKeyTracker()
        tracker.record(keyCode: 17, isDown: true)
        tracker.record(keyCode: 56, isDown: true)
        tracker.record(keyCode: 17, isDown: false)
        try expect(tracker.pressedKeyCodes == [56], "only shift should remain pressed")
        let releases = tracker.releaseAllEvents(offsetNs: 999)
        try expect(releases.count == 1 && releases[0].kind == .keyUp && releases[0].keyCode == 56 && releases[0].offsetNs == 999,
                   "expected one keyUp for shift at 999, got \(releases)")
        try expect(tracker.pressedKeyCodes.isEmpty, "tracker should be clear after releaseAll")
    }

    test("decodeRejectsEmptyEventsAndUnknownSchema") {
        let bad = MacroRecording(id: UUID(), name: "Empty", sourceWindowSize: .init(width: 800, height: 600),
                                 events: [], durationNs: 0, createdAt: Date())
        var threw = false
        do { _ = try MacroRecording.decode(data: bad.encoded()) } catch { threw = true }
        try expect(threw, "empty events should be rejected")
        var unknownThrew = false
        do { _ = try MacroRecording.decode(data: Data("{\"unknown\": 1}".utf8)) } catch { unknownThrew = true }
        try expect(unknownThrew, "unknown schema should be rejected")
    }

    test("mappedPointScalesAndClampsIntoTargetWindow") {
        let source = CGSize(width: 800, height: 600)
        let target = MacroTargetWindow(origin: .init(x: 100, y: 50), size: CGSize(width: 400, height: 300))
        let scaled = MacroCoordinate.mappedPoint(for: .init(x: 400, y: 300), sourceSize: source, target: target)
        try expect(scaled == .init(x: 300, y: 200), "expected scaled point (300, 200), got \(scaled)")
        let clamped = MacroCoordinate.mappedPoint(for: .init(x: 900, y: 900), sourceSize: source, target: target)
        try expect(clamped == .init(x: 500, y: 350), "expected clamped point inside target, got \(clamped)")
    }

    test("validateRejectsMalformedEvents") {
        let badMouse = MacroRecording(name: "Bad", sourceWindowSize: .init(width: 800, height: 600),
                                      events: [MacroEvent(kind: .mouseDown, keyCode: nil, flags: 0,
                                                          relativePoint: nil, button: 0, offsetNs: 0)],
                                      durationNs: 0)
        var mouseThrew = false
        do { _ = try MacroRecording.decode(data: badMouse.encoded()) } catch { mouseThrew = true }
        try expect(mouseThrew, "mouse event without relativePoint should be rejected")

        let badKey = MacroRecording(name: "Bad", sourceWindowSize: .init(width: 800, height: 600),
                                    events: [MacroEvent(kind: .keyDown, keyCode: nil, flags: 0,
                                                        relativePoint: nil, button: nil, offsetNs: 0)],
                                    durationNs: 0)
        var keyThrew = false
        do { _ = try MacroRecording.decode(data: badKey.encoded()) } catch { keyThrew = true }
        try expect(keyThrew, "key event without keyCode should be rejected")
    }

    test("keyTrackerReleaseAllPostsMouseUpForPressedButtons") {
        let tracker = MacroKeyTracker()
        tracker.record(keyCode: 17, isDown: true)
        tracker.record(button: 0, isDown: true, point: .init(x: 42, y: 84))
        let releases = tracker.releaseAllEvents(offsetNs: 500)
        try expect(releases.contains { $0.kind == .keyUp && $0.keyCode == 17 }, "held key must be released")
        try expect(releases.contains { $0.kind == .mouseUp && $0.button == 0 && $0.relativePoint == .init(x: 42, y: 84) },
                   "held mouse button must be released at its last point, got \(releases)")
    }

    test("recordingJSONRoundTrip") {
        let rec = MacroRecording(
            id: UUID(), name: "Example", sourceWindowSize: .init(width: 1440, height: 900),
            events: [
                MacroEvent(kind: .keyDown, keyCode: 17, flags: 0, relativePoint: nil, button: nil, offsetNs: 0),
                MacroEvent(kind: .mouseDown, keyCode: nil, flags: 0, relativePoint: .init(x: 10, y: 20), button: 0, offsetNs: 1000)
            ],
            durationNs: 1000, createdAt: Date()
        )
        let decoded = try MacroRecording.decode(data: rec.encoded())
        try expect(decoded == rec, "round trip should preserve recording")
    }
}
