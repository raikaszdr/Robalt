import Foundation

/// Keeps a last-good copy of local configuration and can restore it cleanly.
public enum ConfigBackup {
    public static var defaultDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Robalt")
    }

    public static func backup(directory: URL = ConfigBackup.defaultDirectory) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for name in ["instances.json", "preferences.json"] {
            let source = directory.appendingPathComponent(name)
            let destination = directory.appendingPathComponent(name + ".bak")
            guard let data = try? Data(contentsOf: source), isValidJSON(data) else { continue }
            try? data.write(to: destination, options: .atomic)
        }
    }

    private static func isValidJSON(_ data: Data) -> Bool {
        (try? JSONSerialization.jsonObject(with: data)) != nil
    }

    public static func restore(directory: URL = ConfigBackup.defaultDirectory) throws {
        var restored = false
        for name in ["instances.json", "preferences.json"] {
            let source = directory.appendingPathComponent(name + ".bak")
            let destination = directory.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: source), isValidJSON(data) else { continue }
            try data.write(to: destination, options: .atomic)
            restored = true
        }
        guard restored else {
            throw BackupError.noBackupFound
        }
    }

    public static func startFresh(directory: URL = ConfigBackup.defaultDirectory) throws {
        backup(directory: directory)
        let fileManager = FileManager.default
        for name in ["instances.json", "preferences.json"] {
            let source = directory.appendingPathComponent(name)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            let aside = directory.appendingPathComponent(name + ".old")
            try? fileManager.removeItem(at: aside)
            try fileManager.moveItem(at: source, to: aside)
        }
    }

    public enum BackupError: Error, LocalizedError {
        case noBackupFound
        public var errorDescription: String? {
            "No saved backup found. Launch an account or change a setting first."
        }
    }
}
