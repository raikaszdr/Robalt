import AppKit
import SwiftUI
import RobaltCore

struct PreviewTile: View {
    let instance: RobloxInstance
    let image: CGImage?
    let metrics: ProcessMetrics?
    let history: [Double]
    let isMain: Bool
    let isFavorite: Bool
    let compact: Bool
    @Environment(RobaltAppModel.self) private var model
    @Environment(\.robaltTheme) private var theme

    private var running: Bool { instance.state == .running }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(theme.surfaceContainerLow)
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable().aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    Image(systemName: running ? "display.2" : "pause.rectangle")
                        .font(.system(size: 22))
                        .foregroundStyle(theme.onSurfaceVariant.opacity(0.7))
                }
            }
            .frame(height: compact ? 100 : 148)
            .contentShape(Rectangle())
            .onTapGesture {
                if running && model.preferences.previews.clickToFocus { model.focus(instance) }
            }

            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(theme.tertiaryContainer)
                    .frame(width: 21, height: 21)
                    .overlay(Text("🙂").font(.system(size: 11)))
                Text(instance.displayName).font(.robaltLabel(13)).foregroundStyle(theme.onSurface)
                Spacer()
                if isMain {
                    Text("MAIN").font(.robaltLabel(9)).foregroundStyle(theme.onPrimary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(theme.primary))
                }
                if isFavorite {
                    Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(theme.tertiary)
                }
                StatusChip(text: running ? "Running" : "Stopped", tone: running ? .running : .neutral)
            }

            Text(running ? "Active for \(formatDuration(metrics?.uptimeSeconds ?? 0))" : "Not running")
                .font(.robaltBody(11)).foregroundStyle(theme.onSurfaceVariant)

            if !compact {
                HStack(spacing: 6) {
                    Text("\(model.preferences.previews.width)p at \(model.preferences.previews.fps) FPS")
                        .font(.robaltLabel(10)).foregroundStyle(theme.onSurfaceVariant)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(theme.surfaceContainerHigh))
                }
            }

            if running {
                HStack(spacing: 8) {
                    Text("CPU").font(.robaltLabel(9)).foregroundStyle(theme.onSurfaceVariant)
                    Meter(fraction: (metrics?.cpuPercent ?? 0) / 100, color: theme.tertiary)
                    Text(String(format: "%.0f%%", metrics?.cpuPercent ?? 0))
                        .font(.robaltLabel(9)).foregroundStyle(theme.onSurfaceVariant)
                    Text("Mem").font(.robaltLabel(9)).foregroundStyle(theme.onSurfaceVariant)
                    Meter(fraction: min(1, Double(metrics?.memoryBytes ?? 0) / (4 * 1_073_741_824)), color: theme.primary)
                    Text(String(format: "%.0f MB", Double(metrics?.memoryBytes ?? 0) / 1_048_576))
                        .font(.robaltLabel(9)).foregroundStyle(theme.onSurfaceVariant)
                }
                if !compact { Sparkline(values: history) }
            }

            HStack(spacing: 6) {
                if running {
                    Button("Show") { model.focus(instance) }.pillButton(.soft)
                    Button("Minimize") { model.minimize(instance) }.pillButton(.soft)
                } else {
                    Button("Launch") { model.launch(instance) }.pillButton(.filled)
                }
                Spacer()
                Menu {
                    Button("Focus") { model.focus(instance) }.disabled(!running)
                    Button("Minimize") { model.minimize(instance) }.disabled(!running)
                    Button("Refresh preview") { model.refreshPreview(instance) }.disabled(!running)
                    Divider()
                    Button("Mark as MAIN") {
                        var p = model.preferences
                        p.instances.mainAccountID = instance.id
                        model.updatePreferences(p)
                    }
                    Button("Toggle favorite") { model.toggleFavorite(instance.id) }
                    Divider()
                    Button("Quit", role: .destructive) { model.quit(instance) }.disabled(!running)
                    Button("Remove", role: .destructive) { model.remove(instance) }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 12))
                        .frame(width: 28, height: 24)
                        .foregroundStyle(theme.onSurfaceVariant)
                        .background(Capsule().fill(theme.surfaceContainerHigh))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .padding(.top, 2)
        }
        .padding(10)
        .background(theme.surfaceContainerLow)
        .clipShape(RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
            .stroke(theme.border, lineWidth: 1))
        .animation(RobaltTheme.fadeAnimation, value: image != nil)
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let mins = Int(seconds) / 60
        return mins == 0 ? "<1m" : "\(mins)m"
    }
}

private struct Meter: View {
    let fraction: Double
    let color: Color
    var body: some View {
        GeometryReader { geo in
            Capsule().fill(color)
                .frame(width: geo.size.width * min(max(fraction, 0), 1))
        }
        .frame(height: 4)
        .background(Capsule().fill(Color(hex: 0x26262C)))
    }
}
