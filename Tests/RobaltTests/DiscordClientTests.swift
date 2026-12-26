import AppKit
import Darwin
import Foundation
@testable import RobaltCore

func runDiscordClientTests() {
    test("validateRejectsBlankWebhookAndBlankUserID") {
        let errors = DiscordClient.validate(DiscordSettings(webhookURL: "", userID: "", rpcStatus: ""))
        try expect(errors.contains(where: { $0.localizedCaseInsensitiveContains("webhook") }),
                   "expected a webhook error: \(errors)")
        try expect(errors.contains(where: { $0.localizedCaseInsensitiveContains("user id") }),
                   "expected a user id error: \(errors)")
    }

    test("validateRejectsMalformedWebhookAndNonNumericUserID") {
        let errors = DiscordClient.validate(DiscordSettings(
            webhookURL: "https://example.com/not-a-webhook",
            userID: "abc",
            rpcStatus: ""
        ))
        try expect(errors.count == 2, "expected 2 errors, got \(errors)")
    }

    test("validateAcceptsValidSettings") {
        let errors = DiscordClient.validate(DiscordSettings(
            webhookURL: "https://discord.com/api/webhooks/123456/abcdef",
            userID: "123456789",
            rpcStatus: "Farming"
        ))
        try expect(errors.isEmpty, "expected no errors, got \(errors)")
    }

    test("sendMatchPingPostsUserMentionAndInstanceName") {
        let server = MockWebhookServer()
        defer { server.stop() }
        let settings = DiscordSettings(
            webhookURL: "http://127.0.0.1:\(server.port)/api/webhooks/1/token",
            userID: "12345",
            rpcStatus: ""
        )
        let sem = DispatchSemaphore(value: 0)
        Task {
            try? await DiscordClient.sendMatchPing(
                MatchNotification(instanceName: "Example", screenshotURL: nil), settings: settings)
            sem.signal()
        }
        try expect(sem.wait(timeout: .now() + 5) == .success, "ping did not complete")
        try expect(server.lastBody?.contains("<@12345>") == true, "missing user mention: \(server.lastBody ?? "")")
        try expect(server.lastBody?.contains("Example") == true, "missing instance name: \(server.lastBody ?? "")")
    }

    test("sendMatchPingAttachesScreenshotWhenProvided") {
        let server = MockWebhookServer()
        defer { server.stop() }
        let png = makeTestPNG()
        try expect(!png.isEmpty, "test PNG generation failed")
        let imageURL = FileManager.default.temporaryDirectory.appendingPathComponent("robalt-match-\(UUID()).png")
        do { try png.write(to: imageURL) } catch { throw ExpectFailure(description: "write png: \(error)") }
        defer { try? FileManager.default.removeItem(at: imageURL) }

        let settings = DiscordSettings(
            webhookURL: "http://127.0.0.1:\(server.port)/api/webhooks/1/token",
            userID: "12345",
            rpcStatus: ""
        )
        let sem = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var caught: Error?
        Task {
            defer { sem.signal() }
            do {
                try await DiscordClient.sendMatchPing(
                    MatchNotification(instanceName: "Example", screenshotURL: imageURL), settings: settings)
            } catch { caught = error }
        }
        try expect(sem.wait(timeout: .now() + 10) == .success, "ping did not complete")
        if let caught { throw ExpectFailure(description: "send failed: \(caught)") }
        Thread.sleep(forTimeInterval: 0.1)
        try expect(server.lastBody?.contains("filename=\"match.png\"") == true,
                   "missing multipart image attachment (body len \(server.lastBody?.count ?? 0)): \(server.debugInfo)")
        try expect(server.lastBody?.contains("<@12345>") == true, "missing mention in multipart body")
    }
}

private func makeTestPNG() -> Data {
    let size = CGSize(width: 8, height: 8)
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8,
                        bytesPerRow: 32, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 0.3, green: 0.4, blue: 1, alpha: 1))
    ctx.fill(CGRect(origin: .zero, size: size))
    let image = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: image)
    return rep.representation(using: .png, properties: [:])!
}

private final class MockWebhookServer {
    private let socket: Int32
    nonisolated(unsafe) var port: UInt16 = 0
    nonisolated(unsafe) var lastBody: String?
    nonisolated(unsafe) var debugInfo = ""
    private let flag = ProcessAliveFlag()
    private var running: Bool {
        get { flag.value }
        set { flag.value = newValue }
    }

    init() {
        socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        addr.sin_port = 0
        _ = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.bind(socket, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        _ = Darwin.listen(socket, 4)
        var bound = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &bound) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.getsockname(socket, sa, &len)
            }
        }
        port = UInt16(bigEndian: bound.sin_port)
        DispatchQueue.global(qos: .utility).async { [weak self] in self?.serve() }
    }

    private func serve() {
        while running {
            let client = Darwin.accept(socket, nil, nil)
            guard client >= 0 else { return }
            var request = Data()
            var buf = [UInt8](repeating: 0, count: 16384)
            while true {
                let n = Darwin.recv(client, &buf, buf.count, 0)
                if n <= 0 { break }
                request.append(contentsOf: buf[0..<n])
                if request.count > 2_000_000 { break }
                if let headerEnd = request.range(of: Data([0x0D, 0x0A, 0x0D, 0x0A])) {
                    let headerSize = headerEnd.upperBound
                    let header = String(data: request.prefix(headerSize), encoding: .utf8) ?? ""
                    var expected = 0
                    if let match = header.range(of: "Content-Length: ", options: .caseInsensitive) {
                        let line = header[match.upperBound...].prefix(while: { $0.isNumber })
                        expected = Int(line) ?? 0
                    }
                    if request.count >= headerSize + expected { break }
                }
            }
            lastBody = String(decoding: request.prefix(100_000), as: UTF8.self)
            debugInfo = "bytes=\(request.count)"
            let response = "HTTP/1.1 204 No Content\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
            _ = response.withCString { Darwin.send(client, $0, strlen($0), 0) }
            Darwin.close(client)
        }
    }

    func stop() {
        running = false
        Darwin.close(socket)
    }
}
