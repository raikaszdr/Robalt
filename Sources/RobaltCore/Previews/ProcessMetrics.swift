import Darwin
import Foundation

public struct ProcessMetrics: Codable, Equatable, Sendable {
    public let pid: pid_t
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    public let uptimeSeconds: TimeInterval

    public init(pid: pid_t, cpuPercent: Double, memoryBytes: UInt64, uptimeSeconds: TimeInterval) {
        self.pid = pid
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
        self.uptimeSeconds = uptimeSeconds
    }
}

/// Samples per-client CPU time and resident memory using libproc, with no external dependencies.
public final class ProcessMetricsSampler {
    private var last: [pid_t: (cpuNanoseconds: UInt64, date: Date)] = [:]

    public init() {}

    /// Converts cumulative CPU nanoseconds into a percentage of total available core time.
    public static func cpuPercent(cpuNanoseconds: UInt64, elapsedSeconds: TimeInterval, cores: Int) -> Double {
        guard elapsedSeconds > 0, cores > 0 else { return 0 }
        let available = elapsedSeconds * 1_000_000_000 * Double(cores)
        return min(100, max(0, Double(cpuNanoseconds) / available * 100))
    }

    public func sample(pids: [pid_t]) -> [pid_t: ProcessMetrics] {
        let now = Date()
        let cores = max(1, ProcessInfo.processInfo.activeProcessorCount)
        var result: [pid_t: ProcessMetrics] = [:]

        for pid in pids {
            var taskInfo = proc_taskinfo()
            let taskSize = Int32(MemoryLayout<proc_taskinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &taskInfo, taskSize) == taskSize else {
                last.removeValue(forKey: pid)
                continue
            }
            let cpuNanos = taskInfo.pti_total_user + taskInfo.pti_total_system
            var bsdInfo = proc_bsdinfo()
            let bsdSize = Int32(MemoryLayout<proc_bsdinfo>.size)
            let hasBSD = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, bsdSize) == bsdSize

            var pct = 0.0
            if let previous = last[pid] {
                let delta = now.timeIntervalSince(previous.date)
                let cpuDelta = cpuNanos >= previous.cpuNanoseconds ? cpuNanos - previous.cpuNanoseconds : 0
                pct = Self.cpuPercent(cpuNanoseconds: cpuDelta, elapsedSeconds: delta, cores: cores)
            }
            last[pid] = (cpuNanos, now)

            var uptime: TimeInterval = 0
            if hasBSD {
                let start = TimeInterval(bsdInfo.pbi_start_tvsec) + TimeInterval(bsdInfo.pbi_start_tvusec) / 1_000_000
                uptime = max(0, now.timeIntervalSince1970 - start)
            }
            result[pid] = ProcessMetrics(
                pid: pid,
                cpuPercent: pct,
                memoryBytes: taskInfo.pti_resident_size,
                uptimeSeconds: uptime
            )
        }
        return result
    }
}
