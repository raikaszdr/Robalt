import AppKit
import CoreGraphics
import CoreImage
import Foundation
import ScreenCaptureKit

/// Streams downscaled CGImages of a Roblox instance window for previews and watch checks.
/// Uses CG connection priming before any SCKit call (avoids CGS_REQUIRE_INIT abort).
public actor PreviewEngine {
    private var streams: [pid_t: SCStream] = [:]
    private var continuations: [pid_t: AsyncStream<CGImage>.Continuation] = [:]
    private var primed = false

    public init() {}

    private func primeCG() {
        guard !primed else { return }
        _ = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
        primed = true
    }

    /// SCKit exposes `SCWindow.owningProcess` only on newer SDKs; on macOS 14 SDKs
    /// match the CGWindowList pid to the SCWindowID instead.
    private func windowID(for pid: pid_t) -> CGWindowID? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return nil }
        for entry in list {
            guard (entry[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  let wid = entry[kCGWindowNumber as String] as? Int,
                  let bounds = entry[kCGWindowBounds as String] as? [String: Any],
                  let height = bounds["Height"] as? Int, height > 100 else { continue }
            return CGWindowID(wid)
        }
        return nil
    }

    public func start(pid: pid_t, width: Int = 480, fps: Int = 12) async throws -> AsyncStream<CGImage> {
        primeCG()
        stop(pid: pid)
        guard let targetID = windowID(for: pid) else { throw PreviewError.windowNotFound(pid) }

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let window = content.windows.first(where: { $0.windowID == targetID }) else {
            throw PreviewError.windowNotFound(pid)
        }

        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let ratio = min(1.0, CGFloat(width) / max(1, window.frame.width * scale))
        config.width = Int((window.frame.width * scale * ratio).rounded())
        config.height = Int((window.frame.height * scale * ratio).rounded())
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(fps))
        config.showsCursor = false
        config.capturesAudio = false

        let stream = SCStream(filter: filter, configuration: config, delegate: nil)
        let (asyncStream, continuation) = AsyncStream<CGImage>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let sink = PreviewSink { image in continuation.yield(image) }
        try stream.addStreamOutput(sink, type: SCStreamOutputType.screen,
                                   sampleHandlerQueue: DispatchQueue.global(qos: .userInteractive))
        try await stream.startCapture()

        streams[pid] = stream
        continuations[pid] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.stop(pid: pid) }
        }
        return asyncStream
    }

    public func stop(pid: pid_t) {
        if let stream = streams.removeValue(forKey: pid) {
            nonisolated(unsafe) let detached = stream
            Task.detached { try? await detached.stopCapture() }
        }
        continuations.removeValue(forKey: pid)?.finish()
    }

    public func stopAll() {
        for pid in streams.keys { stop(pid: pid) }
    }
}

public enum PreviewError: Error, LocalizedError {
    case windowNotFound(pid_t)
    public var errorDescription: String? {
        switch self {
        case .windowNotFound(let pid): return "No capturable window for process \(pid)."
        }
    }
}

private final class PreviewSink: NSObject, SCStreamOutput {
    private let onFrame: (CGImage) -> Void
    private let context = CIContext()
    init(onFrame: @escaping (CGImage) -> Void) {
        self.onFrame = onFrame
        super.init()
    }

    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                            of type: SCStreamOutputType) {
        guard type == .screen,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ci = CIImage(cvPixelBuffer: pixelBuffer)
        guard let cg = context.createCGImage(ci, from: ci.extent) else { return }
        onFrame(cg)
    }
}
