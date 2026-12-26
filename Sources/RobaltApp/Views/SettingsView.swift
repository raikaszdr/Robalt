import AppKit
import SwiftUI
import RobaltCore

struct SettingsView: View {
    @Binding var seedColor: Int
    @Environment(\.robaltTheme) private var theme
    @State private var permissionState = Permissions.current()

    private let presets: [(String, UInt32)] = [
        ("Robalt", 0x4C6FFF),
        ("Violet", 0x8C5CFF),
        ("Coral", 0xFF6A4C),
        ("Mint", 0x2FD3A7),
        ("Amber", 0xFFAA32),
        ("Rose", 0xFF5C8A),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Settings")
                    .font(.robaltDisplay(34))
                    .tracking(-1.1)
                    .foregroundStyle(theme.onSurface)
                Text("Pick any seed color — the whole palette follows.")
                    .font(.robaltBody(14))
                    .foregroundStyle(theme.onSurfaceVariant)
            }

            ExpressiveCard {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Palette")
                        .font(.robaltTitle(20))
                        .foregroundStyle(theme.onSurface)
                    HStack(spacing: 10) {
                        ForEach(presets, id: \.1) { name, hex in
                            Button {
                                withAnimation(RobaltTheme.spatialAnimation) {
                                    seedColor = Int(hex)
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Circle().fill(Color(hex: hex)).frame(width: 14, height: 14)
                                    Text(name).font(.robaltLabel(13))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .foregroundStyle(UInt32(seedColor) == hex ? theme.onPrimaryContainer : theme.onSurfaceVariant)
                                .background(Capsule().fill(UInt32(seedColor) == hex ? theme.primaryContainer : theme.surfaceContainerHigh))
                                .animation(RobaltTheme.spatialAnimation, value: seedColor)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack(spacing: 12) {
                        ColorPicker("Custom seed", selection: Binding(
                            get: { Color(hex: UInt32(seedColor)) },
                            set: { color in
                                if let hex = color.hexValue { seedColor = Int(hex) }
                            }))
                            .font(.robaltLabel(13))
                            .foregroundStyle(theme.onSurface)
                        Spacer()
                        Button("Check again") { permissionState = Permissions.current() }.pillButton(.soft)
                    }
                }
                .frame(maxWidth: 760, alignment: .leading)
            }

            ExpressiveCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Permissions")
                        .font(.robaltTitle(20))
                        .foregroundStyle(theme.onSurface)
                    HStack(spacing: 10) {
                        StatusChip(text: "Screen Recording: \(permissionState.screenRecording ? "On" : "Off")",
                                   tone: permissionState.screenRecording ? .running : .alert)
                        StatusChip(text: "Accessibility: \(permissionState.accessibility ? "On" : "Off")",
                                   tone: permissionState.accessibility ? .running : .alert)
                    }
                    ForEach(permissionState.remediation, id: \.self) { message in
                        Text(message).font(.robaltBody(13)).foregroundStyle(theme.onSurfaceVariant)
                    }
                }
                .frame(maxWidth: 760, alignment: .leading)
            }

            ExpressiveCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("About Robalt")
                        .font(.robaltTitle(20))
                        .foregroundStyle(theme.onSurface)
                    Text("A local macOS manager for multiple Roblox accounts. No input automation, no cloud services, no account data sent anywhere.")
                        .font(.robaltBody(13))
                        .foregroundStyle(theme.onSurfaceVariant)
                }
                .frame(maxWidth: 760, alignment: .leading)
            }
            Spacer()
        }
    }
}

private extension Color {
    var hexValue: UInt32? {
        guard let components = NSColor(self).usingColorSpace(.deviceRGB)?.cgColor.components,
              components.count >= 3 else { return nil }
        let r = Int((components[0] * 255).rounded())
        let g = Int((components[1] * 255).rounded())
        let b = Int((components[2] * 255).rounded())
        return UInt32(r) << 16 | UInt32(g) << 8 | UInt32(b)
    }
}
