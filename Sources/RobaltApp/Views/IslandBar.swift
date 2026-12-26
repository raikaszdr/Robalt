import SwiftUI
import RobaltCore

struct IslandBar: View {
    @Binding var page: RobaltPage
    @Environment(RobaltAppModel.self) private var model
    @Environment(\.robaltTheme) private var theme

    private let sections: [(RobaltPage, String)] = [
        (.instances, "▤"), (.watch, "◎"), (.discord, "◈"), (.macro, "▶"), (.settings, "⚙")
    ]

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 7) {
                Circle().fill(theme.primary).frame(width: 9, height: 9)
                Text("Robalt").font(.robaltTitle(13)).foregroundStyle(theme.onSurface)
                Text("▾").font(.robaltLabel(10)).foregroundStyle(theme.onSurfaceVariant)
            }

            Spacer()

            HStack(spacing: 3) {
                ForEach(sections, id: \.0) { item, icon in
                    Button {
                        withAnimation(RobaltTheme.spatialAnimation) { page = item }
                    } label: {
                        Text(icon)
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 28, height: 28)
                            .foregroundStyle(page == item ? theme.onPrimary : theme.onSurfaceVariant)
                            .background(Capsule().fill(page == item ? theme.primary : .clear))
                    }
                    .buttonStyle(.plain)
                    .help(item.rawValue)
                }
                Text("\(model.instances.filter { $0.state == .running }.count)/\(model.instances.count) running")
                    .font(.robaltLabel(11))
                    .foregroundStyle(theme.onSurface)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(theme.surfaceContainerHigh))
                Text("● \(model.instances.filter { $0.state == .running }.count)")
                    .font(.robaltLabel(11))
                    .foregroundStyle(theme.tertiary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(theme.surfaceContainerHigh))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Capsule().fill(theme.surfaceContainerLow))
            .overlay(Capsule().stroke(theme.border, lineWidth: 1))

            Spacer()

            HStack(spacing: 12) {
                Button { model.sampleMetrics() } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 12))
                }.buttonStyle(.plain).help("Refresh metrics")
                Button { model.tileWindows() } label: {
                    Image(systemName: "square.grid.2x2").font(.system(size: 12))
                }.buttonStyle(.plain).help("Arrange windows")
                Button { page = .settings } label: {
                    Image(systemName: "gearshape").font(.system(size: 12))
                }.buttonStyle(.plain).help("Settings")
            }
            .foregroundStyle(theme.onSurfaceVariant)
        }
        .padding(.horizontal, 16)
        .frame(height: 42)
        .background(theme.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.divider).frame(height: 1) }
    }
}
