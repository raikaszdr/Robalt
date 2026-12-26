import Foundation

public struct DiscordSettings: Codable, Equatable, Sendable {
    public var webhookURL: String?
    public var userID: String?
    public var rpcStatus: String
    public var rpcApplicationID: String?

    public init(webhookURL: String? = nil, userID: String? = nil, rpcStatus: String = "",
                rpcApplicationID: String? = nil) {
        self.webhookURL = webhookURL
        self.userID = userID
        self.rpcStatus = rpcStatus
        self.rpcApplicationID = rpcApplicationID
    }
}

public struct MatchNotification: Equatable, Sendable {
    public let instanceName: String
    public let screenshotURL: URL?

    public init(instanceName: String, screenshotURL: URL? = nil) {
        self.instanceName = instanceName
        self.screenshotURL = screenshotURL
    }
}

public enum DiscordClient {
    public static func validate(_ settings: DiscordSettings) -> [String] {
        var errors: [String] = []
        let urlString = settings.webhookURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let id = settings.userID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if urlString.isEmpty {
            errors.append("Add your Discord webhook URL first.")
        } else {
            let validHosts: Set<String> = ["discord.com", "discordapp.com", "127.0.0.1", "localhost"]
            if let url = URL(string: urlString),
               let host = url.host?.lowercased(),
               validHosts.contains(host),
               url.path.hasPrefix("/api/webhooks/") {
                // ok
            } else {
                errors.append("That webhook URL doesn't look like a Discord webhook. Copy it from Discord's channel settings.")
            }
        }
        if id.isEmpty {
            errors.append("Enter your Discord user ID before starting a farm.")
        } else if !id.allSatisfy({ $0.isNumber }) {
            errors.append("Your Discord user ID should be numbers only.")
        }
        return errors
    }

    @discardableResult
    public static func sendMatchPing(_ notification: MatchNotification,
                                     settings: DiscordSettings) async throws -> Bool {
        try await send(notification: notification, settings: settings, isTest: false)
    }

    @discardableResult
    public static func sendTestPing(settings: DiscordSettings) async throws -> Bool {
        try await send(notification: MatchNotification(instanceName: "Robalt"), settings: settings, isTest: true)
    }

    private static func send(notification: MatchNotification,
                             settings: DiscordSettings, isTest: Bool) async throws -> Bool {
        let problems = validate(settings)
        guard problems.isEmpty,
              let urlString = settings.webhookURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: urlString),
              let userID = settings.userID?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            throw DiscordError.invalidSettings(problems)
        }

        let mention = "<@\(userID)>"
        let content = isTest
            ? "\(mention) Robalt test alert — your Discord pings are working."
            : "\(mention) Found it on \(notification.instanceName)."

        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        if let imageURL = notification.screenshotURL,
           let imageData = try? Data(contentsOf: imageURL), !imageData.isEmpty {
            let boundary = "----RobaltBoundary\(UUID().uuidString)"
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            var body = Data()
            func append(_ text: String) { body.append(Data(text.utf8)) }
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"content\"\r\n\r\n")
            append("\(content)\r\n")
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"file\"; filename=\"match.png\"\r\n")
            append("Content-Type: image/png\r\n\r\n")
            body.append(imageData)
            append("\r\n--\(boundary)--\r\n")
            request.httpBody = body
        } else {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let payload = ["content": content]
            request.httpBody = try JSONEncoder().encode(payload)
        }

        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw DiscordError.webhookFailed
        }
        return true
    }
}

public enum DiscordError: Error, LocalizedError, Equatable {
    case invalidSettings([String])
    case webhookFailed

    public var errorDescription: String? {
        switch self {
        case .invalidSettings(let problems): return problems.joined(separator: " ")
        case .webhookFailed: return "Discord didn't accept the alert. Check your webhook URL and try again."
        }
    }
}
