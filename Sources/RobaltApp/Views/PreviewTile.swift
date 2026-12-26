import AppKit
import CoreGraphics
import SwiftUI
import RobaltCore

@MainActor
@Observable
final class PreviewStore {
    private let engine = PreviewEngine()
    @ObservationIgnored private nonisolated(unsafe) var tasks: [UUID: Task<Void, Never>] = [:]
    var frames: [UUID: CGImage] = [:]
    var onFrame: (@Sendable (UUID, CGImage) -> Void)?

    func start(instance: RobloxInstance) {
        guard let pid = instance.pid, tasks[instance.id] == nil else { return }
        let id = instance.id
        tasks[id] = Task { [weak self] in
            guard let self, let stream = try? await self.engine.start(pid: pid) else { return }
            var lastWatchCheck: Date = .distantPast
            for await frame in stream {
                await MainActor.run { self.frames[id] = frame }
                let now = Date()
                if now.timeIntervalSince(lastWatchCheck) >= 0.30 {
                    lastWatchCheck = now
                    self.onFrame?(id, frame)
                }
            }
        }
    }

    func stop(instanceID: UUID) {
        tasks.removeValue(forKey: instanceID)?.cancel()
        frames.removeValue(forKey: instanceID)
    }

    func stopAll() {
        for id in tasks.keys { stop(instanceID: id) }
    }

    nonisolated deinit {
        for task in tasks.values { task.cancel() }
    }
}

struct PreviewTile: View {
    let instance: RobloxInstance
    let image: CGImage?
    @Environment(\.robaltTheme) private var theme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(theme.surfaceContainerLow)
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                VStack(spacing: 6) {
                    Image(systemName: instance.state == .running ? "display.2" : "pause.rectangle")
                        .font(.system(size: 24))
                        .foregroundStyle(theme.onSurfaceVariant.opacity(0.7))
                    Text(instance.state == .running ? "Starting preview…" : "Not running")
                        .font(.robaltLabel(12))
                        .foregroundStyle(theme.onSurfaceVariant)
                }
            }
        }
        .aspectRatio(16 / 10, contentMode: .fit)
        .animation(RobaltTheme.fadeAnimation, value: image != nil)
    }
}
