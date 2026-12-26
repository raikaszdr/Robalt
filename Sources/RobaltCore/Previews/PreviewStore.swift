import CoreGraphics
import Foundation
import Observation

public protocol PreviewStreaming: Sendable {
    func start(pid: pid_t, width: Int, fps: Int) async throws -> AsyncStream<CGImage>
}

extension PreviewEngine: PreviewStreaming {}

@MainActor
@Observable
public final class PreviewStore {
    @ObservationIgnored private let engine: any PreviewStreaming
    @ObservationIgnored private nonisolated(unsafe) var tasks: [UUID: Task<Void, Never>] = [:]
    public var frames: [UUID: CGImage] = [:]
    public var onFrame: (@Sendable (UUID, CGImage) -> Void)?
    public var onError: (@Sendable (UUID, String) -> Void)?

    public init(engine: any PreviewStreaming = PreviewEngine()) {
        self.engine = engine
    }

    public func start(instance: RobloxInstance) {
        guard let pid = instance.pid, tasks[instance.id] == nil else { return }
        let id = instance.id
        tasks[id] = Task { [weak self] in
            guard let self else { return }
            do {
                let stream = try await self.engine.start(pid: pid, width: 480, fps: 12)
                var lastWatchCheck: Date = .distantPast
                for await frame in stream {
                    await MainActor.run { self.frames[id] = frame }
                    let now = Date()
                    if now.timeIntervalSince(lastWatchCheck) >= 0.30 {
                        lastWatchCheck = now
                        self.onFrame?(id, frame)
                    }
                }
            } catch {
                await MainActor.run {
                    self.tasks.removeValue(forKey: id)
                    self.frames.removeValue(forKey: id)
                    let message = "Preview for \(instance.displayName) failed: \(error.localizedDescription)"
                    self.logDiagnostic(message)
                    self.onError?(id, message)
                }
            }
        }
    }

    public func stop(instanceID: UUID) {
        tasks.removeValue(forKey: instanceID)?.cancel()
        frames.removeValue(forKey: instanceID)
    }

    public func stopAll() {
        for id in tasks.keys { stop(instanceID: id) }
    }

    private func logDiagnostic(_ message: String) {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Robalt/preview-debug.log")
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
        let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (existing + line).write(to: url, atomically: true, encoding: .utf8)
    }

    nonisolated deinit {
        for task in tasks.values { task.cancel() }
    }
}
