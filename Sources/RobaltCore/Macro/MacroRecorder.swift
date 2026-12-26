import AppKit
import CoreGraphics
import Foundation

/// Listen-only CGEventTap that captures keys and clicks while the source instance is frontmost.
public final class MacroRecorder {
    private let sourcePID: pid_t
    private let windowOrigin: @Sendable () -> CGPoint?
    private let lock = NSLock()
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var retainedSelf: Unmanaged<MacroRecorder>?
    private var startTime: TimeInterval = 0
    private var events: [MacroEvent] = []
    private var windowSize: CGSize = CGSize(width: 1440, height: 900)
    private var onFinish: ((Result<MacroRecording, Error>) -> Void)?
    private var recording = false

    public var isRecording: Bool {
        lock.lock(); defer { lock.unlock() }
        return recording
    }

    public init(sourcePID: pid_t, windowOrigin: @escaping @Sendable () -> CGPoint? = { nil }) {
        self.sourcePID = sourcePID
        self.windowOrigin = windowOrigin
    }

    deinit { stop() }

    public func start(onFinish: @escaping (Result<MacroRecording, Error>) -> Void) throws {
        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.leftMouseDown.rawValue)
            | (1 << CGEventType.leftMouseUp.rawValue)
            | (1 << CGEventType.rightMouseDown.rawValue)
            | (1 << CGEventType.rightMouseUp.rawValue)

        let retained = Unmanaged.passRetained(self)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                          options: .listenOnly, eventsOfInterest: mask,
                                          callback: Self.tapCallback,
                                          userInfo: retained.toOpaque()) else {
            retained.release()
            throw MacroError.eventTapUnavailable
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        lock.lock()
        if recording {
            lock.unlock()
            CFRunLoopSourceInvalidate(source)
            CGEvent.tapEnable(tap: tap, enable: false)
            retained.release()
            return
        }
        events = []
        windowSize = Self.sourceWindowSize(for: sourcePID)
        startTime = ProcessInfo.processInfo.systemUptime
        self.onFinish = onFinish
        self.tap = tap
        self.runLoopSource = source
        self.retainedSelf = retained
        recording = true
        lock.unlock()

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    public func stop() {
        lock.lock()
        guard recording else { lock.unlock(); return }
        recording = false
        let tap = self.tap
        let source = self.runLoopSource
        let retained = self.retainedSelf
        let callback = self.onFinish
        let finished = MacroRecording(
            name: "Macro", sourceWindowSize: windowSize,
            events: events, durationNs: events.last?.offsetNs ?? 0
        )
        self.tap = nil
        self.runLoopSource = nil
        self.retainedSelf = nil
        self.onFinish = nil
        lock.unlock()

        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        do {
            try MacroRecording.validate(finished)
            callback?(.success(finished))
        } catch {
            callback?(.failure(error))
        }
        retained?.release()
    }

    nonisolated private static func sourceWindowSize(for pid: pid_t) -> CGSize {
        let options: CGWindowListOption = [.optionAll, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]],
              let wid = PreviewWindowSelection.bestWindowID(in: list, for: pid),
              let entry = list.first(where: { ($0[kCGWindowNumber as String] as? Int) == Int(wid) }),
              let bounds = entry[kCGWindowBounds as String] as? [String: Any],
              let width = bounds["Width"] as? Int, let height = bounds["Height"] as? Int else {
            return CGSize(width: 1440, height: 900)
        }
        return CGSize(width: width, height: height)
    }

    private func handle(_ event: CGEvent, type: CGEventType) {
        lock.lock()
        let active = recording
        let start = startTime
        lock.unlock()
        guard active,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == sourcePID else { return }
        let kind: MacroInputKind?
        var button: Int?
        switch type {
        case .keyDown: kind = .keyDown
        case .keyUp: kind = .keyUp
        case .leftMouseDown: kind = .mouseDown; button = 0
        case .leftMouseUp: kind = .mouseUp; button = 0
        case .rightMouseDown: kind = .mouseDown; button = 1
        case .rightMouseUp: kind = .mouseUp; button = 1
        default: kind = nil
        }
        guard let kind else { return }

        let offsetNs = UInt64(max(0, ProcessInfo.processInfo.systemUptime - start) * 1_000_000_000)
        let keyCode: UInt16? = (kind == .keyDown || kind == .keyUp)
            ? UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)) : nil
        var relativePoint: CGPoint?
        if kind == .mouseDown || kind == .mouseUp,
           let origin = windowOrigin() {
            relativePoint = MacroCoordinate.relativePoint(for: event.location, windowOrigin: origin)
        }
        let recorded = MacroEvent(kind: kind, keyCode: keyCode, flags: event.flags.rawValue,
                                  relativePoint: relativePoint, button: button, offsetNs: offsetNs)
        lock.lock()
        if recording { events.append(recorded) }
        lock.unlock()
    }

    private static let tapCallback: CGEventTapCallBack = { _, type, event, refcon in
        guard let refcon else { return Unmanaged.passUnretained(event) }
        let recorder = Unmanaged<MacroRecorder>.fromOpaque(refcon).takeUnretainedValue()
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            recorder.reenableTap()
            return Unmanaged.passUnretained(event)
        }
        recorder.handle(event, type: type)
        return Unmanaged.passUnretained(event)
    }

    private func reenableTap() {
        lock.lock()
        let tap = self.tap
        lock.unlock()
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }
}
