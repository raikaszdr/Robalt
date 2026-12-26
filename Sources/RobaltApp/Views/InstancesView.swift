import AppKit
import SwiftUI
import RobaltCore

private enum HomeTab: String, CaseIterable, Identifiable {
    case overview, previews, monitor, accounts, history, links
    var id: String { rawValue }
    var label: String {
        switch self {
        case .overview: return "Overview"
        case .previews: return "Previews"
        case .monitor: return "Monitor"
        case .accounts: return "Accounts"
        case .history: return "History"
        case .links: return "Links"
        }
    }
}

struct InstancesView: View {
    @Environment(RobaltAppModel.self) private var model
    @Environment(\.robaltTheme) private var theme
    @State private var tab: HomeTab = .overview
    @State private var showingNewSheet = false
    @State private var newName = ""

    private let columns = [GridItem(.adaptive(minimum: 250), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if model.preferences.interface.compactIsland {
                HStack(spacing: 8) {
                    ForEach(model.instances) { instance in
                        Button {
                            if instance.state == .running { model.focus(instance) }
                        } label: {
                            HStack(spacing: 5) {
                                Circle().fill(instance.state == .running ? theme.good : theme.onSurfaceVariant)
                                    .frame(width: 6, height: 6)
                                Text(instance.displayName).font(.robaltLabel(11))
                            }
                            .padding(.horizontal, 11).padding(.vertical, 5)
                            .foregroundStyle(theme.onSurface)
                            .background(Capsule().fill(theme.surfaceContainerLow))
                            .overlay(Capsule().stroke(theme.border, lineWidth: 1))
                        }.buttonStyle(.plain)
                    }
                    Spacer()
                }
            }
            HStack(spacing: 8) {
                ForEach(HomeTab.allCases) { item in
                    Button {
                        withAnimation(RobaltTheme.spatialAnimation) { tab = item }
                    } label: {
                        Text(item.label).font(.robaltLabel(12))
                            .padding(.horizontal, 13).padding(.vertical, 5)
                            .foregroundStyle(tab == item ? theme.onPrimary : theme.onSurfaceVariant)
                            .background(Capsule().fill(tab == item ? theme.primary : theme.surfaceContainerLow))
                    }.buttonStyle(.plain)
                }
                Spacer()
                Button("New instance") { showingNewSheet = true }.pillButton(.filled)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("\(model.instances.filter { $0.state == .running }.count) accounts playing")
                    .font(.robaltDisplay(30)).tracking(-0.9).foregroundStyle(theme.onSurface)
                Text(subtitle).font(.robaltBody(12)).foregroundStyle(theme.onSurfaceVariant)
            }

            if tab == .overview || tab == .previews {
                CommandStrip()
                previewGrid
            } else if tab == .monitor {
                CommandStrip()
                monitorView
            } else {
                switch tab {
                case .accounts: AccountsListView()
                case .history: EventHistoryView()
                case .links: QuickLinksView()
                default: EmptyView()
                }
            }
        }
        .sheet(isPresented: $showingNewSheet) { newInstanceSheet }
        .overlay(alignment: .bottomTrailing) {
            Button { showingNewSheet = true } label: {
                Image(systemName: "plus").font(.system(size: 20, weight: .bold))
                    .foregroundStyle(theme.onPrimary)
                    .frame(width: 52, height: 52)
                    .background(Capsule().fill(theme.primary))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add instance")
        }
    }

    private var subtitle: String {
        let screen = model.preferences.appearance.themeMode
        let permissions = Permissions.current()
        return "Theme \(screen). Screen Recording \(permissions.screenRecording ? "on" : "off"). Accessibility \(permissions.accessibility ? "on" : "off")."
    }

    private var previewGrid: some View {
        Group {
            if model.instances.isEmpty {
                ExpressiveCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("No accounts yet").font(.robaltTitle(18)).foregroundStyle(theme.onSurface)
                        Text("Add a Roblox account to start launching it alongside your others.")
                            .font(.robaltBody(13)).foregroundStyle(theme.onSurfaceVariant)
                        Button("Add your first account") { showingNewSheet = true }.pillButton(.filled)
                    }
                    .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(model.instances) { instance in
                            PreviewTile(
                                instance: instance,
                                image: model.previews.frames[instance.id],
                                metrics: instance.pid.flatMap { model.metrics[$0] },
                                history: model.cpuHistory[instance.id] ?? [],
                                isMain: model.preferences.instances.mainAccountID == instance.id,
                                isFavorite: model.favoriteIDs.contains(instance.id),
                                compact: model.preferences.appearance.density == "compact"
                                    || model.preferences.interface.compactIsland
                            )
                        }
                    }
                    .padding(.bottom, 60)
                }
            }
        }
    }

    private var monitorView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Account").font(.robaltLabel(11)).foregroundStyle(theme.onSurfaceVariant).frame(width: 160, alignment: .leading)
                Text("CPU").font(.robaltLabel(11)).foregroundStyle(theme.onSurfaceVariant).frame(width: 100, alignment: .leading)
                Text("History").font(.robaltLabel(11)).foregroundStyle(theme.onSurfaceVariant).frame(width: 140, alignment: .leading)
                Text("Memory").font(.robaltLabel(11)).foregroundStyle(theme.onSurfaceVariant).frame(width: 110, alignment: .leading)
                Text("Uptime").font(.robaltLabel(11)).foregroundStyle(theme.onSurfaceVariant)
                Spacer()
            }
            .padding(.horizontal, 14).padding(.vertical, 8)

            ForEach(model.instances) { instance in
                let m = instance.pid.flatMap { model.metrics[$0] }
                HStack(spacing: 12) {
                    Text(instance.displayName).font(.robaltLabel(13)).foregroundStyle(theme.onSurface)
                        .frame(width: 150, alignment: .leading)
                    Text(m.map { String(format: "%.1f%%", $0.cpuPercent) } ?? "—")
                        .font(.robaltLabel(12)).foregroundStyle(theme.onSurfaceVariant)
                        .frame(width: 90, alignment: .leading)
                    Sparkline(values: model.cpuHistory[instance.id] ?? []).frame(width: 130)
                    Text(m.map { String(format: "%.0f MB", Double($0.memoryBytes) / 1_048_576) } ?? "—")
                        .font(.robaltLabel(12)).foregroundStyle(theme.onSurfaceVariant)
                        .frame(width: 100, alignment: .leading)
                    Text(m.map { formatDuration($0.uptimeSeconds) } ?? "—")
                        .font(.robaltLabel(12)).foregroundStyle(theme.onSurfaceVariant)
                    Spacer()
                }
                .padding(.horizontal, 14).padding(.vertical, 11)
                .overlay(alignment: .bottom) { Rectangle().fill(theme.divider).frame(height: 1) }
            }
            Spacer()
        }
        .background(theme.surfaceContainerLow)
        .clipShape(RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
            .stroke(theme.border, lineWidth: 1))
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let mins = Int(seconds) / 60
        return mins == 0 ? "<1m" : "\(mins)m"
    }

    private var newInstanceSheet: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("New account").font(.robaltDisplay(24)).foregroundStyle(theme.onSurface)
            Text("Give this Roblox copy a name you will recognize.")
                .font(.robaltBody(13)).foregroundStyle(theme.onSurfaceVariant)
            PillInput(title: "Account name", placeholder: "e.g. Example", text: $newName)
            HStack {
                Spacer()
                Button("Cancel") { showingNewSheet = false }.pillButton(.soft)
                Button("Create") {
                    model.createInstance(named: newName)
                    if model.errorMessage == nil {
                        newName = ""
                        showingNewSheet = false
                    }
                }.pillButton(.filled)
            }
        }
        .padding(28)
        .frame(width: 440)
        .background(theme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))
        .environment(\.robaltTheme, theme)
        .preferredColorScheme(.dark)
    }
}
