import Foundation
import Observation
import AppKit
import CoreGraphics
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

    var preferences: RobaltPreferences = .default
    var metrics: [pid_t: ProcessMetrics] = [:]
    var cpuHistory: [UUID: [Double]] = [:]
    var events: [RobaltEvent] = []
    var quickLinks: [QuickLink] = []
    var favoriteIDs: Set<UUID> = []
    var notes: [UUID: String] = [:]
    var isLaunchingAll = false

    var macroAcceptedRisk: Bool = false
    var macroRecording = false
    var macroReplaying = false
    var currentMacro: MacroRecording?
    var macroLoop: MacroLoop = .once
    var macroStatus: String?
    var sourceInstanceID: UUID?
    var targetInstanceID: UUID?
    private var recorder: MacroRecorder?
    private var replayer: MacroReplayer?
    private nonisolated(unsafe) var emergencyReplayer: MacroReplayer?

    let previews = PreviewStore()
    let watcher = WatcherService()

    private let manager: InstanceManager
    private let rpc = DiscordRPCController()
    private let metricsSampler = ProcessMetricsSampler()
    private let defaults = UserDefaults.standard
    private var intentionalQuits: Set<UUID> = []
    private nonisolated(unsafe) var metricsTimer: Timer?

    init(environment: InstanceEnvironment = RobloxInstall.defaultEnvironment()) {
        self.manager = InstanceManager(environment: environment)
        self.manager.observeTerminations { [weak self] snapshot in
            Task { @MainActor in
                guard let self else { return }
                let running = Set(snapshot.filter { $0.state == .running }.map(\.id))
                for id in self.previews.frames.keys where !running.contains(id) {
                    self.previews.stop(instanceID: id)
                    self.cpuHistory.removeValue(forKey: id)
                }
                for instance in self.instances where !running.contains(instance.id) && instance.state == .running {
                    let intentional = self.intentionalQuits.remove(instance.id) != nil
                    self.logEvent(intentional ? "quit" : "crash", instance.displayName,
                                  detail: intentional ? "Instance stopped" : "Instance closed unexpectedly")
                    if intentional && self.preferences.alerts.postQuits {
                        Task { try? await DiscordClient.sendTestPing(settings: self.discord) }
                    } else if !intentional && self.preferences.alerts.postCrashes {
                        Task { try? await DiscordClient.sendTestPing(settings: self.discord) }
                    }
                }
                self.instances = snapshot
            }
        }
        if let data = defaults.data(forKey: "discordSettings"),
           let decoded = try? JSONDecoder().decode(DiscordSettings.self, from: data) {
            discord = decoded
        }
        rpc.update(settings: discord)
        previews.onFrame = { [weak self] id, frame in
            Task { await self?.watcher.ingest(frame: frame, instanceID: id) }
        }
        previews.onError = { [weak self] _, message in
            Task { @MainActor in
                self?.errorMessage = message
                self?.logEvent("error", "Robalt", detail: message)
            }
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
        let prefsURL = EventHistory.defaultDirectory.appendingPathComponent("preferences.json")
        if FileManager.default.fileExists(atPath: prefsURL.path) {
            preferences = RobaltPreferences.load()
        } else if let data = defaults.data(forKey: "robaltPreferences") {
            preferences = RobaltPreferences.decode(data: data)
        } else {
            preferences = .default
            let legacy = defaults.integer(forKey: "seedColor")
            if legacy > 0 && legacy <= Int(UInt32.max) {
                preferences.appearance.accentSeed = UInt32(legacy)
            }
        }
        preferences.save()
        Task { await watcher.setAlertsEnabled(preferences.alerts.postMatches) }
        events = EventHistory.load().events
        quickLinks = QuickLink.load()
        favoriteIDs = Set((defaults.array(forKey: "favoriteIDs") as? [String] ?? []).compactMap(UUID.init))
        notes = (defaults.dictionary(forKey: "instanceNotes") as? [String: String] ?? [:])
            .reduce(into: [UUID: String]()) { result, pair in
                if let id = UUID(uuidString: pair.key) { result[id] = pair.value }
            }
        loadSavedReferenceImage()
        for instance in instances {
            Task { await watcher.setInstanceName(instance.displayName, for: instance.id) }
        }
        do {
            try manager.load()
            instances = manager.instances
            syncPreviews()
            ConfigBackup.backup()
        } catch {
            errorMessage = "Could not read saved instances: \(error.localizedDescription)"
        }
        macroAcceptedRisk = defaults.bool(forKey: "macroRiskAccepted")
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.emergencyReplayer?.emergencyRelease()
            Task { @MainActor in self?.stopMacroRecording() }
        }
        ensureMetricsTimer()
    }

    deinit { metricsTimer?.invalidate() }

    private func ensureMetricsTimer() {
        guard metricsTimer == nil || !metricsTimer!.isValid else { return }
        metricsTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sampleMetrics() }
        }
    }

    func updatePreferences(_ value: RobaltPreferences) {
        let old = preferences
        preferences = value.validated()
        if let data = try? preferences.encoded() {
            defaults.set(data, forKey: "robaltPreferences")
        }
        preferences.save()
        Task { await watcher.setAlertsEnabled(preferences.alerts.postMatches) }
        if old.previews.width != preferences.previews.width || old.previews.fps != preferences.previews.fps {
            syncPreviews(force: true)
        }
        ConfigBackup.backup()
    }

    func logEvent(_ kind: String, _ instanceName: String, detail: String = "") {
        var history = EventHistory(events: events)
        history.append(RobaltEvent(kind: kind, instanceName: instanceName, detail: detail))
        events = history.events
    }

    func sampleMetrics() {
        let pids = instances.compactMap { $0.state == .running ? $0.pid : nil }
        if pids.isEmpty {
            metricsTimer?.invalidate()
            metricsTimer = nil
            metrics = [:]
            return
        }
        let sampled = metricsSampler.sample(pids: pids)
        metrics = sampled
        for instance in instances {
            guard let pid = instance.pid, let m = sampled[pid] else { continue }
            var series = cpuHistory[instance.id] ?? []
            series.append(m.cpuPercent)
            if series.count > 30 { series = Array(series.suffix(30)) }
            cpuHistory[instance.id] = series
        }
    }

    var totalCPUPercent: Double {
        instances.compactMap { $0.pid.flatMap { metrics[$0]?.cpuPercent } }.reduce(0, +)
    }

    var totalMemoryBytes: UInt64 {
        instances.compactMap { $0.pid.flatMap { metrics[$0]?.memoryBytes } }.reduce(0, +)
    }

    var capacityLabel: String {
        let gb = Double(totalMemoryBytes) / 1_073_741_824
        if gb > 6.5 { return "Running tight" }
        if gb > 4.5 { return "Getting full" }
        return "Plenty of room"
    }

    func updateDiscord(_ settings: DiscordSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: "discordSettings")
        }
        discord = settings
        rpc.update(settings: settings)
    }

    func createInstance(named name: String) {
        do {
            let created = try manager.createInstance(named: name)
            instances = manager.instances
            errorMessage = nil
            logEvent("launch", created.displayName, detail: "Account added")
            ConfigBackup.backup()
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
            logEvent("launch", instance.displayName, detail: "Started")
            if preferences.alerts.postLaunches {
                Task { try? await DiscordClient.sendTestPing(settings: self.discord) }
            }
            if let updated = instances.first(where: { $0.id == instance.id }) {
                previews.start(instance: updated)
            }
            ensureMetricsTimer()
        } catch {
            errorMessage = "Could not launch \(instance.displayName): \(error.localizedDescription)"
            logEvent("error", instance.displayName, detail: errorMessage ?? "")
        }
    }

    func launchAll() {
        let targets = BatchSelection.launchable(instances, mainAccountID: preferences.instances.mainAccountID)
            .filter { $0.state != .running }
        guard !targets.isEmpty else {
            errorMessage = "No other accounts left to launch."
            return
        }
        isLaunchingAll = true
        let delayMs = preferences.instances.launchStaggerMs
        Task { @MainActor in
            for (index, instance) in targets.enumerated() {
                if index > 0 && delayMs > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
                }
                launch(instance)
            }
            if preferences.instances.autoTile { tileWindows() }
            isLaunchingAll = false
        }
    }

    func stopAll() {
        let targets = BatchSelection.launchable(instances, mainAccountID: preferences.instances.mainAccountID)
        for instance in targets where instance.state == .running {
            quit(instance)
        }
    }

    func quit(_ instance: RobloxInstance) {
        intentionalQuits.insert(instance.id)
        manager.quit(instance)
        previews.stop(instanceID: instance.id)
        cpuHistory.removeValue(forKey: instance.id)
        metrics.removeValue(forKey: instance.pid ?? -1)
        instances = manager.instances
        logEvent("quit", instance.displayName, detail: "Stopped")
    }

    func remove(_ instance: RobloxInstance) {
        do {
            try manager.remove(instance)
            previews.stop(instanceID: instance.id)
            cpuHistory.removeValue(forKey: instance.id)
            instances = manager.instances
            ConfigBackup.backup()
        } catch {
            errorMessage = "Could not remove \(instance.displayName): \(error.localizedDescription)"
        }
    }

    func focus(_ instance: RobloxInstance) {
        guard let pid = instance.pid else { return }
        NSRunningApplication(processIdentifier: pid)?.activate(options: [.activateAllWindows])
        logEvent("focus", instance.displayName, detail: "Brought to front")
    }

    func minimize(_ instance: RobloxInstance) {
        guard let pid = instance.pid else { return }
        let ax = AXUIElementCreateApplication(pid)
        var windows: CFTypeRef?
        guard AXUIElementCopyAttributeValue(ax, kAXWindowsAttribute as CFString, &windows) == .success,
              let list = windows as? [AXUIElement] else { return }
        for window in list {
            _ = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue!)
        }
    }

    func refreshPreview(_ instance: RobloxInstance) {
        previews.stop(instanceID: instance.id)
        previews.start(instance: instance)
    }

    func tileWindows() {
        let running = instances.filter { $0.state == .running }
        guard !running.isEmpty else {
            errorMessage = "Launch an account first, then arrange its window."
            return
        }
        let frame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 860)
        do {
            let preset = LayoutPreset(rawValue: preferences.instances.layoutPreset) ?? .equal
            try LayoutService.tile(instances: running, screenFrame: frame, preset: preset)
            errorMessage = nil
        } catch {
            errorMessage = "Could not arrange windows: \(error.localizedDescription)"
        }
    }

    func syncPreviews(force: Bool = false) {
        if force {
            for instance in instances { previews.stop(instanceID: instance.id) }
        }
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

    func toggleFavorite(_ id: UUID) {
        if favoriteIDs.contains(id) { favoriteIDs.remove(id) } else { favoriteIDs.insert(id) }
        defaults.set(favoriteIDs.map(\.uuidString), forKey: "favoriteIDs")
    }

    func setNote(_ note: String, for id: UUID) {
        notes[id] = note
        let keyed = notes.reduce(into: [:]) { result, pair in result[pair.key.uuidString] = pair.value }
        defaults.set(keyed, forKey: "instanceNotes")
    }

    func addQuickLink(title: String, url: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let linkURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, linkURL.hasPrefix("https://") || linkURL.hasPrefix("roblox://") else {
            errorMessage = "Enter a title and a https:// or roblox:// link."
            return
        }
        quickLinks.insert(QuickLink(title: trimmed, url: linkURL), at: 0)
        QuickLink.save(quickLinks)
    }

    func removeQuickLink(_ link: QuickLink) {
        quickLinks.removeAll { $0.id == link.id }
        QuickLink.save(quickLinks)
    }

    func restoreBackup() {
        do {
            try ConfigBackup.restore()
            try manager.load()
            instances = manager.instances
            preferences = RobaltPreferences.load()
            if let data = try? preferences.encoded() {
                defaults.set(data, forKey: "robaltPreferences")
            }
            RobaltTheme.preferredReducedMotion = preferences.appearance.reduceMotion
            syncPreviews()
            errorMessage = nil
            logEvent("settings", "Robalt", detail: "Restored last good configuration")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func startFresh() {
        do {
            try ConfigBackup.startFresh()
            instances = []
            preferences = .default
            defaults.removeObject(forKey: "robaltPreferences")
            preferences.save()
            RobaltTheme.preferredReducedMotion = false
            errorMessage = nil
            logEvent("settings", "Robalt", detail: "Started fresh; old files kept as .old")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setMacroRiskAccepted(_ accepted: Bool) {
        macroAcceptedRisk = accepted
        defaults.set(accepted, forKey: "macroRiskAccepted")
    }

    var defaultSourceID: UUID? { sourceInstanceID ?? instances.first?.id }
    var defaultTargetID: UUID? { targetInstanceID ?? instances.last?.id }

    nonisolated private static func windowGeometry(for pid: pid_t?) -> MacroTargetWindow? {
        guard let pid else { return nil }
        let list = (CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID)
                    as? [[String: Any]]) ?? []
        guard let wid = PreviewWindowSelection.bestWindowID(in: list, for: pid),
              let entry = list.first(where: { ($0[kCGWindowNumber as String] as? Int) == Int(wid) }),
              let bounds = entry[kCGWindowBounds as String] as? [String: Any],
              let x = bounds["X"] as? Int, let y = bounds["Y"] as? Int,
              let width = bounds["Width"] as? Int, let height = bounds["Height"] as? Int else { return nil }
        return MacroTargetWindow(origin: CGPoint(x: x, y: y), size: CGSize(width: width, height: height))
    }

    nonisolated private static func windowOrigin(for pid: pid_t?) -> CGPoint? {
        windowGeometry(for: pid)?.origin
    }

    nonisolated private static func windowSize(for pid: pid_t?) -> CGSize? {
        windowGeometry(for: pid)?.size
    }

    func startMacroRecording() {
        guard macroAcceptedRisk else {
            macroStatus = "Accept the moderation-risk warning before recording."
            return
        }
        guard Permissions.current().accessibility else {
            macroStatus = "Turn on Accessibility for Robalt in Privacy & Security first."
            return
        }
        guard let id = defaultSourceID,
              let instance = instances.first(where: { $0.id == id }),
              let pid = instance.pid else {
            macroStatus = "Launch the source account first."
            return
        }
        sourceInstanceID = id
        let rec = MacroRecorder(sourcePID: pid) {
            Self.windowOrigin(for: pid)
        }
        do {
            try rec.start { [weak self] result in
                Task { @MainActor in
                    guard let self else { return }
                    self.macroRecording = false
                    switch result {
                    case .success(let recording):
                        self.currentMacro = recording
                        self.macroStatus = "Recorded \(recording.events.count) inputs over \(String(format: "%.1f", Double(recording.durationNs) / 1_000_000_000))s."
                        self.logEvent("macro", instance.displayName, detail: "Recorded macro")
                    case .failure(let error):
                        self.macroStatus = error.localizedDescription
                    }
                }
            }
            recorder = rec
            macroRecording = true
            macroStatus = "Recording on \(instance.displayName). Stop when you are done."
        } catch {
            macroStatus = error.localizedDescription
        }
    }

    func stopMacroRecording() {
        recorder?.stop()
        recorder = nil
        macroRecording = false
    }

    func startMacroReplay() {
        guard macroAcceptedRisk else {
            macroStatus = "Accept the moderation-risk warning before replaying."
            return
        }
        guard Permissions.current().accessibility else {
            macroStatus = "Turn on Accessibility for Robalt in Privacy & Security first."
            return
        }
        guard let recording = currentMacro else {
            macroStatus = "Record or load a macro first."
            return
        }
        guard let id = defaultTargetID,
              let instance = instances.first(where: { $0.id == id }),
              let pid = instance.pid else {
            macroStatus = "Launch the follower account first."
            return
        }
        targetInstanceID = id
        let player = MacroReplayer(
            targetPID: pid,
            windowOrigin: { Self.windowOrigin(for: pid) },
            windowSize: { Self.windowSize(for: pid) }
        )
        replayer = player
        emergencyReplayer = player
        macroReplaying = true
        macroStatus = "Replaying on \(instance.displayName). Focus stays on that window."
        logEvent("macro", instance.displayName, detail: "Started replay")
        Task { @MainActor in
            do {
                try await player.replay(recording, loop: macroLoop)
                await player.stop()
                self.finishMacroReplay("Replay finished. All keys released.")
            } catch {
                await player.stop()
                self.finishMacroReplay(error.localizedDescription)
            }
        }
    }

    private func finishMacroReplay(_ status: String) {
        replayer = nil
        emergencyReplayer = nil
        macroReplaying = false
        macroStatus = status
    }

    func stopMacroReplay() {
        let player = replayer
        guard player != nil || macroReplaying else { return }
        Task { @MainActor in
            await player?.stop()
            self.finishMacroReplay("Replay stopped. All keys released.")
        }
    }

    func saveMacro(to url: URL) {
        guard let recording = currentMacro else {
            macroStatus = "Record a macro before saving."
            return
        }
        do {
            try recording.encoded().write(to: url, options: .atomic)
            macroStatus = "Macro saved."
        } catch {
            macroStatus = "Could not save macro: \(error.localizedDescription)"
        }
    }

    func loadMacro(from url: URL) {
        do {
            currentMacro = try MacroRecording.decode(data: Data(contentsOf: url))
            macroStatus = "Macro loaded."
        } catch {
            macroStatus = "Could not load macro: \(error.localizedDescription)"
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
