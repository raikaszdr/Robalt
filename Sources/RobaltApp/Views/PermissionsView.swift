import SwiftUI
import RobaltCore

struct PermissionsView: View {
    let state: PermissionState
    let onAccept: () -> Void

    @Environment(\.robaltTheme) private var theme
    @State private var current: PermissionState

    init(state: PermissionState, onAccept: @escaping () -> Void) {
        self.state = state
        self.onAccept = onAccept
        _current = State(initialValue: state)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Let Robalt see your windows")
                .font(.robaltDisplay(28))
                .tracking(-0.8)
                .foregroundStyle(theme.onSurface)
            Text("Two macOS permissions let Robalt show live previews and arrange your instances. Everything stays on your Mac.")
                .font(.robaltBody(14))
                .foregroundStyle(theme.onSurfaceVariant)

            if !current.screenRecording {
                permissionRow(
                    title: "Screen Recording",
                    body: "Needed for live previews and watching for a match.",
                    button: "Open Screen Recording settings",
                    kind: .screenRecording)
            }
            if !current.accessibility {
                permissionRow(
                    title: "Accessibility",
                    body: "Needed to tidy your windows side by side.",
                    button: "Open Accessibility settings",
                    kind: .accessibility)
            }

            HStack(spacing: 10) {
                if !current.allGranted {
                    Button("Request access") {
                        current = Permissions.requestIfNeeded()
                    }.pillButton(.filled)
                }
                Button("Check again") {
                    current = Permissions.current()
                }.pillButton(.tonal)
                Spacer()
                Button("Continue anyway") { onAccept() }.pillButton(.soft)
                if current.allGranted {
                    Button("Start using Robalt") { onAccept() }.pillButton(.filled)
                }
            }
        }
        .padding(32)
        .frame(width: 540)
        .background(theme.surfaceContainer)
        .environment(\.robaltTheme, theme)
        .preferredColorScheme(.dark)
    }

    private func permissionRow(title: String, body: String, button: String,
                               kind: Permissions.PermissionKind) -> some View {
        ExpressiveCard(surface: { $0.surfaceContainerHigh }) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(title).font(.robaltTitle(17)).foregroundStyle(theme.onSurface)
                    Spacer()
                    StatusChip(text: "Off", tone: .alert)
                }
                Text(body).font(.robaltBody(13)).foregroundStyle(theme.onSurfaceVariant)
                Button(button) {
                    Permissions.openSettings(for: kind)
                }.pillButton(.tonal)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
