import SwiftUI
import RobaltCore

struct CommandStrip: View {
    @Environment(RobaltAppModel.self) private var model
    @Environment(\.robaltTheme) private var theme
    @Namespace private var ns

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    Circle().fill(theme.good).frame(width: 7, height: 7)
                    Text(model.capacityLabel).font(.robaltLabel(12)).foregroundStyle(theme.onSurface)
                }
                Text(String(format: "CPU — %.0f%%", model.totalCPUPercent))
                    .font(.robaltLabel(12)).foregroundStyle(theme.onSurfaceVariant)
                Text(String(format: "Memory — %.1f GB", Double(model.totalMemoryBytes) / 1_073_741_824))
                    .font(.robaltLabel(12)).foregroundStyle(theme.onSurfaceVariant)

                Spacer()

                HStack(spacing: 2) {
                    ForEach(["detailed", "compact"], id: \.self) { density in
                        Button {
                            var p = model.preferences
                            p.appearance.density = density
                            model.updatePreferences(p)
                        } label: {
                            Text(density.capitalized).font(.robaltLabel(11))
                                .padding(.horizontal, 11).padding(.vertical, 4)
                                .foregroundStyle(model.preferences.appearance.density == density ? theme.onSurface : theme.onSurfaceVariant)
                                .background {
                                    if model.preferences.appearance.density == density {
                                        Capsule().fill(theme.surfaceContainerHighest)
                                            .matchedGeometryEffect(id: "density", in: ns)
                                    }
                                }
                        }.buttonStyle(.plain)
                    }
                }
                .padding(3).background(Capsule().fill(theme.surfaceContainerLow))

                HStack(spacing: 6) {
                    Button("Tile") { model.tileWindows() }.pillButton(.soft)
                    Button(model.isLaunchingAll ? "Launching…" : "Launch all") { model.launchAll() }.pillButton(.soft)
                    Button("Stop all") { model.stopAll() }.pillButton(.soft)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(theme.surfaceContainerLow))
            .overlay(Capsule().stroke(theme.border, lineWidth: 1))

            if let message = model.errorMessage {
                HStack(spacing: 12) {
                    Image(systemName: "exclamationmark.circle").foregroundStyle(theme.error)
                    Text(message).font(.robaltBody(12)).foregroundStyle(theme.onSurface)
                    Spacer()
                    Button("Dismiss") { model.errorMessage = nil }.pillButton(.soft)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(theme.surfaceContainer)
                .clipShape(RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
                    .stroke(theme.border, lineWidth: 1))
            }
        }
    }
}
