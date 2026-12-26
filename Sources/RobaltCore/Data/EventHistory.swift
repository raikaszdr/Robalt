import Foundation

public struct RobaltEvent: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let date: Date
    public let kind: String
    public let instanceName: String
    public let detail: String

    public init(kind: String, instanceName: String, detail: String = "",
                date: Date = Date(), id: UUID = UUID()) {
        self.id = id
        self.date = date
        self.kind = kind
        self.instanceName = instanceName
        self.detail = detail
    }
}

/// Local chronological timeline of launches, quits, crashes, matches, and alerts.
public struct EventHistory {
    public var events: [RobaltEvent]
    public let directory: URL

    public static var defaultDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Robalt")
    }

    private var fileURL: URL { directory.appendingPathComponent("events.json") }

    public init(directory: URL = EventHistory.defaultDirectory, events: [RobaltEvent] = []) {
        self.directory = directory
        self.events = events
    }

    public static func load(directory: URL = EventHistory.defaultDirectory) -> EventHistory {
        let data = (try? Data(contentsOf: directory.appendingPathComponent("events.json"))) ?? Data()
        let events = (try? JSONDecoder().decode([RobaltEvent].self, from: data)) ?? []
        return EventHistory(directory: directory, events: Array(events.prefix(200)))
    }

    public mutating func append(_ event: RobaltEvent) {
        events.insert(event, at: 0)
        if events.count > 200 { events = Array(events.prefix(200)) }
        save()
    }

    public func save() {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(events) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
