import SwiftUI
import RobaltCore

struct DiscordView: View {
    @Environment(RobaltAppModel.self) private var model
    @Environment(\.robaltTheme) private var theme

    @State private var statusMessage: String?
    @State private var isSending = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Discord")
                    .font(.robaltDisplay(34))
                    .tracking(-1.1)
                    .foregroundStyle(theme.onSurface)
                Text("Link your webhook and user ID so Robalt can ping you on a match.")
                    .font(.robaltBody(14))
                    .foregroundStyle(theme.onSurfaceVariant)
            }

            ExpressiveCard {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Alerts")
                        .font(.robaltTitle(20))
                        .foregroundStyle(theme.onSurface)
                    PillInput(title: "Webhook URL",
                              placeholder: "https://discord.com/api/webhooks/…",
                              text: Binding(
                                get: { model.discord.webhookURL ?? "" },
                                set: { model.discord.webhookURL = $0.isEmpty ? nil : $0 }))
                    PillInput(title: "Your Discord user ID",
                              placeholder: "Numbers only — enable Developer Mode to copy it",
                              text: Binding(
                                get: { model.discord.userID ?? "" },
                                set: { model.discord.userID = $0.isEmpty ? nil : $0 }))
                    HStack(spacing: 12) {
                        Button("Send test ping") {
                            Task {
                                isSending = true
                                do {
                                    _ = try await DiscordClient.sendTestPing(settings: model.discord)
                                    statusMessage = "Test ping sent — check Discord."
                                } catch {
                                    statusMessage = error.localizedDescription
                                }
                                isSending = false
                            }
                        }
                        .pillButton(.filled)
                        .disabled(isSending)
                        if let statusMessage {
                            Text(statusMessage)
                                .font(.robaltBody(13))
                                .foregroundStyle(theme.onSurfaceVariant)
                                .transition(.opacity)
                        }
                    }
                }
                .frame(maxWidth: 720, alignment: .leading)
                .animation(RobaltTheme.fadeAnimation, value: statusMessage)
            }

            ExpressiveCard {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Rich presence")
                        .font(.robaltTitle(20))
                        .foregroundStyle(theme.onSurface)
                    PillInput(title: "Custom status",
                              placeholder: "e.g. FarmingDFT",
                              text: Binding(
                                get: { model.discord.rpcStatus },
                                set: { model.discord.rpcStatus = $0 }))
                    PillInput(title: "Discord application ID (optional)",
                              placeholder: "Needed to show a custom status via Discord IPC",
                              text: Binding(
                                get: { model.discord.rpcApplicationID ?? "" },
                                set: { model.discord.rpcApplicationID = $0.isEmpty ? nil : $0 }))
                    StatusChip(
                        text: model.discord.rpcStatus.isEmpty ? "Status off" : "Status: \(model.discord.rpcStatus)",
                        tone: model.discord.rpcStatus.isEmpty ? .stopped : .running)
                }
                .frame(maxWidth: 720, alignment: .leading)
            }
            Spacer()
        }
        .onChange(of: model.discord) { _, new in model.updateDiscord(new) }
    }
}
