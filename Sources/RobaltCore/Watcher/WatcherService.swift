import AppKit
import CoreGraphics
import Foundation

public enum WatchTarget: Codable, Equatable, Hashable, Sendable {
    case all
    case instance(UUID)
}

public enum AlertFrequency: Codable, Equatable, Sendable {
    case once
    case everyAppearance
    case cooldown(TimeInterval)
}

public struct WatchSettings: Codable, Equatable, Sendable {
    public var target: WatchTarget
    public var frequency: AlertFrequency
    public var saveScreenshot: Bool
    public var threshold: Double

    public init(target: WatchTarget = .all, frequency: AlertFrequency = .everyAppearance,
                saveScreenshot: Bool = true, threshold: Double = 0.82) {
        self.target = target
        self.frequency = frequency
        self.saveScreenshot = saveScreenshot
        self.threshold = threshold
    }
}

public struct WatchMatch: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let instanceID: UUID
    public let screenshotURL: URL?
    public let score: Double
    public let date: Date
}

public struct WatcherEnvironment: Sendable {
    public var match: @Sendable (CGImage, CGImage, Double) -> MatchResult?
    public var ping: @Sendable (MatchNotification) async -> Void
    public var saveScreenshot: @Sendable (CGImage) -> URL?
    public var now: @Sendable () -> Date

    public init(match: @escaping @Sendable (CGImage, CGImage, Double) -> MatchResult?,
                ping: @escaping @Sendable (MatchNotification) async -> Void,
                saveScreenshot: @escaping @Sendable (CGImage) -> URL?,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.match = match
        self.ping = ping
        self.saveScreenshot = saveScreenshot
        self.now = now
    }

    public static var live: WatcherEnvironment {
        WatcherEnvironment(
            match: { template, frame, threshold in
                ImageMatcher.match(template: template, frame: frame, threshold: threshold)
            },
            ping: { notification in
                let settings = DiscordSettingsStore.load()
                try? await DiscordClient.sendMatchPing(notification, settings: settings)
            },
            saveScreenshot: { image in
                saveMatchScreenshot(image)
            }
        )
    }
}

public actor WatcherService {
    private let environment: WatcherEnvironment
    private var settings: WatchSettings = WatchSettings()
    private var discord: DiscordSettings = DiscordSettings()
    private var template: CGImage?
    private var instanceNames: [UUID: String] = [:]
    private var present: Set<UUID> = []
    private var lastAlert: [UUID: Date] = [:]
    private var sessionAlerted = false
    private var active = false
    private var alertsEnabled = true

    public func setAlertsEnabled(_ enabled: Bool) { alertsEnabled = enabled }

    public private(set) var recentMatches: [WatchMatch] = []
    public var onMatch: (@Sendable (WatchMatch) -> Void)?

    public init(environment: WatcherEnvironment = .live) {
        self.environment = environment
    }

    public func setInstanceName(_ name: String, for id: UUID) {
        instanceNames[id] = name
    }

    public func setTemplate(_ image: CGImage?) {
        template = image
    }

    public func setOnMatch(_ handler: @escaping @Sendable (WatchMatch) -> Void) {
        onMatch = handler
    }

    public func start(settings: WatchSettings, discord: DiscordSettings) {
        self.settings = settings
        self.discord = discord
        present.removeAll()
        lastAlert.removeAll()
        sessionAlerted = false
        active = true
    }

    public func stop() {
        active = false
        present.removeAll()
        lastAlert.removeAll()
        sessionAlerted = false
    }

    public func clear(instanceID: UUID) {
        present.remove(instanceID)
        lastAlert.removeValue(forKey: instanceID)
    }

    public func ingest(frame: CGImage, instanceID: UUID) async {
        guard active, let template else { return }
        switch settings.target {
        case .all: break
        case .instance(let id): guard id == instanceID else { return }
        }

        guard let result = environment.match(template, frame, settings.threshold) else {
            present.remove(instanceID)
            return
        }
        let wasPresent = present.contains(instanceID)
        present.insert(instanceID)

        let now = environment.now()
        let shouldAlert: Bool
        switch settings.frequency {
        case .once:
            shouldAlert = !sessionAlerted
        case .everyAppearance:
            shouldAlert = !wasPresent
        case .cooldown(let seconds):
            if let last = lastAlert[instanceID] {
                shouldAlert = now.timeIntervalSince(last) >= seconds
            } else {
                shouldAlert = true
            }
        }
        guard shouldAlert else { return }
        sessionAlerted = true
        lastAlert[instanceID] = now

        let screenshotURL = settings.saveScreenshot ? environment.saveScreenshot(frame) : nil
        let match = WatchMatch(id: UUID(), instanceID: instanceID, screenshotURL: screenshotURL,
                               score: result.score, date: now)
        recentMatches.insert(match, at: 0)
        if recentMatches.count > 20 { recentMatches = Array(recentMatches.prefix(20)) }

        let name = instanceNames[instanceID] ?? "an instance"
        if alertsEnabled {
            await environment.ping(MatchNotification(instanceName: name, screenshotURL: screenshotURL))
        }
        onMatch?(match)
    }
}

public enum DiscordSettingsStore {
    private static let key = "discordSettings"

    public static func load() -> DiscordSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(DiscordSettings.self, from: data) else {
            return DiscordSettings()
        }
        return decoded
    }

    public static func save(_ settings: DiscordSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

private func saveMatchScreenshot(_ image: CGImage) -> URL? {
    let dir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Pictures/Robalt", isDirectory: true)
    do {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let url = dir.appendingPathComponent("match_\(formatter.string(from: Date()))_\(UUID().uuidString.prefix(6)).png")
        let rep = NSBitmapImageRep(cgImage: image)
        guard let png = rep.representation(using: .png, properties: [:]) else { return nil }
        try png.write(to: url)
        return url
    } catch {
        return nil
    }
}
