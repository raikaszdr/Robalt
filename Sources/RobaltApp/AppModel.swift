import Foundation
import Observation
import AppKit
import RobaltCore

@MainActor
@Observable
final class RobaltAppModel {
    var instances: [RobloxInstance] = []
    var errorMessage: String?
    var discord: DiscordSettings = DiscordSettings()
    var watchSettings = WatchSettings()
    var referenceImage: CGImage?
    var isFarming = false
    var recentMatches: [WatchMatch] = []
    var watchMessage: String?
    var calibrationScore: Double?
    let previews = PreviewStore()
    let watcher = WatcherService()

    private let manager: InstanceManager
    private let rpc = DiscordRPCController()
    private let defaults = UserDefaults.standard

    init(environment: InstanceEnvironment = RobloxInstall.defaultEnvironment()) {
        self.manager = InstanceManager(environment: environment)
        self.manager.observeTerminations { [weak self] snapshot in
            Task { @MainActor in
                guard let self else { return }
                let running = Set(snapshot.filter { $0.state == .running }.map(\.id))
                for id in self.previews.frames.keys where !running.contains(id) {
                    self.previews.stop(instanceID: id)
                }
                self.instances = snapshot
            }
        }
        if let data = defaults.data(forKey: "discordSettings"),
           let decoded = try? JSONDecoder().decode(DiscordSettings.self, from: data) {
            discord = decoded
        } else {
            discord = DiscordSettings()
        }
        rpc.update(settings: discord)
        previews.onFrame = { [weak self] id, frame in
            Task { await self?.watcher.ingest(frame: frame, instanceID: id) }
        }
        previews.onError = { [weak self] _, message in
            Task { @MainActor in self?.errorMessage = message }
        }
        Task { [weak self] in
            await self?.watcher.setOnMatch { match in
                Task { @MainActor in self?.recentMatches.insert(match, at: 0) }
            }
        }
        if let data = defaults.data(forKey: "watchSettings"),
           let decoded = try? JSONDecoder().decode(WatchSettings.self, from: data) {
            watchSettings = decoded
        }
        loadSavedReferenceImage()
        for instance in instances {
            Task { await watcher.setInstanceName(instance.displayName, for: instance.id) }
        }

        do {
            try manager.load()
            instances = manager.instances
            syncPreviews()
        } catch {
            errorMessage = "Could not read saved instances: \(error.localizedDescription)"
        }
    }

    func updateDiscord(_ settings: DiscordSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: "discordSettings")
        }
        rpc.update(settings: settings)
    }

    func createInstance(named name: String) {
        do {
            _ = try manager.createInstance(named: name)
            instances = manager.instances
            errorMessage = nil
        } catch let error as InstanceError {
            switch error {
            case .duplicateName: errorMessage = "An instance with that name already exists. Try another name."
            case .emptyName: errorMessage = "Give the instance a name first."
            case .signingFailed: errorMessage = "Could not sign the Roblox copy. Check that /Applications/Roblox.app is up to date."
            case .launchFailed(let detail): errorMessage = "Could not launch Roblox: \(detail)"
            case .missingBundleID: errorMessage = "The Roblox copy is missing its app identity."
            }
        } catch {
            errorMessage = "Could not create the instance: \(error.localizedDescription)"
        }
    }

    func launch(_ instance: RobloxInstance) {
        do {
            _ = try manager.launch(instance)
            instances = manager.instances
            errorMessage = nil
            previews.start(instance: instances.first(where: { $0.id == instance.id })!)
        } catch {
            errorMessage = "Could not launch \(instance.displayName): \(error.localizedDescription)"
        }
    }

    func quit(_ instance: RobloxInstance) {
        manager.quit(instance)
        previews.stop(instanceID: instance.id)
        instances = manager.instances
    }

    func remove(_ instance: RobloxInstance) {
        do {
            try manager.remove(instance)
            previews.stop(instanceID: instance.id)
            instances = manager.instances
        } catch {
            errorMessage = "Could not remove \(instance.displayName): \(error.localizedDescription)"
        }
    }

    func tileWindows() {
        let running = instances.filter { $0.state == .running }
        guard !running.isEmpty else {
            errorMessage = "Launch an account first, then tile its window."
            return
        }
        let frame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        do {
            try LayoutService.tile(instances: running, screenFrame: frame)
            errorMessage = nil
        } catch {
            errorMessage = "Could not arrange windows: \(error.localizedDescription)"
        }
    }

    func syncPreviews() {
        for instance in instances where instance.state == .running {
            previews.start(instance: instance)
        }
    }

    func setReferenceImage(_ image: CGImage) {
        do {
            try ImageMatcher.validate(template: image)
            referenceImage = image
            watchMessage = nil
            calibrationScore = nil
            Task { await watcher.setTemplate(image) }
            saveReferenceImage(image)
        } catch {
            watchMessage = error.localizedDescription
        }
    }

    func startFarm() {
        guard referenceImage != nil else {
            watchMessage = "Show Robalt a reference picture first."
            return
        }
        guard let id = discord.userID?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty else {
            watchMessage = "Enter your Discord user ID on the Discord page before starting a farm."
            return
        }
        if let webhook = discord.webhookURL?.trimmingCharacters(in: .whitespacesAndNewlines),
           !webhook.isEmpty {
            let problems = DiscordClient.validate(discord)
            if !problems.isEmpty {
                watchMessage = problems.first
                return
            }
        }
        Task {
            for instance in self.instances {
                await self.watcher.setInstanceName(instance.displayName, for: instance.id)
            }
            await self.watcher.start(settings: self.watchSettings, discord: self.discord)
        }
        isFarming = true
        watchMessage = nil
    }

    func stopFarm() {
        Task { await watcher.stop() }
        isFarming = false
    }

    func updateWatchSettings(_ settings: WatchSettings) {
        watchSettings = settings
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: "watchSettings")
        }
        if isFarming {
            Task { await watcher.start(settings: settings, discord: self.discord) }
        }
    }

    func testAlert() {
        Task {
            do {
                _ = try await DiscordClient.sendTestPing(settings: self.discord)
                self.watchMessage = "Test ping sent — check Discord."
            } catch {
                self.watchMessage = error.localizedDescription
            }
        }
    }

    func calibrateAgainstPreview() {
        guard let template = referenceImage,
              let frame = previews.frames.values.first else {
            watchMessage = "Launch an account to test your reference image against a live preview."
            return
        }
        let result = ImageMatcher.match(template: template, frame: frame,
                                        threshold: watchSettings.threshold)
        calibrationScore = result?.score ?? 0
        if result == nil {
            watchMessage = "No match in the current preview. Try a sharper reference image or lower the threshold."
        } else {
            watchMessage = "Match found in the current preview (score \(String(format: "%.2f", result!.score)))."
        }
    }

    private var referenceURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Robalt/reference.png")
    }

    private func saveReferenceImage(_ image: CGImage) {
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        try? png.write(to: referenceURL)
    }

    private func loadSavedReferenceImage() {
        guard let data = try? Data(contentsOf: referenceURL),
              let image = NSBitmapImageRep(data: data)?.cgImage else { return }
        referenceImage = image
        Task { await watcher.setTemplate(image) }
    }
}
