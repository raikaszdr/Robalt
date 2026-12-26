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
        guard recording.sourceWindowSize.width > 0, recording.sourceWindowSize.height > 0 else {
            throw MacroError.invalidWindowSize
        }
    }

    public func encoded() throws -> Data {
        try Self.validate(self)
        return try JSONEncoder().encode(self)
    }

    public static func decode(data: Data) throws -> MacroRecording {
        let recording = try JSONDecoder().decode(MacroRecording.self, from: data)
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

    public var errorDescription: String? {
        switch self {
        case .emptyRecording: return "Record at least one key or click before saving a macro."
        case .invalidWindowSize: return "The recorded window size is not valid."
        case .nonPositiveLoopCount: return "Loop count must be at least 1."
        case .windowNotFound(let pid): return "No window found for process \(pid)."
        case .eventTapUnavailable: return "Accessibility is off. Turn on Robalt in Privacy & Security → Accessibility."
        }
    }
}
