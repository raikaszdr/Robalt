import Foundation
@testable import RobaltCore

func runInstanceManagerTests() {
    test("manifestRoundTrip") {
        let dir = tempDir("manifest")
        defer { try? FileManager.default.removeItem(at: dir.root) }
        let env = makeEnv(dir)
        let manager = InstanceManager(environment: env)
        let created = try manager.createInstance(named: "Example")
        try manager.save()

        let reloaded = InstanceManager(environment: env)
        try reloaded.load()
        try expect(reloaded.instances.count == 1, "expected 1 instance")
        try expect(reloaded.instances[0].id == created.id, "id should persist")
        try expect(reloaded.instances[0].displayName == "Example", "displayName should persist")
        try expect(reloaded.instances[0].appPath == created.appPath, "appPath should persist")
        try expect(reloaded.instances[0].state == .stopped, "state should persist")
    }

    test("duplicateNameRejected") {
        let dir = tempDir("dup")
        defer { try? FileManager.default.removeItem(at: dir.root) }
        let manager = InstanceManager(environment: makeEnv(dir))
        _ = try manager.createInstance(named: "Example")
        do {
            _ = try manager.createInstance(named: "example")
            throw ExpectFailure(description: "expected duplicate name to be rejected")
        } catch let error as InstanceError {
            try expect(error == .duplicateName, "expected .duplicateName, got \(error)")
        }
    }

    test("simulatedTerminationTransitionsToStoppedAndFiresOnChange") {
        let dir = tempDir("term")
        defer { try? FileManager.default.removeItem(at: dir.root) }
        let flag = ProcessAliveFlag()
        var env = makeEnv(dir)
        env.isProcessAlive = { _ in flag.value }
        env.spawn = { _, _ in 4242 }
        let manager = InstanceManager(environment: env)
        let created = try manager.createInstance(named: "Example")
        _ = try manager.launch(created)
        try expect(manager.instances[0].state == .running, "should be running after launch")

        let sem = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var observed: [RobloxInstance] = []
        manager.observeTerminations { instances in
            observed = instances
            sem.signal()
        }
        flag.value = false
        let waited = sem.wait(timeout: .now() + 3)
        try expect(waited == .success, "onChange was not called after process death")
        try expect(observed.first?.id == created.id, "onChange carried wrong instance")
        try expect(observed.first?.state == .stopped, "state should transition to .stopped")
        try expect(manager.instances[0].state == .stopped, "manager state should be .stopped")
    }
}

final class ProcessAliveFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = true
    var value: Bool {
        get { lock.lock(); defer { lock.unlock() }; return flag }
        set { lock.lock(); flag = newValue; lock.unlock() }
    }
}

private struct TestDirs {
    let root: URL
    var support: URL { root.appendingPathComponent("support") }
    var instances: URL { root.appendingPathComponent("instances") }
    var robloxApp: URL { root.appendingPathComponent("Roblox.app") }
}

private func tempDir(_ label: String) -> TestDirs {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("robalt-test-\(label)-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return TestDirs(root: root)
}

private func makeEnv(_ dirs: TestDirs) -> InstanceEnvironment {
    InstanceEnvironment(
        supportDirectory: dirs.support,
        instancesRoot: dirs.instances,
        robloxApp: dirs.robloxApp,
        copyAndSign: { _, dest, displayName, bundleID in
            let contents = dest.appendingPathComponent("Contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            let plist: [String: Any] = [
                "CFBundleDisplayName": displayName,
                "CFBundleIdentifier": bundleID,
                "LSMultipleInstancesProhibited": false,
            ]
            try (plist as NSDictionary).write(to: contents.appendingPathComponent("Info.plist"))
        },
        unlinkSemaphore: { _ in },
        spawn: { _, _ in 9999 },
        terminate: { _ in },
        isProcessAlive: { _ in true }
    )
}
