import AppKit
import CoreGraphics
import Foundation
@testable import RobaltCore

private func makeRecording(_ events: [MacroEvent]) -> MacroRecording {
    MacroRecording(name: "Example", sourceWindowSize: .init(width: 800, height: 600),
                   events: events, durationNs: events.last?.offsetNs ?? 0)
}

private final class EventSink: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [(MacroEvent, CGPoint)] = []
    func append(_ event: MacroEvent, _ point: CGPoint) {
        lock.lock(); items.append((event, point)); lock.unlock()
    }
    func snapshot() -> [(MacroEvent, CGPoint)] {
        lock.lock(); defer { lock.unlock() }; return items
    }
}

private final class TestFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func signal() { lock.lock(); value = true; lock.unlock() }
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
}

private func wait(_ flag: TestFlag, timeout: TimeInterval = 1.0) {
    let deadline = Date().addingTimeInterval(timeout)
    while !flag.isSet && Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }
}

func runMacroReplayTests() {
    test("replayPostsEventsInOriginalOrderWithMappedCoordinates") {
        let rec = makeRecording([
            MacroEvent(kind: .keyDown, keyCode: 17, flags: 0, relativePoint: nil, button: nil, offsetNs: 0),
            MacroEvent(kind: .mouseDown, keyCode: nil, flags: 0, relativePoint: .init(x: 40, y: 50), button: 0, offsetNs: 1000)
        ])
        let sink = EventSink()
        let replayer = MacroReplayer(
            targetPID: ProcessInfo.processInfo.processIdentifier,
            windowOrigin: { .init(x: 100, y: 200) },
            postEvent: { event, point in sink.append(event, point) },
            shouldFocus: false
        )
        let done = TestFlag()
        Task {
            try! await replayer.replay(rec, loop: .once)
            done.signal()
        }
        wait(done)
        let posted = sink.snapshot()
        try expect(posted.count >= 2, "expected at least 2 events, got \(posted.count)")
        try expect(posted[0].0.kind == .keyDown && posted[0].0.keyCode == 17, "first event should be keyDown 17")
        try expect(posted[1].0.kind == .mouseDown && posted[1].1 == .init(x: 140, y: 250),
                   "mouse should map to target origin, got \(posted[1].1)")
        let trailingBad = posted.dropFirst(2).filter { event, _ in
            let isKeyRelease = event.kind == .keyUp && event.keyCode == 17
            let isMouseRelease = event.kind == .mouseUp && event.button == 0
            return !isKeyRelease && !isMouseRelease
        }
        try expect(trailingBad.isEmpty, "trailing events should only be safety releases, got \(trailingBad.map { "\($0.0.kind):\($0.0.keyCode.map(String.init) ?? "-")" })")
    }

    test("replayMapsRelativePointIntoTargetWindow") {
        let rec = makeRecording([
            MacroEvent(kind: .mouseUp, keyCode: nil, flags: 0, relativePoint: .init(x: 12, y: 34), button: 0, offsetNs: 0)
        ])
        let sink = EventSink()
        let replayer = MacroReplayer(targetPID: 1, windowOrigin: { .init(x: 500, y: 600) },
                                     postEvent: { event, point in sink.append(event, point) }, shouldFocus: false)
        let done = TestFlag()
        Task { try! await replayer.replay(rec, loop: .once); done.signal() }
        wait(done)
        try expect(sink.snapshot().first?.1 == .init(x: 512, y: 634),
                   "expected mapped point (512, 634), got \(String(describing: sink.snapshot().first?.1))")
    }

    test("replayScalesCoordinatesForDifferentWindowSizes") {
        let rec = makeRecording([
            MacroEvent(kind: .mouseDown, keyCode: nil, flags: 0,
                       relativePoint: .init(x: 400, y: 300), button: 0, offsetNs: 0)
        ])
        let sink = EventSink()
        let replayer = MacroReplayer(
            targetPID: 1,
            windowOrigin: { .init(x: 100, y: 50) },
            windowSize: { .init(width: 400, height: 300) },
            postEvent: { event, point in sink.append(event, point) },
            shouldFocus: false
        )
        let done = TestFlag()
        Task { try! await replayer.replay(rec, loop: .once); done.signal() }
        wait(done)
        try expect(sink.snapshot().first?.1 == .init(x: 300, y: 200),
                   "expected scaled point (300, 200), got \(String(describing: sink.snapshot().first?.1))")
    }

    test("replayHonorsLoopCount") {
        let rec = makeRecording([MacroEvent(kind: .keyDown, keyCode: 17, flags: 0, offsetNs: 0)])
        let sink = EventSink()
        let replayer = MacroReplayer(targetPID: 1, windowOrigin: { .zero },
                                     postEvent: { event, point in sink.append(event, point) }, shouldFocus: false)
        let done = TestFlag()
        Task { try! await replayer.replay(rec, loop: .count(3)); done.signal() }
        wait(done)
        let keyDowns = sink.snapshot().filter { $0.0.kind == .keyDown }.count
        try expect(keyDowns == 3, "expected 3 loop iterations, got \(keyDowns)")
    }

    test("stopCancelsInfiniteLoopAndReleasesKeys") {
        let rec = makeRecording([MacroEvent(kind: .keyDown, keyCode: 17, flags: 0, offsetNs: 0)])
        let sink = EventSink()
        let replayer = MacroReplayer(targetPID: 1, windowOrigin: { .zero },
                                     postEvent: { event, point in sink.append(event, point) }, shouldFocus: false)
        let started = TestFlag()
        Task { try? await replayer.replay(rec, loop: .infinite, onEvent: { _ in started.signal() }) }
        wait(started)
        let stopped = TestFlag()
        Task { await replayer.stop(); stopped.signal() }
        wait(stopped)
        try expect(sink.snapshot().contains { $0.0.kind == .keyUp && $0.0.keyCode == 17 },
                   "stop must release held key 17")
    }

    test("focusLossCancelsReplayAndReleasesKeys") {
        let center = NotificationCenter()
        let rec = makeRecording([MacroEvent(kind: .keyDown, keyCode: 17, flags: 0, offsetNs: 0)])
        let sink = EventSink()
        let replayer = MacroReplayer(targetPID: 1, windowOrigin: { .zero },
                                     postEvent: { event, point in sink.append(event, point) },
                                     shouldFocus: false, notificationCenter: center)
        let started = TestFlag()
        Task { try? await replayer.replay(rec, loop: .infinite, onEvent: { _ in started.signal() }) }
        wait(started)
        center.post(name: NSWorkspace.didActivateApplicationNotification, object: NSWorkspace.shared)
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        try expect(sink.snapshot().contains { $0.0.kind == .keyUp && $0.0.keyCode == 17 },
                   "focus loss must release held key 17")
    }

    test("replayAbortsWhenTargetWindowMissing") {
        let rec = makeRecording([MacroEvent(kind: .mouseDown, keyCode: nil, flags: 0,
                                            relativePoint: .init(x: 10, y: 10), button: 0, offsetNs: 0)])
        let replayer = MacroReplayer(targetPID: 1, windowOrigin: { nil },
                                     postEvent: { _, _ in }, shouldFocus: false)
        let failed = TestFlag()
        Task {
            do { try await replayer.replay(rec, loop: .once) }
            catch { failed.signal() }
        }
        wait(failed)
        try expect(failed.isSet, "missing target window should abort replay")
    }

    test("emergencyReleasePostsKeyUpsSynchronously") {
        let rec = makeRecording([MacroEvent(kind: .keyDown, keyCode: 17, flags: 0, offsetNs: 0)])
        let sink = EventSink()
        let replayer = MacroReplayer(targetPID: 1, windowOrigin: { .zero },
                                     postEvent: { event, point in sink.append(event, point) }, shouldFocus: false)
        let started = TestFlag()
        Task { try? await replayer.replay(rec, loop: .infinite, onEvent: { _ in started.signal() }) }
        wait(started)
        replayer.emergencyRelease()
        try expect(sink.snapshot().contains { $0.0.kind == .keyUp && $0.0.keyCode == 17 },
                   "synchronous emergencyRelease must post keyUp immediately")
    }

    test("cgPostMapsMacroKindToCGEventTypes") {
        let key = MacroEvent(kind: .keyDown, keyCode: 17, flags: 0, offsetNs: 0)
        let click = MacroEvent(kind: .mouseDown, keyCode: nil, flags: 0,
                               relativePoint: .init(x: 10, y: 20), button: 0, offsetNs: 0)
        let keyEvent = MacroReplayer.makeCGEvent(for: key, at: .zero)
        let clickEvent = MacroReplayer.makeCGEvent(for: click, at: .init(x: 110, y: 120))
        try expect(keyEvent?.type == .keyDown, "expected CGEventType.keyDown")
        try expect(clickEvent?.type == .leftMouseDown, "expected CGEventType.leftMouseDown")
        try expect(clickEvent?.location == .init(x: 110, y: 120), "expected posted mouse location")
    }
}
