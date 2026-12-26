import AppKit
import CoreGraphics
import SwiftUI
import RobaltCore

struct PreviewTile: View {
    let instance: RobloxInstance
    let image: CGImage?
    @Environment(\.robaltTheme) private var theme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(theme.surfaceContainerLow)
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                VStack(spacing: 6) {
                    Image(systemName: instance.state == .running ? "display.2" : "pause.rectangle")
                        .font(.system(size: 24))
                        .foregroundStyle(theme.onSurfaceVariant.opacity(0.7))
                    Text(instance.state == .running ? "Starting preview…" : "Not running")
                        .font(.robaltLabel(12))
                        .foregroundStyle(theme.onSurfaceVariant)
                }
            }
        }
        .aspectRatio(16 / 10, contentMode: .fit)
        .animation(RobaltTheme.fadeAnimation, value: image != nil)
    }
}
