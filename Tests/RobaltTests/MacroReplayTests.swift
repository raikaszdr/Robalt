import AppKit
import CoreGraphics
import Foundation
@testable import RobaltCore

private func makeRecording(_ events: [MacroEvent]) -> MacroRecording {
    MacroRecording(name: "Example", sourceWindowSize: .init(width: 800, height: 600),
                   events: events, durationNs: events.last?.offsetNs ?? 0)
}

func runMacroReplayTests() {
    test("replayPostsEventsInOriginalOrderWithMappedCoordinates") {
        let rec = makeRecording([
            MacroEvent(kind: .keyDown, keyCode: 17, flags: 0, relativePoint: nil, button: nil, offsetNs: 0),
            MacroEvent(kind: .mouseDown, keyCode: nil, flags: 0, relativePoint: .init(x: 40, y: 50), button: 0, offsetNs: 1000)
        ])
        final class Sink: @unchecked Sendable {
            var posted: [(MacroEvent, CGPoint)] = []
        }
        let sink = Sink()
        let replayer = MacroReplayer(
            targetPID: ProcessInfo.processInfo.processIdentifier,
            windowOrigin: { .init(x: 100, y: 200) },
            postEvent: { event, point in sink.posted.append((event, point)) },
            shouldFocus: false
        )
        let done = expectation()
        Task {
            try! await replayer.replay(rec, loop: .once)
            done.signal()
        }
        wait(done)
        try expect(sink.posted.count >= 2, "expected at least 2 events, got \(sink.posted.count)")
        try expect(sink.posted[0].0.kind == .keyDown && sink.posted[0].0.keyCode == 17, "first event should be keyDown 17")
        try expect(sink.posted[1].0.kind == .mouseDown && sink.posted[1].1 == .init(x: 140, y: 250),
                   "mouse should map to target origin, got \(sink.posted[1].1)")
        try expect(sink.posted.dropFirst(2).allSatisfy { $0.0.kind == .keyUp && $0.0.keyCode == 17 },
                   "any trailing events should be safety key releases")
    }

    test("replayMapsRelativePointIntoTargetWindow") {
        let rec = makeRecording([
            MacroEvent(kind: .mouseUp, keyCode: nil, flags: 0, relativePoint: .init(x: 12, y: 34), button: 0, offsetNs: 0)
        ])
        final class Sink: @unchecked Sendable { var points: [CGPoint] = [] }
        let sink = Sink()
        let replayer = MacroReplayer(targetPID: 1, windowOrigin: { .init(x: 500, y: 600) },
                                     postEvent: { _, point in sink.points.append(point) }, shouldFocus: false)
        let done = expectation()
        Task { try! await replayer.replay(rec, loop: .once); done.signal() }
        wait(done)
        try expect(sink.points == [.init(x: 512, y: 634)], "expected mapped point, got \(sink.points)")
    }

    test("replayHonorsLoopCount") {
        let rec = makeRecording([MacroEvent(kind: .keyDown, keyCode: 17, flags: 0, offsetNs: 0)])
        final class Sink: @unchecked Sendable { var events: [MacroEvent] = [] }
        let sink = Sink()
        let replayer = MacroReplayer(targetPID: 1, windowOrigin: { .zero },
                                     postEvent: { event, _ in sink.events.append(event) }, shouldFocus: false)
        let done = expectation()
        Task { try! await replayer.replay(rec, loop: .count(3)); done.signal() }
        wait(done)
        let keyDowns = sink.events.filter { $0.kind == .keyDown }.count
        try expect(keyDowns == 3, "expected 3 loop iterations, got \(keyDowns)")
    }

    test("stopCancelsInfiniteLoopAndReleasesKeys") {
        let rec = makeRecording([MacroEvent(kind: .keyDown, keyCode: 17, flags: 0, offsetNs: 0)])
        final class Sink: @unchecked Sendable { var events: [MacroEvent] = [] }
        let sink = Sink()
        let replayer = MacroReplayer(targetPID: 1, windowOrigin: { .zero },
                                     postEvent: { event, _ in sink.events.append(event) }, shouldFocus: false)
        let started = expectation()
        Task {
            try? await replayer.replay(rec, loop: .infinite, onEvent: { _ in started.signal() })
        }
        wait(started)
        let stopped = expectation()
        Task { await replayer.stop(); stopped.signal() }
        wait(stopped)
        try expect(sink.events.contains { $0.kind == .keyUp && $0.keyCode == 17 },
                   "stop must release held key 17, got \(sink.events)")
    }

    test("focusLossCancelsReplayAndReleasesKeys") {
        let center = NotificationCenter()
        let rec = makeRecording([MacroEvent(kind: .keyDown, keyCode: 17, flags: 0, offsetNs: 0)])
        final class Sink: @unchecked Sendable { var events: [MacroEvent] = [] }
        let sink = Sink()
        let replayer = MacroReplayer(targetPID: 1, windowOrigin: { .zero },
                                     postEvent: { event, _ in sink.events.append(event) },
                                     shouldFocus: false, notificationCenter: center)
        let started = expectation()
        Task {
            try? await replayer.replay(rec, loop: .infinite, onEvent: { _ in started.signal() })
        }
        wait(started)
        center.post(name: NSApplication.didResignActiveNotification, object: nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        try expect(sink.events.contains { $0.kind == .keyUp && $0.keyCode == 17 },
                   "focus loss must release held key 17, got \(sink.events)")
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

private func expectation() -> TestFlag { TestFlag() }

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
