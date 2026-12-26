import SwiftUI
import RobaltCore

enum RobaltPage: String, CaseIterable, Identifiable {
    case instances = "Instances"
    case watch = "Watch"
    case discord = "Discord"
    case settings = "Settings"
    var id: String { rawValue }
}

@main
struct RobaltApp: App {
    @AppStorage("seedColor") private var seedColor: Int = 0x4C6FFF
    @State private var page: RobaltPage = .instances
    @State private var model = RobaltAppModel()
    @State private var permissions = Permissions.current()
    @State private var showPermissions = false
    @Namespace private var navNamespace

    init() {
        RobaltFonts.register()
        DispatchQueue.main.async { NSApp.setActivationPolicy(.regular) }
    }

    var body: some Scene {
        WindowGroup("Robalt") {
            mainView
                .frame(minWidth: 980, minHeight: 680)
                .preferredColorScheme(.dark)
                .environment(\.robaltTheme, RobaltTheme(seed: UInt32(seedColor)))
                .environment(model)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    permissions = Permissions.requestIfNeeded()
                    if !permissions.allGranted { showPermissions = true }
                }
                .sheet(isPresented: $showPermissions) {
                    PermissionsView(state: permissions, onAccept: { showPermissions = false })
                }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1180, height: 780)
    }

    private var mainView: some View {
        MainView(page: $page, seedColor: $seedColor, navNamespace: navNamespace)
    }
}

private struct MainView: View {
    @Binding var page: RobaltPage
    @Binding var seedColor: Int
    let navNamespace: Namespace.ID
    @Environment(\.robaltTheme) private var theme

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 10) {
                    Circle().fill(theme.primary).frame(width: 12, height: 12)
                    Text("Robalt")
                        .font(.robaltTitle(22))
                        .foregroundStyle(theme.onSurface)
                        .tracking(-0.4)
                }
                .padding(.horizontal, 22)
                .padding(.top, 26)

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(RobaltPage.allCases) { item in
                        Button {
                            withAnimation(RobaltTheme.spatialAnimation) { page = item }
                        } label: {
                            HStack(spacing: 12) {
                                Text(item.rawValue)
                                    .font(.robaltLabel(14))
                                Spacer()
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .foregroundStyle(page == item ? theme.onPrimaryContainer : theme.onSurfaceVariant)
                            .background {
                                if page == item {
                                    Capsule()
                                        .fill(theme.primaryContainer)
                                        .matchedGeometryEffect(id: "main-nav", in: navNamespace)
                                }
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .animation(RobaltTheme.spatialAnimation, value: page)

                Spacer()
                StatusChip(text: "v1 · no automation", tone: .neutral)
                    .padding(.horizontal, 22)
                    .padding(.bottom, 24)
            }
            .frame(width: 220)
            .background(theme.surfaceContainerLow)

            VStack(alignment: .leading, spacing: 24) {
                switch page {
                case .instances:
                    InstancesView()
                case .watch:
                    WatchView()
                case .discord:
                    DiscordView()
                case .settings:
                    SettingsView(seedColor: $seedColor)
                }
                Spacer()
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.surface)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
