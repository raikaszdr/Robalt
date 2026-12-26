import AppKit
import SwiftUI
import RobaltCore

struct SettingsView: View {
    @Binding var page: RobaltPage
    @Environment(RobaltAppModel.self) private var model
    @Environment(\.robaltTheme) private var theme
    @State private var search = ""
    @State private var section: SettingsSection = .appearance
    @State private var permissionState = Permissions.current()

    private enum SettingsSection: String, CaseIterable, Identifiable {
        case appearance = "Appearance"
        case instances = "Instances"
        case alerts = "Alerts"
        case diagnostics = "Diagnostics"
        case about = "About"
        var id: String { rawValue }
    }

    private var preferences: RobaltPreferences { model.preferences }

    private func update(_ mutate: (inout RobaltPreferences) -> Void) {
        var p = preferences
        mutate(&p)
        model.updatePreferences(p)
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(theme.onSurfaceVariant)
                    TextField("Search settings…", text: $search).pillInput(.soft)
                }
                ForEach(SettingsSection.allCases) { item in
                    Button { section = item } label: {
                        Text(item.rawValue).font(.robaltLabel(13))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .foregroundStyle(section == item ? theme.onSurface : theme.onSurfaceVariant)
                            .background(Capsule().fill(section == item ? theme.surfaceContainerHigh : .clear))
                    }.buttonStyle(.plain)
                }
                Spacer()
            }
            .frame(width: 210)
            .padding(.trailing, 20)
            .overlay(alignment: .trailing) { Rectangle().fill(theme.divider).frame(width: 1) }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(section.rawValue).font(.robaltDisplay(28)).foregroundStyle(theme.onSurface)
                    Text(subtitle).font(.robaltBody(12)).foregroundStyle(theme.onSurfaceVariant)
                        .padding(.bottom, 16)

                    switch section {
                    case .appearance: appearanceRows
                    case .instances: instanceRows
                    case .alerts: alertRows
                    case .diagnostics: diagnosticsRows
                    case .about: aboutRows
                    }
                }
                .frame(maxWidth: 820, alignment: .leading)
            }
        }
    }

    private var subtitle: String {
        switch section {
        case .appearance: return "Look and feel"
        case .instances: return "How previews and launches behave"
        case .alerts: return "Which events reach Discord"
        case .diagnostics: return "Permissions, logs, and recovery"
        case .about: return "Local-only macOS manager"
        }
    }

    private func matches(_ text: String) -> Bool {
        search.isEmpty || text.localizedCaseInsensitiveContains(search)
    }

    private func row<Control: View>(_ title: String, _ detail: String, @ViewBuilder control: () -> Control) -> some View {
        Group {
            if matches(title) || matches(detail) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.robaltLabel(13)).foregroundStyle(theme.onSurface)
                        Text(detail).font(.robaltBody(11)).foregroundStyle(theme.onSurfaceVariant)
                    }
                    Spacer()
                    control()
                }
                .padding(.vertical, 13)
                .overlay(alignment: .bottom) { Rectangle().fill(theme.divider).frame(height: 1) }
            }
        }
    }

    private func segmented<T: Hashable>(_ options: [(String, T)], selection: T, onChange: @escaping (T) -> Void) -> some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.1) { label, value in
                Button {
                    onChange(value)
                } label: {
                    Text(label).font(.robaltLabel(11))
                        .padding(.horizontal, 11).padding(.vertical, 5)
                        .foregroundStyle(selection == value ? theme.onSurface : theme.onSurfaceVariant)
                        .background(Capsule().fill(selection == value ? theme.surfaceContainerHighest : .clear))
                }.buttonStyle(.plain)
            }
        }
        .padding(3).background(Capsule().fill(theme.surfaceContainerLow))
        .overlay(Capsule().stroke(theme.border, lineWidth: 1))
    }

    private var appearanceRows: some View {
        VStack(spacing: 0) {
            row("Themes", "Ready-made colours to start from.") {
                let themes: [(String, UInt32)] = [
                    ("Robalt", 0x4C6FFF), ("Midnight", 0x6C5CE7), ("Lime", 0xB4F000), ("Ocean", 0x00C2D1)
                ]
                HStack(spacing: 4) {
                    ForEach(themes, id: \.1) { name, seed in
                        Button {
                            update { $0.appearance.themeName = name; $0.appearance.accentSeed = seed }
                        } label: {
                            HStack(spacing: 5) {
                                Circle().fill(Color(hex: seed)).frame(width: 8, height: 8)
                                Text(name).font(.robaltLabel(11))
                            }
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .foregroundStyle(preferences.appearance.themeName == name ? theme.onSurface : theme.onSurfaceVariant)
                            .background(Capsule().fill(preferences.appearance.themeName == name ? theme.surfaceContainerHighest : .clear))
                        }.buttonStyle(.plain)
                    }
                }
            }
            row("Accent colour", "Buttons, switches and highlights.") {
                HStack(spacing: 6) {
                    ForEach([UInt32(0x4C6FFF), 0xB4F000, 0xFF6A4C, 0x8C5CFF, 0x62E5D2, 0xFFAA32], id: \.self) { seed in
                        Button {
                            update { $0.appearance.accentSeed = seed }
                        } label: {
                            Circle().fill(Color(hex: seed)).frame(width: 16, height: 16)
                                .overlay(Circle().stroke(theme.onSurface, lineWidth: preferences.appearance.accentSeed == seed ? 2 : 0))
                        }.buttonStyle(.plain)
                    }
                    ColorPicker("", selection: Binding(
                        get: { Color(hex: preferences.appearance.accentSeed) },
                        set: { color in
                            if let hex = color.hexValue { update { $0.appearance.accentSeed = hex } }
                        }))
                        .labelsHidden().frame(width: 24, height: 24)
                }
            }
            row("Corners", "How round panels and buttons are.") {
                segmented([("Soft", "soft"), ("Default", "default"), ("Round", "round")],
                          selection: preferences.appearance.cornerStyle) { value in update { $0.appearance.cornerStyle = value } }
            }
            row("Density", "Card size on the home screen.") {
                segmented([("Detailed", "detailed"), ("Compact", "compact")],
                          selection: preferences.appearance.density) { value in update { $0.appearance.density = value } }
            }
            row("Compact island", "Hide the sidebar and use a compact pill rail.") {
                ExpressiveToggle(title: "", subtitle: nil, isOn: Binding(
                    get: { preferences.interface.compactIsland },
                    set: { value in update { $0.interface.compactIsland = value } }))
                    .frame(width: 90)
            }
            row("Reduce motion", "Turn down springs and transitions.") {
                ExpressiveToggle(title: "", subtitle: nil, isOn: Binding(
                    get: { preferences.appearance.reduceMotion },
                    set: { value in update { $0.appearance.reduceMotion = value } }))
                    .frame(width: 90)
            }
        }
    }

    private var instanceRows: some View {
        VStack(spacing: 0) {
            row("Preview quality", "Frame width sent to the preview grid.") {
                segmented([("360p", 360), ("480p", 480), ("640p", 640)],
                          selection: preferences.previews.width) { value in update { $0.previews.width = value } }
            }
            row("Preview rate", "Frames per second per client.") {
                segmented([("8 fps", 8), ("12 fps", 12), ("15 fps", 15)],
                          selection: preferences.previews.fps) { value in update { $0.previews.fps = value } }
            }
            row("Click preview to focus", "Bring a client forward when you click its picture.") {
                ExpressiveToggle(title: "", subtitle: nil, isOn: Binding(
                    get: { preferences.previews.clickToFocus },
                    set: { value in update { $0.previews.clickToFocus = value } })).frame(width: 90)
            }
            row("Launch stagger", "Wait between starting accounts on limited memory.") {
                segmented([("Off", 0), ("1.2 s", 1200), ("3 s", 3000)],
                          selection: preferences.instances.launchStaggerMs) { value in update { $0.instances.launchStaggerMs = value } }
            }
            row("Auto-tile after batch", "Arrange windows after Launch all finishes.") {
                ExpressiveToggle(title: "", subtitle: nil, isOn: Binding(
                    get: { preferences.instances.autoTile },
                    set: { value in update { $0.instances.autoTile = value } })).frame(width: 90)
            }
            row("Layout preset", "Window arrangement used by Arrange windows.") {
                segmented([("Equal", "equal"), ("2 up", "twoUp"), ("3 up", "threeUp"), ("Grid", "grid"), ("Stack", "stack")],
                          selection: preferences.instances.layoutPreset) { value in update { $0.instances.layoutPreset = value } }
            }
            row("Main account", "Excluded from Launch all and Stop all once picked.") {
                Picker("", selection: Binding(
                    get: { preferences.instances.mainAccountID },
                    set: { value in update { $0.instances.mainAccountID = value } })) {
                    Text("None").tag(nil as UUID?)
                    ForEach(model.instances) { Text($0.displayName).tag(Optional($0.id)) }
                }.pickerStyle(.menu).frame(width: 180)
            }
        }
    }

    private var alertRows: some View {
        VStack(spacing: 0) {
            row("Match alerts", "Ping your Discord user ID when the watcher finds a match.") {
                toggleBinding(\.postMatches)
            }
            row("Launch alerts", "Send a test ping when an account starts.") {
                toggleBinding(\.postLaunches)
            }
            row("Quit alerts", "Send a test ping when an account stops.") {
                toggleBinding(\.postQuits)
            }
            row("Crash alerts", "Send a test ping when an instance disappears.") {
                toggleBinding(\.postCrashes)
            }
            row("Webhook and user ID", "Configured on the Discord page.") {
                Button("Open Discord") { page = .discord }.pillButton(.soft)
            }
        }
    }

    private func toggleBinding(_ keyPath: WritableKeyPath<RobaltPreferences.Alerts, Bool>) -> some View {
        ExpressiveToggle(title: "", subtitle: nil, isOn: Binding(
            get: { preferences.alerts[keyPath: keyPath] },
            set: { value in update { $0.alerts[keyPath: keyPath] = value } }))
            .frame(width: 90)
    }

    private var diagnosticsRows: some View {
        VStack(alignment: .leading, spacing: 16) {
            row("Permissions", "Required for window control and live previews.") {
                HStack(spacing: 8) {
                    StatusChip(text: "Screen Recording: \(permissionState.screenRecording ? "On" : "Off")",
                               tone: permissionState.screenRecording ? .running : .alert)
                    StatusChip(text: "Accessibility: \(permissionState.accessibility ? "On" : "Off")",
                               tone: permissionState.accessibility ? .running : .alert)
                    Button("Check again") { permissionState = Permissions.current() }.pillButton(.soft)
                }
            }
            ForEach(permissionState.remediation, id: \.self) { message in
                Text(message).font(.robaltBody(12)).foregroundStyle(theme.onSurfaceVariant)
            }
            row("Request access", "Trigger the system prompts for any missing permission.") {
                Button("Request access") {
                    permissionState = Permissions.requestIfNeeded()
                }.pillButton(.filled)
            }
            row("Backup", "Keep a last-good copy of instances and preferences.") {
                Button("Back up now") { ConfigBackup.backup() }.pillButton(.soft)
            }
            row("Restore", "Bring back the last good configuration.") {
                Button("Restore") { model.restoreBackup() }.pillButton(.soft)
            }
            row("Start fresh", "Clear current config while keeping a .old copy.") {
                Button("Start fresh") { model.startFresh() }.pillButton(.soft)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Preview diagnostics").font(.robaltLabel(13)).foregroundStyle(theme.onSurface)
                let logURL = FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent("Library/Application Support/Robalt/preview-debug.log")
                let log = (try? String(contentsOf: logURL, encoding: .utf8)) ?? "No preview errors logged."
                ScrollView {
                    Text(log).font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.onSurfaceVariant)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 140)
                .padding(12)
                .background(theme.surfaceContainerLow)
                .clipShape(RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))
            }
            .padding(.top, 6)
        }
    }

    private var aboutRows: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Robalt").font(.robaltTitle(20)).foregroundStyle(theme.onSurface)
            Text("A local macOS manager for multiple Roblox accounts. No input automation, no cloud services, and no account data sent anywhere.")
                .font(.robaltBody(13)).foregroundStyle(theme.onSurfaceVariant)
            Text("Shortcuts: ⌘L launch all · ⌘T arrange windows · ⌘R refresh previews · ⌘, settings")
                .font(.robaltBody(12)).foregroundStyle(theme.onSurfaceVariant)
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
