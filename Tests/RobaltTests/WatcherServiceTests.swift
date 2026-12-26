import AppKit
import CoreGraphics
import Foundation
@testable import RobaltCore

func runWatcherServiceTests() {
    let accountA = UUID()
    let accountB = UUID()
    let hit = makeSolid(size: CGSize(width: 40, height: 40), red: 1)
    let miss = makeSolid(size: CGSize(width: 40, height: 40), red: 0)

    test("targetInstanceIgnoresFramesFromOtherInstances") {
        let h = WatcherHarness(isHit: { $0 === hit })
        let settings = WatchSettings(target: .instance(accountA), frequency: .everyAppearance,
                                     saveScreenshot: false, threshold: 0.8)
        runAsync {
            await h.service.setInstanceName("Account A", for: accountA)
            await h.service.setInstanceName("Account B", for: accountB)
            await h.service.setTemplate(hit)
            await h.service.start(settings: settings, discord: DiscordSettings())
            await h.service.ingest(frame: hit, instanceID: accountB)
        }
        try expect(h.pings.isEmpty, "other instance triggered a ping: \(h.pings)")
        runAsync { await h.service.ingest(frame: hit, instanceID: accountA) }
        try expect(h.pings.count == 1, "expected exactly 1 ping, got \(h.pings.count)")
        try expect(h.pings.first?.instanceName == "Account A", "wrong instance in ping")
    }

    test("onceEmitsOnlyOnePingPerSession") {
        let h = WatcherHarness(isHit: { $0 === hit })
        let settings = WatchSettings(target: .all, frequency: .once,
                                     saveScreenshot: false, threshold: 0.8)
        runAsync {
            await h.service.setTemplate(hit)
            await h.service.start(settings: settings, discord: DiscordSettings())
            await h.service.ingest(frame: hit, instanceID: accountA)
            await h.service.ingest(frame: hit, instanceID: accountB)
            await h.service.ingest(frame: miss, instanceID: accountA)
            await h.service.ingest(frame: hit, instanceID: accountA)
        }
        try expect(h.pings.count == 1, "expected 1 ping for .once, got \(h.pings.count)")
    }

    test("everyAppearanceEmitsOnEachTransition") {
        let h = WatcherHarness(isHit: { $0 === hit })
        let settings = WatchSettings(target: .all, frequency: .everyAppearance,
                                     saveScreenshot: false, threshold: 0.8)
        runAsync {
            await h.service.setTemplate(hit)
            await h.service.start(settings: settings, discord: DiscordSettings())
            await h.service.ingest(frame: hit, instanceID: accountA)
            await h.service.ingest(frame: hit, instanceID: accountA)
            await h.service.ingest(frame: miss, instanceID: accountA)
            await h.service.ingest(frame: hit, instanceID: accountA)
        }
        try expect(h.pings.count == 2, "expected 2 pings, got \(h.pings.count)")
    }

    test("cooldownSuppressesRepeatsWithinWindow") {
        let h = WatcherHarness(isHit: { $0 === hit })
        let settings = WatchSettings(target: .all, frequency: .cooldown(30),
                                     saveScreenshot: false, threshold: 0.8)
        runAsync {
            await h.service.setTemplate(hit)
            await h.service.start(settings: settings, discord: DiscordSettings())
            await h.service.ingest(frame: hit, instanceID: accountA)
        }
        h.now = h.now.addingTimeInterval(10)
        runAsync { await h.service.ingest(frame: hit, instanceID: accountA) }
        try expect(h.pings.count == 1, "expected suppression inside cooldown, got \(h.pings.count)")
        h.now = h.now.addingTimeInterval(31)
        runAsync { await h.service.ingest(frame: hit, instanceID: accountA) }
        try expect(h.pings.count == 2, "expected ping after cooldown, got \(h.pings.count)")
    }

    test("clearingInstanceResetsItsMatchState") {
        let h = WatcherHarness(isHit: { $0 === hit })
        let settings = WatchSettings(target: .all, frequency: .everyAppearance,
                                     saveScreenshot: false, threshold: 0.8)
        runAsync {
            await h.service.setTemplate(hit)
            await h.service.start(settings: settings, discord: DiscordSettings())
            await h.service.ingest(frame: hit, instanceID: accountA)
        }
        try expect(h.pings.count == 1, "expected first ping")
        runAsync { await h.service.clear(instanceID: accountA) }
        runAsync { await h.service.ingest(frame: hit, instanceID: accountA) }
        try expect(h.pings.count == 2, "expected ping after clear, got \(h.pings.count)")
    }
}

private func runAsync(_ body: @escaping @Sendable () async -> Void) {
    let sem = DispatchSemaphore(value: 0)
    Task { await body(); sem.signal() }
    _ = sem.wait(timeout: .now() + 10)
}

private final class PingLog: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [MatchNotification] = []
    var all: [MatchNotification] {
        get { lock.lock(); defer { lock.unlock() }; return items }
        set { lock.lock(); items = newValue; lock.unlock() }
    }
}

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date = Date(timeIntervalSince1970: 1_000_000)
    var current: Date {
        get { lock.lock(); defer { lock.unlock() }; return value }
        set { lock.lock(); value = newValue; lock.unlock() }
    }
}

private final class WatcherHarness: @unchecked Sendable {
    let service: WatcherService
    let log = PingLog()
    let clock = TestClock()

    var pings: [MatchNotification] { log.all }
    var now: Date {
        get { clock.current }
        set { clock.current = newValue }
    }

    init(isHit: @escaping @Sendable (CGImage) -> Bool) {
        let log = self.log
        let clock = self.clock
        service = WatcherService(environment: WatcherEnvironment(
            match: { _, frame, _ in
                isHit(frame) ? MatchResult(score: 0.99, rect: .zero) : nil
            },
            ping: { notification in log.all.append(notification) },
            saveScreenshot: { _ in nil },
            now: { clock.current }
        ))
    }
}

private func makeSolid(size: CGSize, red: CGFloat) -> CGImage {
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                        bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: red, green: 0.2, blue: 0.4, alpha: 1))
    ctx.fill(CGRect(origin: .zero, size: size))
    return ctx.makeImage()!
}
