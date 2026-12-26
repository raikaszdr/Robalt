import Darwin
import Foundation

/// Minimal Discord IPC client for setting a custom RPC status on macOS.
/// No-op when Discord isn't running or no application ID is configured.
public final class DiscordRPCController: @unchecked Sendable {
    private let lock = NSLock()
    private var fd: Int32 = -1
    private var settings: DiscordSettings = DiscordSettings()
    private var pollTimer: DispatchSourceTimer?

    public init() {}

    deinit {
        disconnect()
        pollTimer?.cancel()
    }

    public func update(settings: DiscordSettings) {
        lock.lock()
        self.settings = settings
        lock.unlock()
        connectAndSet()
        startPollingIfNeeded()
    }

    private func startPollingIfNeeded() {
        guard pollTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 10, repeating: 10)
        timer.setEventHandler { [weak self] in self?.connectAndSet() }
        timer.resume()
        pollTimer = timer
    }

    private func connectAndSet() {
        let current = settings
        guard !current.rpcStatus.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let appID = current.rpcApplicationID?.trimmingCharacters(in: .whitespacesAndNewlines),
              !appID.isEmpty else { return }
        guard let path = Self.findSocket() else { return }
        lock.lock()
        if fd >= 0 {
            lock.unlock()
            return
        }
        let client = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard client >= 0 else { lock.unlock(); return }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else {
            Darwin.close(client); lock.unlock(); return
        }
        let pathCapacity = MemoryLayout.size(ofValue: addr.sun_path)
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: pathCapacity) { dest in
                for (i, byte) in bytes.enumerated() { dest[i] = CChar(bitPattern: byte) }
                dest[bytes.count] = 0
            }
        }
        let connected = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.connect(client, sa, socklen_t(MemoryLayout<sockaddr_un>.size)) == 0
            }
        }
        guard connected else { Darwin.close(client); lock.unlock(); return }
        fd = client
        lock.unlock()

        let handshake = Self.frame(opcode: 0, payload: ["v": 1, "client_id": appID])
        guard Self.send(client, data: handshake),
              let _ = Self.readFrame(client) else {
            disconnect()
            return
        }
        let activity: [String: Any] = [
            "cmd": "SET_ACTIVITY",
            "args": [
                "pid": ProcessInfo.processInfo.processIdentifier,
                "activity": ["state": "Robalt", "details": current.rpcStatus],
            ],
            "nonce": UUID().uuidString,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: activity) {
            _ = Self.send(client, data: Self.frame(opcode: 1, payloadData: data))
        }
    }

    private func disconnect() {
        lock.lock()
        if fd >= 0 { Darwin.close(fd); fd = -1 }
        lock.unlock()
    }

    private static func findSocket() -> String? {
        let fm = FileManager.default
        let support = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/discord")
        if let entries = try? fm.contentsOfDirectory(atPath: support.path) {
            let candidates = entries
                .filter { $0.hasPrefix("ipc-unix-socket-") }
                .compactMap { name -> (String, Date)? in
                    let path = support.appendingPathComponent(name).path
                    let attrs = try? fm.attributesOfItem(atPath: path)
                    return (path, attrs?[.modificationDate] as? Date ?? .distantPast)
                }
                .sorted { $0.1 > $1.1 }
            if let first = candidates.first { return first.0 }
        }
        for i in 0..<10 {
            let path = "/tmp/discord-ipc-\(i)"
            if fm.fileExists(atPath: path) { return path }
        }
        return nil
    }

    private static func frame(opcode: UInt32, payload: [String: Any]) -> Data {
        let data = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
        return frame(opcode: opcode, payloadData: data)
    }

    private static func frame(opcode: UInt32, payloadData: Data) -> Data {
        var header = Data()
        var op = opcode
        var len = UInt32(payloadData.count)
        withUnsafeBytes(of: &op) { header.append(contentsOf: $0) }
        withUnsafeBytes(of: &len) { header.append(contentsOf: $0) }
        header.append(payloadData)
        return header
    }

    private static func send(_ fd: Int32, data: Data) -> Bool {
        var remaining = data.count
        return data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return false }
            var offset = 0
            while remaining > 0 {
                let n = Darwin.send(fd, base.advanced(by: offset), remaining, 0)
                if n <= 0 { return false }
                offset += n
                remaining -= n
            }
            return true
        }
    }

    private static func readFrame(_ fd: Int32) -> Data? {
        var header = [UInt8](repeating: 0, count: 8)
        var readBytes = 0
        while readBytes < 8 {
            let n = header.withUnsafeMutableBytes { Darwin.recv(fd, $0.baseAddress!.advanced(by: readBytes), 8 - readBytes, 0) }
            if n <= 0 { return nil }
            readBytes += n
        }
        let length = Int(header[4]) | (Int(header[5]) << 8) | (Int(header[6]) << 16) | (Int(header[7]) << 24)
        var body = [UInt8](repeating: 0, count: min(length, 64_000))
        var bodyRead = 0
        while bodyRead < body.count {
            let remaining = body.count - bodyRead
            let n = body.withUnsafeMutableBytes { Darwin.recv(fd, $0.baseAddress!.advanced(by: bodyRead), remaining, 0) }
            if n <= 0 { return nil }
            bodyRead += n
        }
        return Data(body)
    }
}
