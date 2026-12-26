import Foundation

/// Persisted user settings for Robalt's RoALT-style interface and local manager features.
public struct RobaltPreferences: Codable, Equatable, Sendable {
    public var appearance: Appearance
    public var previews: Previews
    public var instances: Instances
    public var alerts: Alerts
    public var interface: Interface

    public struct Appearance: Codable, Equatable, Sendable {
        public var themeMode: String
        public var themeName: String
        public var accentSeed: UInt32
        public var cornerStyle: String
        public var density: String
        public var reduceMotion: Bool
    }

    public struct Previews: Codable, Equatable, Sendable {
        public var width: Int
        public var fps: Int
        public var cardSize: String
        public var clickToFocus: Bool
    }

    public struct Instances: Codable, Equatable, Sendable {
        public var launchStaggerMs: Int
        public var autoTile: Bool
        public var layoutPreset: String
        public var mainAccountID: UUID?
    }

    public struct Alerts: Codable, Equatable, Sendable {
        public var postMatches: Bool
        public var postLaunches: Bool
        public var postQuits: Bool
        public var postCrashes: Bool
    }

    public struct Interface: Codable, Equatable, Sendable {
        public var compactIsland: Bool
    }

    public static let `default` = RobaltPreferences(
        appearance: Appearance(themeMode: "dark", themeName: "Robalt", accentSeed: 0x4C6FFF,
                               cornerStyle: "default", density: "detailed", reduceMotion: false),
        previews: Previews(width: 480, fps: 12, cardSize: "medium", clickToFocus: true),
        instances: Instances(launchStaggerMs: 1200, autoTile: false, layoutPreset: "equal", mainAccountID: nil),
        alerts: Alerts(postMatches: true, postLaunches: false, postQuits: false, postCrashes: false),
        interface: Interface(compactIsland: false)
    )

    public static func decode(data: Data) -> RobaltPreferences {
        (try? JSONDecoder().decode(RobaltPreferences.self, from: data))?.validated() ?? .default
    }

    public func encoded() throws -> Data {
        try JSONEncoder().encode(validated())
    }

    public static func load(directory: URL = EventHistory.defaultDirectory) -> RobaltPreferences {
        let data = (try? Data(contentsOf: directory.appendingPathComponent("preferences.json"))) ?? Data()
        return decode(data: data)
    }

    public func save(directory: URL = EventHistory.defaultDirectory) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let data = try? encoded() {
            try? data.write(to: directory.appendingPathComponent("preferences.json"), options: .atomic)
        }
    }

    public func validated() -> RobaltPreferences {
        var copy = self
        let d = RobaltPreferences.default
        copy.previews.width = min(max(copy.previews.width, 240), 960)
        copy.previews.fps = min(max(copy.previews.fps, 4), 30)
        copy.instances.launchStaggerMs = min(max(copy.instances.launchStaggerMs, 0), 5000)
        if !["dark", "light", "system"].contains(copy.appearance.themeMode) {
            copy.appearance.themeMode = d.appearance.themeMode
        }
        if !["Robalt", "Midnight", "Lime", "Ocean"].contains(copy.appearance.themeName) {
            copy.appearance.themeName = d.appearance.themeName
        }
        if !["soft", "default", "round"].contains(copy.appearance.cornerStyle) {
            copy.appearance.cornerStyle = d.appearance.cornerStyle
        }
        if !["detailed", "compact"].contains(copy.appearance.density) {
            copy.appearance.density = d.appearance.density
        }
        if !["small", "medium", "large"].contains(copy.previews.cardSize) {
            copy.previews.cardSize = d.previews.cardSize
        }
        if !["equal", "twoUp", "threeUp", "grid", "stack"].contains(copy.instances.layoutPreset) {
            copy.instances.layoutPreset = d.instances.layoutPreset
        }
        return copy
    }
}
