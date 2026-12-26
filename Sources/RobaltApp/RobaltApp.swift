import SwiftUI
import AppKit
import RobaltCore

enum RobaltPage: String, CaseIterable, Identifiable {
    case instances = "Instances"
    case watch = "Watch"
    case discord = "Discord"
    case macro = "Macro"
    case settings = "Settings"
    var id: String { rawValue }
}

@main
struct RobaltApp: App {
    @State private var page: RobaltPage = .instances
    @State private var model = RobaltAppModel()
    @State private var permissions = Permissions.current()
    @State private var showPermissions = false

    private var seed: UInt32 {
        UInt32(clamping: max(0, Int(model.preferences.appearance.accentSeed)))
    }

    init() {
        RobaltFonts.register()
        RobaltTheme.preferredReducedMotion = model.preferences.appearance.reduceMotion
        DispatchQueue.main.async { NSApp.setActivationPolicy(.regular) }
    }

    var body: some Scene {
        WindowGroup("Robalt") {
            mainView
                .frame(minWidth: 980, minHeight: 680)
                .preferredColorScheme(.dark)
                .environment(\.robaltTheme, RobaltTheme(
                    seed: seed,
                    cornerStyle: model.preferences.appearance.cornerStyle))
                .environment(model)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    RobaltTheme.preferredReducedMotion = model.preferences.appearance.reduceMotion
                    permissions = Permissions.requestIfNeeded()
                    if !permissions.allGranted { showPermissions = true }
                }
                .onChange(of: model.preferences.appearance.reduceMotion) { _, value in
                    RobaltTheme.preferredReducedMotion = value
                }
                .sheet(isPresented: $showPermissions) {
                    PermissionsView(state: permissions, onAccept: { showPermissions = false })
                }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1280, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Robalt") {
                Button("Launch all") { model.launchAll() }.keyboardShortcut("l", modifiers: .command)
                Button("Arrange windows") { model.tileWindows() }.keyboardShortcut("t", modifiers: .command)
                Button("Refresh previews") { model.syncPreviews(force: true) }.keyboardShortcut("r", modifiers: .command)
                Button("Settings…") { page = .settings }.keyboardShortcut(",", modifiers: .command)
            }
        }
    }

    private var mainView: some View {
        VStack(spacing: 0) {
            IslandBar(page: $page)
            HStack(spacing: 0) {
                if !model.preferences.interface.compactIsland && page != .instances {
                    sidebar
                }
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(24)
                    .background(theme.surface)
            }
        }
        .background(theme.surface)
    }

    private var theme: RobaltTheme {
        RobaltTheme(seed: seed, cornerStyle: model.preferences.appearance.cornerStyle)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(RobaltPage.allCases) { item in
                Button {
                    withAnimation(RobaltTheme.spatialAnimation) { page = item }
                } label: {
                    HStack(spacing: 10) {
                        Text(item.rawValue).font(.robaltLabel(13))
                        Spacer()
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .foregroundStyle(page == item ? theme.onSurface : theme.onSurfaceVariant)
                    .background(Capsule().fill(page == item ? theme.surfaceContainerHigh : .clear))
                    .contentShape(Capsule())
                }.buttonStyle(.plain)
            }
            Spacer()
            StatusChip(text: "Local only", tone: .neutral).padding(16)
        }
        .frame(width: 180)
        .background(theme.surfaceContainerLow)
        .overlay(alignment: .trailing) { Rectangle().fill(theme.divider).frame(width: 1) }
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .instances: InstancesView()
        case .watch: WatchView()
        case .discord: DiscordView()
        case .macro: MacroView()
        case .settings: SettingsView(page: $page)
        }
    }
}
