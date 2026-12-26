import Foundation

/// A locally saved Roblox place or private-server link.
public struct QuickLink: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var url: String
    public var isFavorite: Bool

    public init(id: UUID = UUID(), title: String, url: String, isFavorite: Bool = false) {
        self.id = id
        self.title = title
        self.url = url
        self.isFavorite = isFavorite
    }

    public static func load(directory: URL = EventHistory.defaultDirectory) -> [QuickLink] {
        let data = (try? Data(contentsOf: directory.appendingPathComponent("quick-links.json"))) ?? Data()
        return (try? JSONDecoder().decode([QuickLink].self, from: data)) ?? []
    }

    public static func save(_ links: [QuickLink], directory: URL = EventHistory.defaultDirectory) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(links) {
            try? data.write(to: directory.appendingPathComponent("quick-links.json"), options: .atomic)
        }
    }
}
