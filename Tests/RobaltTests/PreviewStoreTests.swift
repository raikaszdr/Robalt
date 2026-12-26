import CoreGraphics
import Foundation
@testable import RobaltCore

private final class FailingEngine: PreviewStreaming, @unchecked Sendable {
    var startCalls = 0

    func start(pid: pid_t, width: Int, fps: Int) async throws -> AsyncStream<CGImage> {
        startCalls += 1
        throw PreviewError.windowNotFound(pid)
    }
}

func runPreviewStoreTests() {
    test("previewStoreReportsErrorAndAllowsRetry") {
        let engine = FailingEngine()
        let store = MainActor.assumeIsolated { PreviewStore(engine: engine) }
        final class Box: @unchecked Sendable { var value: String? }
        let reported = Box()
        MainActor.assumeIsolated {
            store.onError = { _, message in reported.value = message }
        }
        let instance = RobloxInstance(
            id: UUID(), displayName: "Example",
            appPath: URL(fileURLWithPath: "/tmp/Example.app"),
            pid: 4242, state: .running
        )
        MainActor.assumeIsolated { store.start(instance: instance) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        try expect(reported.value != nil, "expected onError to report the capture failure")
        try expect(engine.startCalls == 1, "expected one start attempt, got \(engine.startCalls)")
        MainActor.assumeIsolated { store.start(instance: instance) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        try expect(engine.startCalls == 2, "expected a retry after failure, got \(engine.startCalls)")
    }
}
