import Foundation

public enum InstanceState: String, Codable, Equatable, Sendable {
    case stopped, launching, running
}

public struct RobloxInstance: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var displayName: String
    public var appPath: URL
    public var pid: pid_t?
    public var state: InstanceState

    public init(id: UUID, displayName: String, appPath: URL, pid: pid_t? = nil, state: InstanceState = .stopped) {
        self.id = id
        self.displayName = displayName
        self.appPath = appPath
        self.pid = pid
        self.state = state
    }
}

public enum InstanceError: Error, Equatable, Sendable {
    case duplicateName
    case emptyName
    case signingFailed(Int32)
    case launchFailed(String)
    case missingBundleID
}

public struct InstanceEnvironment: Sendable {
    public var supportDirectory: URL
    public var instancesRoot: URL
    public var robloxApp: URL
    public var copyAndSign: (@Sendable (URL, URL, String, String) throws -> Void)?
    public var unlinkSemaphore: (@Sendable (String) -> Void)?
    public var spawn: (@Sendable (URL, String) throws -> pid_t)?
    public var terminate: (@Sendable (pid_t) -> Void)?
    public var isProcessAlive: (@Sendable (pid_t) -> Bool)?

    public init(supportDirectory: URL,
                instancesRoot: URL,
                robloxApp: URL,
                copyAndSign: (@Sendable (URL, URL, String, String) throws -> Void)? = nil,
                unlinkSemaphore: (@Sendable (String) -> Void)? = nil,
                spawn: (@Sendable (URL, String) throws -> pid_t)? = nil,
                terminate: (@Sendable (pid_t) -> Void)? = nil,
                isProcessAlive: (@Sendable (pid_t) -> Bool)? = nil) {
        self.supportDirectory = supportDirectory
        self.instancesRoot = instancesRoot
        self.robloxApp = robloxApp
        self.copyAndSign = copyAndSign
        self.unlinkSemaphore = unlinkSemaphore
        self.spawn = spawn
        self.terminate = terminate
        self.isProcessAlive = isProcessAlive
    }
}

public final class InstanceManager: @unchecked Sendable {
    private let environment: InstanceEnvironment
    private let lock = NSLock()
    private var storedInstances: [RobloxInstance] = []
    private var observer: (@Sendable ([RobloxInstance]) -> Void)?
    private var watchdog: DispatchSourceTimer?

    public var instances: [RobloxInstance] {
        lock.lock(); defer { lock.unlock() }
        return storedInstances
    }

    public init(environment: InstanceEnvironment) {
        self.environment = environment
    }

    deinit { watchdog?.cancel() }

    private var manifestURL: URL {
        environment.supportDirectory.appendingPathComponent("instances.json")
    }

    private var isAlive: (pid_t) -> Bool {
        environment.isProcessAlive ?? { kill($0, 0) == 0 }
    }

    public func load() throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: manifestURL.path) else {
            lock.lock(); storedInstances = []; lock.unlock()
            return
        }
        let data = try Data(contentsOf: manifestURL)
        var decoded = try JSONDecoder().decode([RobloxInstance].self, from: data)
        for i in decoded.indices {
            if let pid = decoded[i].pid, !isAlive(pid) {
                decoded[i].pid = nil
                decoded[i].state = .stopped
            }
        }
        lock.lock(); storedInstances = decoded; lock.unlock()
        try save()
    }

    public func save() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: environment.supportDirectory, withIntermediateDirectories: true)
        let snapshot = instances
        let data = try JSONEncoder().encode(snapshot)
        try data.write(to: manifestURL, options: .atomic)
    }

    public func createInstance(named rawName: String) throws -> RobloxInstance {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw InstanceError.emptyName }
        let current = instances
        guard !current.contains(where: { $0.displayName.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw InstanceError.duplicateName
        }

        let id = UUID()
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 -")
        let safeName = String(name.filter { allowed.contains($0) }).trimmingCharacters(in: .whitespaces)
        let appName = "\(safeName.isEmpty ? "Instance" : safeName).app"
        let appPath = environment.instancesRoot
            .appendingPathComponent(id.uuidString, isDirectory: true)
            .appendingPathComponent(appName, isDirectory: true)
        let bundleID = "com.robalt.instance.\(id.uuidString.replacingOccurrences(of: "-", with: "").lowercased())"

        let copier = environment.copyAndSign ?? RobloxInstall.copyAndSign
        try copier(environment.robloxApp, appPath, name, bundleID)

        let instance = RobloxInstance(id: id, displayName: name, appPath: appPath, pid: nil, state: .stopped)
        lock.lock(); storedInstances.append(instance); lock.unlock()
        try save()
        return instance
    }

    public func launch(_ instance: RobloxInstance) throws -> pid_t {
        let bundleID = RobloxInstall.bundleID(for: instance.appPath)
        let spawn = environment.spawn ?? RobloxInstall.spawn
        (environment.unlinkSemaphore ?? RobloxInstall.unlinkSemaphore)(RobloxInstall.semaphoreName)

        update(id: instance.id) { $0.state = .launching }
        let pid = try spawn(instance.appPath, bundleID ?? "")
        update(id: instance.id) { $0.state = .running; $0.pid = pid }
        try save()
        startWatchdogIfNeeded()
        return pid
    }

    public func quit(_ instance: RobloxInstance) {
        if let pid = instance.pid {
            (environment.terminate ?? { _ = kill($0, SIGTERM) })(pid)
        }
        update(id: instance.id) { $0.state = .stopped; $0.pid = nil }
        try? save()
        observer?(instances)
    }

    public func remove(_ instance: RobloxInstance) throws {
        quit(instance)
        lock.lock()
        storedInstances.removeAll { $0.id == instance.id }
        lock.unlock()
        try? FileManager.default.removeItem(at: instance.appPath.deletingLastPathComponent())
        try save()
        observer?(instances)
    }

    public func observeTerminations(onChange: @escaping @Sendable ([RobloxInstance]) -> Void) {
        observer = onChange
        startWatchdogIfNeeded()
    }

    private func startWatchdogIfNeeded() {
        guard watchdog == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 0.5, repeating: 0.5)
        timer.setEventHandler { [weak self] in self?.checkTerminations() }
        timer.resume()
        watchdog = timer
    }

    private func checkTerminations() {
        var changed = false
        lock.lock()
        for i in storedInstances.indices {
            if let pid = storedInstances[i].pid, !isAlive(pid) {
                storedInstances[i].pid = nil
                storedInstances[i].state = .stopped
                changed = true
            }
        }
        let snapshot = storedInstances
        lock.unlock()
        if changed {
            try? save()
            observer?(snapshot)
        }
    }

    private func update(id: UUID, _ mutate: (inout RobloxInstance) -> Void) {
        lock.lock()
        if let i = storedInstances.firstIndex(where: { $0.id == id }) {
            mutate(&storedInstances[i])
        }
        lock.unlock()
    }
}
