import AppKit
import CoreGraphics
import Foundation

/// Focuses a target Roblox window and replays a macro at its original rhythm.
/// Every held key and mouse button is released on stop, focus loss, app deactivation, or quit.
public actor MacroReplayer {
    private let targetPID: pid_t
    private let windowOrigin: @Sendable () -> CGPoint?
    private let windowSize: @Sendable () -> CGSize?
    private let postEvent: @Sendable (MacroEvent, CGPoint) -> Void
    private let shouldFocus: Bool
    private let notificationCenter: NotificationCenter
    private let tracker = MacroKeyTracker()
    private var runTask: Task<Void, Never>?
    private var observer: NSObjectProtocol?

    public private(set) var isReplaying: Bool = false

    public init(targetPID: pid_t,
                windowOrigin: @escaping @Sendable () -> CGPoint? = { nil },
                windowSize: @escaping @Sendable () -> CGSize? = { nil },
                postEvent: @escaping @Sendable (MacroEvent, CGPoint) -> Void = MacroReplayer.cgPost,
                shouldFocus: Bool = true,
                notificationCenter: NotificationCenter = .default) {
        self.targetPID = targetPID
        self.windowOrigin = windowOrigin
        self.windowSize = windowSize
        self.postEvent = postEvent
        self.shouldFocus = shouldFocus
        self.notificationCenter = notificationCenter
    }

    public static func makeCGEvent(for event: MacroEvent, at point: CGPoint) -> CGEvent? {
        switch event.kind {
        case .keyDown, .keyUp:
            guard let keyCode = event.keyCode else { return nil }
            let cg = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(keyCode),
                             keyDown: event.kind == .keyDown)
            cg?.flags = CGEventFlags(rawValue: event.flags)
            return cg
        case .mouseDown, .mouseUp:
            let type: CGEventType
            let button: CGMouseButton
            switch (event.kind, event.button ?? 0) {
            case (.mouseDown, 1): type = .rightMouseDown; button = .right
            case (.mouseUp, 1): type = .rightMouseUp; button = .right
            case (.mouseDown, _): type = .leftMouseDown; button = .left
            default: type = .leftMouseUp; button = .left
            }
            return CGEvent(mouseEventSource: nil, mouseType: type,
                           mouseCursorPosition: point, mouseButton: button)
        }
    }

    public static func cgPost(_ event: MacroEvent, _ point: CGPoint) {
        makeCGEvent(for: event, at: point)?.post(tap: .cghidEventTap)
    }

    /// Synchronous release safe to call from app termination / deactivation handlers.
    public nonisolated func emergencyRelease() {
        let releases = tracker.releaseAllEvents(offsetNs: 0)
        let origin = windowOrigin() ?? .zero
        for event in releases { postEvent(event, origin) }
    }

    public func replay(_ recording: MacroRecording, loop: MacroLoop,
                       onEvent: (@Sendable (MacroEvent) -> Void)? = nil) async throws {
        let iterations = try MacroTimeline.loops(from: loop)
        stop()
        try MacroRecording.validate(recording)
        guard windowOrigin() != nil else { throw MacroError.windowNotFound(targetPID) }
        if shouldFocus { try await activateTarget() }
        isReplaying = true
        installFocusObserver()

        let task = Task { [weak self] in
            guard let self else { return }
            defer { Task { await self.finish() } }
            let gaps = MacroTimeline.gapsNs(for: recording.events)
            var iteration = 0
            while !Task.isCancelled {
                if let iterations, iteration >= iterations { break }
                for (index, event) in recording.events.enumerated() {
                    if Task.isCancelled { return }
                    let gap = gaps[index]
                    if gap > 0 { try? await Task.sleep(nanoseconds: gap) }
                    if Task.isCancelled { return }
                    do {
                        try await self.emit(event, sourceSize: recording.sourceWindowSize, onEvent: onEvent)
                    } catch {
                        await self.stop()
                        return
                    }
                }
                iteration += 1
            }
        }
        runTask = task
        await task.value
    }

    public func stop() {
        runTask?.cancel()
        runTask = nil
        emergencyRelease()
        removeFocusObserver()
        isReplaying = false
    }

    private func activateTarget() async throws {
        let activated = await MainActor.run {
            NSRunningApplication(processIdentifier: targetPID)?.activate(options: [.activateAllWindows]) ?? false
        }
        guard activated,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == targetPID else {
            emergencyRelease()
            throw MacroError.focusLost(targetPID)
        }
    }

    private func emit(_ event: MacroEvent, sourceSize: CGSize,
                      onEvent: (@Sendable (MacroEvent) -> Void)?) async throws {
        guard isReplaying, !Task.isCancelled else { return }
        if shouldFocus,
           NSWorkspace.shared.frontmostApplication?.processIdentifier != targetPID {
            throw MacroError.focusLost(targetPID)
        }
        guard let origin = windowOrigin() else { throw MacroError.windowNotFound(targetPID) }
        let point: CGPoint
        if let relative = event.relativePoint {
            if let size = windowSize(), size.width > 0, size.height > 0 {
                point = MacroCoordinate.mappedPoint(
                    for: relative, sourceSize: sourceSize,
                    target: MacroTargetWindow(origin: origin, size: size)
                )
            } else {
                point = MacroCoordinate.screenPoint(for: relative, windowOrigin: origin)
            }
        } else {
            point = origin
        }
        switch event.kind {
        case .keyDown:
            if let key = event.keyCode { tracker.record(keyCode: key, isDown: true) }
        case .keyUp:
            if let key = event.keyCode { tracker.record(keyCode: key, isDown: false) }
        case .mouseDown:
            tracker.record(button: event.button ?? 0, isDown: true, point: event.relativePoint ?? .zero)
        case .mouseUp:
            tracker.record(button: event.button ?? 0, isDown: false)
        }
        postEvent(event, point)
        onEvent?(event)
    }

    private func finish() {
        emergencyRelease()
        removeFocusObserver()
        isReplaying = false
    }

    private func installFocusObserver() {
        removeFocusObserver()
        observer = notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            if NSWorkspace.shared.frontmostApplication?.processIdentifier != self.targetPID {
                Task { await self.stop() }
            }
        }
    }

    private func removeFocusObserver() {
        if let observer { notificationCenter.removeObserver(observer) }
        observer = nil
    }
}
