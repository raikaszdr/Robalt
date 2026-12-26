import CoreGraphics
import Foundation

public enum MacroInputKind: String, Codable, Equatable, Sendable {
    case keyDown, keyUp, mouseDown, mouseUp
}

public struct MacroEvent: Codable, Equatable, Sendable {
    public var kind: MacroInputKind
    public var keyCode: UInt16?
    public var flags: UInt64
    public var relativePoint: CGPoint?
    public var button: Int?
    public var offsetNs: UInt64

    public init(kind: MacroInputKind, keyCode: UInt16? = nil, flags: UInt64 = 0,
                relativePoint: CGPoint? = nil, button: Int? = nil, offsetNs: UInt64) {
        self.kind = kind
        self.keyCode = keyCode
        self.flags = flags
        self.relativePoint = relativePoint
        self.button = button
        self.offsetNs = offsetNs
    }
}

public struct MacroRecording: Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var sourceWindowSize: CGSize
    public var events: [MacroEvent]
    public var durationNs: UInt64
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, sourceWindowSize: CGSize,
                events: [MacroEvent], durationNs: UInt64, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.sourceWindowSize = sourceWindowSize
        self.events = events
        self.durationNs = durationNs
        self.createdAt = createdAt
    }

    public static func validate(_ recording: MacroRecording) throws {
        guard !recording.events.isEmpty else { throw MacroError.emptyRecording }
        guard recording.events.count <= 10_000 else { throw MacroError.malformedMacro("Too many inputs in this macro.") }
        guard recording.sourceWindowSize.width > 0, recording.sourceWindowSize.height > 0 else {
            throw MacroError.invalidWindowSize
        }
        guard recording.durationNs <= 10_000_000_000_000 else {
            throw MacroError.malformedMacro("Macro duration is too long.")
        }
        for (index, event) in recording.events.enumerated() {
            guard event.offsetNs <= 10_000_000_000_000 else {
                throw MacroError.malformedMacro("Input \(index + 1) has an invalid timestamp.")
            }
            switch event.kind {
            case .keyDown, .keyUp:
                guard event.keyCode != nil else {
                    throw MacroError.malformedMacro("Input \(index + 1) is missing its key.")
                }
            case .mouseDown, .mouseUp:
                guard let point = event.relativePoint,
                      point.x.isFinite, point.y.isFinite,
                      let button = event.button, button == 0 || button == 1 else {
                    throw MacroError.malformedMacro("Input \(index + 1) is missing a valid mouse position or button.")
                }
            }
        }
    }

    public func encoded() throws -> Data {
        try Self.validate(self)
        return try JSONEncoder().encode(self)
    }

    public static func decode(data: Data) throws -> MacroRecording {
        let recording: MacroRecording
        do {
            recording = try JSONDecoder().decode(MacroRecording.self, from: data)
        } catch {
            throw MacroError.malformedMacro("This file is not a valid Robalt macro.")
        }
        try validate(recording)
        return recording
    }
}

public enum MacroLoop: Codable, Equatable, Sendable {
    case once
    case count(Int)
    case infinite
}

public enum MacroError: Error, LocalizedError, Equatable {
    case emptyRecording
    case invalidWindowSize
    case nonPositiveLoopCount
    case windowNotFound(pid_t)
    case eventTapUnavailable
    case focusLost(pid_t)
    case malformedMacro(String)

    public var errorDescription: String? {
        switch self {
        case .emptyRecording: return "Record at least one key or click before saving a macro."
        case .invalidWindowSize: return "The recorded window size is not valid."
        case .nonPositiveLoopCount: return "Loop count must be at least 1."
        case .windowNotFound(let pid): return "No window found for process \(pid)."
        case .eventTapUnavailable: return "Accessibility is off. Turn on Robalt in Privacy & Security → Accessibility."
        case .focusLost(let pid): return "The follower window lost focus. Replay stopped and all keys were released."
        case .malformedMacro(let detail): return detail
        }
    }
}
