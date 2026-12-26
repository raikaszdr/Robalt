import AppKit
import Foundation
@testable import RobaltCore

func runOverhaulCoreTests() {
    test("cpuPercentHandlesZeroElapsedAndMultipleCores") {
        try expect(ProcessMetricsSampler.cpuPercent(cpuNanoseconds: 100, elapsedSeconds: 0, cores: 4) == 0,
                   "zero elapsed should yield 0%")
        let pct = ProcessMetricsSampler.cpuPercent(cpuNanoseconds: 2_000_000_000, elapsedSeconds: 1, cores: 4)
        try expect(abs(pct - 50.0) < 0.01, "expected 50% on 4 cores, got \(pct)")
    }

    test("sampleIgnoresDeadPIDs") {
        let sampler = ProcessMetricsSampler()
        let result = sampler.sample(pids: [999_999])
        try expect(result.isEmpty, "dead pid should be ignored, got \(result)")
    }

    test("layoutPresetsProduceNonOverlappingFramesWithinScreen") {
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        for preset in LayoutPreset.allCases {
            let frames = LayoutPreset.frames(for: preset, instances: 3, screenFrame: screen)
            try expect(frames.count == 3, "\(preset) should produce 3 frames, got \(frames.count)")
            for (i, a) in frames.enumerated() {
                try expect(screen.contains(a), "\(preset) frame \(i) outside screen: \(a)")
                for (j, b) in frames.enumerated() where j > i {
                    try expect(!a.intersects(b), "\(preset) frames \(i) and \(j) overlap")
                }
            }
        }
    }

    test("eventHistoryKeepsNewestFirstAndCapsAt200") {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("robalt-events-test-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        var history = EventHistory(directory: dir)
        for i in 0..<205 {
            history.append(RobaltEvent(kind: "launch", instanceName: "Example \(i)", detail: ""))
        }
        try expect(history.events.count == 200, "expected cap of 200, got \(history.events.count)")
        try expect(history.events[0].instanceName == "Example 204", "newest event should be first")
        history.save()
        try expect(EventHistory.load(directory: dir).events.count == 200, "saved history should reload")
    }

    test("configBackupRestoresLastGoodCopy") {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("robalt-backup-test-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let manifest = dir.appendingPathComponent("instances.json")
        try! Data("[]".utf8).write(to: manifest)
        ConfigBackup.backup(directory: dir)
        try! Data("corrupt".utf8).write(to: manifest)
        try ConfigBackup.restore(directory: dir)
        let restored = try! String(contentsOf: manifest, encoding: .utf8)
        try expect(restored == "[]", "expected restored manifest, got \(restored)")
    }

    test("backupDoesNotOverwriteGoodCopyWithCorruptData") {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("robalt-backup-corrupt-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let manifest = dir.appendingPathComponent("instances.json")
        try! Data("[]".utf8).write(to: manifest)
        ConfigBackup.backup(directory: dir)
        try! Data("not json".utf8).write(to: manifest)
        ConfigBackup.backup(directory: dir)
        try ConfigBackup.restore(directory: dir)
        let restored = try! String(contentsOf: manifest, encoding: .utf8)
        try expect(restored == "[]", "good backup should survive corrupt source, got \(restored)")
    }

    test("batchLaunchableInstancesExcludesMainAccount") {
        let main = UUID(), alt = UUID()
        let instances = [
            RobloxInstance(id: main, displayName: "Main", appPath: URL(fileURLWithPath: "/tmp/Main.app"), pid: nil, state: .stopped),
            RobloxInstance(id: alt, displayName: "Alt", appPath: URL(fileURLWithPath: "/tmp/Alt.app"), pid: nil, state: .stopped)
        ]
        let selected = BatchSelection.launchable(instances, mainAccountID: main)
        try expect(selected.map(\.id) == [alt], "MAIN should be excluded from batch launch")
        try expect(BatchSelection.launchable(instances, mainAccountID: UUID()).count == 2,
                   "stale MAIN ID should not exclude any account")
    }

    test("axPositionForLowerRowsStaysWithinScreen") {
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let frames = LayoutPreset.frames(for: .stack, instances: 2, screenFrame: screen)
        let pos = LayoutService.axPosition(for: frames[1], screenFrame: screen)
        try expect(pos.x >= 0 && pos.y >= 0 && pos.x <= screen.width && pos.y <= screen.height,
                   "AX position should be within screen bounds, got \(pos)")
    }
}
