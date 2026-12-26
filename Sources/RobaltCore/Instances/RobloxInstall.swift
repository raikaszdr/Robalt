import AppKit
import Darwin
import Foundation

/// The per-instance Roblox app-copy technique (see docs/instance-notes.md).
public enum RobloxInstall {
    public static let systemRobloxApp = URL(fileURLWithPath: "/Applications/Roblox.app")

    public static var defaultInstancesRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/Robalt/instances", isDirectory: true)
    }

    public static var defaultSupportDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Robalt", isDirectory: true)
    }

    /// Roblox's singleton semaphore; can be overridden via a one-line file if Roblox renames it.
    public static var semaphoreName: String {
        let override = defaultSupportDirectory.appendingPathComponent("semaphore.txt")
        if let text = try? String(contentsOf: override, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            return text
        }
        return "/RobloxPlayerUniq"
    }

    public static func defaultEnvironment() -> InstanceEnvironment {
        InstanceEnvironment(
            supportDirectory: defaultSupportDirectory,
            instancesRoot: defaultInstancesRoot,
            robloxApp: systemRobloxApp,
            copyAndSign: copyAndSign,
            unlinkSemaphore: unlinkSemaphore,
            spawn: spawn,
            terminate: { _ = kill($0, SIGTERM) },
            isProcessAlive: { kill($0, 0) == 0 }
        )
    }

    /// Copies the Roblox app, gives it a distinct identity, and ad-hoc re-signs it.
    public static func copyAndSign(source: URL, dest: URL, displayName: String, bundleID: String) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: dest.path) {
            try fm.removeItem(at: dest)
        }
        try fm.copyItem(at: source, to: dest)

        let plistURL = dest.appendingPathComponent("Contents/Info.plist")
        var plist = (NSDictionary(contentsOf: plistURL) as? [String: Any]) ?? [:]
        plist["CFBundleDisplayName"] = "Robalt · \(displayName)"
        plist["CFBundleIdentifier"] = bundleID
        plist["LSMultipleInstancesProhibited"] = false
        try (plist as NSDictionary).write(to: plistURL)

        let entitlements = [
            "com.apple.security.cs.disable-library-validation": true,
        ] as NSDictionary
        let entitlementsURL = fm.temporaryDirectory
            .appendingPathComponent("robalt-entitlements-\(UUID().uuidString).plist")
        try entitlements.write(to: entitlementsURL)
        defer { try? fm.removeItem(at: entitlementsURL) }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        proc.arguments = ["--force", "--deep", "--sign", "-",
                          "--entitlements", entitlementsURL.path, dest.path]
        try proc.run()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else {
            throw InstanceError.signingFailed(proc.terminationStatus)
        }
    }

    public static func unlinkSemaphore(_ name: String) {
        _ = sem_unlink(name)
    }

    /// Launches a fresh instance via Launch Services and returns the real RobloxPlayer pid.
    public static func spawn(appPath: URL, bundleID: String) throws -> pid_t {
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = ["-n", appPath.path]
        try open.run()
        open.waitUntilExit()
        guard open.terminationStatus == 0 else {
            throw InstanceError.launchFailed("open exited \(open.terminationStatus)")
        }

        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            if let app = NSWorkspace.shared.runningApplications.first(where: {
                $0.bundleIdentifier == bundleID
            }), app.processIdentifier > 0 {
                return app.processIdentifier
            }
            Thread.sleep(forTimeInterval: 0.15)
        }
        throw InstanceError.launchFailed("no process with bundle id \(bundleID) appeared")
    }

    public static func bundleID(for appPath: URL) -> String? {
        guard let plist = NSDictionary(contentsOf: appPath.appendingPathComponent("Contents/Info.plist")),
              let id = plist["CFBundleIdentifier"] as? String else { return nil }
        return id
    }
}
