import AppKit
import CoreGraphics
import Foundation

/// Listen-only CGEventTap that captures keys and clicks while the source instance is frontmost.
public final class MacroRecorder {
    private let sourcePID: pid_t
    private let windowOrigin: @Sendable () -> CGPoint?
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var startTime: TimeInterval = 0
    private var events: [MacroEvent] = []
    private var windowSize: CGSize = CGSize(width: 1440, height: 900)
    private var onFinish: ((Result<MacroRecording, Error>) -> Void)?

    public private(set) var isRecording = false

    public init(sourcePID: pid_t, windowOrigin: @escaping @Sendable () -> CGPoint? = { nil }) {
        self.sourcePID = sourcePID
        self.windowOrigin = windowOrigin
    }

    public func start(onFinish: @escaping (Result<MacroRecording, Error>) -> Void) throws {
        guard !isRecording else { return }
        events = []
        windowSize = sourceWindowSize()
        startTime = ProcessInfo.processInfo.systemUptime
        self.onFinish = onFinish

        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.leftMouseDown.rawValue)
            | (1 << CGEventType.leftMouseUp.rawValue)
            | (1 << CGEventType.rightMouseDown.rawValue)
            | (1 << CGEventType.rightMouseUp.rawValue)

        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                          options: .listenOnly, eventsOfInterest: mask,
                                          callback: Self.tapCallback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            onFinish(.failure(MacroError.eventTapUnavailable))
            return
        }
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        isRecording = true
    }

    public func stop() {
        guard isRecording else { return }
        isRecording = false
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source = runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        runLoopSource = nil
        let recording = MacroRecording(
            name: "Macro", sourceWindowSize: windowSize,
            events: events, durationNs: events.last?.offsetNs ?? 0
        )
        let callback = onFinish
        onFinish = nil
        do {
            try MacroRecording.validate(recording)
            callback?(.success(recording))
        } catch {
            callback?(.failure(error))
        }
    }

    private func sourceWindowSize() -> CGSize {
        let options: CGWindowListOption = [.optionAll, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]],
              let wid = PreviewWindowSelection.bestWindowID(in: list, for: sourcePID),
              let entry = list.first(where: { ($0[kCGWindowNumber as String] as? Int) == Int(wid) }),
              let bounds = entry[kCGWindowBounds as String] as? [String: Any],
              let width = bounds["Width"] as? Int, let height = bounds["Height"] as? Int else {
            return CGSize(width: 1440, height: 900)
        }
        return CGSize(width: width, height: height)
    }

    private func handle(_ event: CGEvent, type: CGEventType) {
        guard isRecording,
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

        let offsetNs = UInt64(max(0, ProcessInfo.processInfo.systemUptime - startTime) * 1_000_000_000)
        let keyCode: UInt16? = (kind == .keyDown || kind == .keyUp)
            ? UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)) : nil
        var relativePoint: CGPoint?
        if kind == .mouseDown || kind == .mouseUp {
            if let origin = windowOrigin() {
                relativePoint = MacroCoordinate.relativePoint(for: event.location, windowOrigin: origin)
            }
        }
        events.append(MacroEvent(kind: kind, keyCode: keyCode, flags: event.flags.rawValue,
                                 relativePoint: relativePoint, button: button, offsetNs: offsetNs))
    }

    private static let tapCallback: CGEventTapCallBack = { proxy, type, event, refcon in
        guard let refcon else { return Unmanaged.passUnretained(event) }
        let recorder = Unmanaged<MacroRecorder>.fromOpaque(refcon).takeUnretainedValue()
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = recorder.tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        recorder.handle(event, type: type)
        return Unmanaged.passUnretained(event)
    }
}
