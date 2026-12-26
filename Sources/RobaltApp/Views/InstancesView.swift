import AppKit
import SwiftUI
import RobaltCore

private struct StaggeredCard<Content: View>: View {
    let index: Int
    @ViewBuilder var content: () -> Content
    @State private var shown = false

    var body: some View {
        content()
            .offset(y: shown ? 0 : RobaltMotion.staggerOffset)
            .opacity(shown ? 1 : 0)
            .onAppear {
                if RobaltTheme.reduceMotion {
                    shown = true
                } else {
                    withAnimation(RobaltTheme.spatialAnimation.delay(Double(index) * RobaltMotion.staggerInterval)) {
                        shown = true
                    }
                }
            }
    }
}

struct InstancesView: View {
    @Environment(RobaltAppModel.self) private var model
    @Environment(\.robaltTheme) private var theme

    @State private var showingNewSheet = false
    @State private var newName = ""

    private let columns = [GridItem(.adaptive(minimum: 340), spacing: 20)]

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            header
            if let errorMessage = model.errorMessage {
                HStack(spacing: 12) {
                    Text(errorMessage)
                        .font(.robaltBody(13))
                        .foregroundStyle(theme.onSurface)
                    Spacer()
                    Button("Dismiss") { model.errorMessage = nil }
                        .pillButton(.soft)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(Capsule().fill(theme.surfaceContainerHigh))
            }

            if model.instances.isEmpty {
                ExpressiveCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("No accounts yet")
                            .font(.robaltTitle(20))
                            .foregroundStyle(theme.onSurface)
                        Text("Add a Roblox account to start launching it alongside your others.")
                            .font(.robaltBody(14))
                            .foregroundStyle(theme.onSurfaceVariant)
                        Button("Add your first account") { showingNewSheet = true }
                            .pillButton(.filled)
                            .padding(.top, 6)
                    }
                    .frame(maxWidth: .infinity, minHeight: 260, alignment: .topLeading)
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 20) {
                        ForEach(Array(model.instances.enumerated()), id: \.element.id) { index, instance in
                            StaggeredCard(index: index) {
                                instanceCard(instance, index: index)
                            }
                        }
                    }
                    .padding(.bottom, 60)
                }
                .animation(RobaltTheme.spatialAnimation, value: model.instances.count)
            }
        }
        .sheet(isPresented: $showingNewSheet) { newInstanceSheet }
        .overlay(alignment: .bottomTrailing) {
            Button {
                showingNewSheet = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(theme.onPrimary)
                    .frame(width: 56, height: 56)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.primary))
            }
            .buttonStyle(.plain)
            .padding(.trailing, 12)
            .padding(.bottom, 8)
            .accessibilityLabel("Add instance")
        }
    }

    private var header: some View {
        HStack(alignment: .lastTextBaseline, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your instances")
                    .font(.robaltDisplay(34))
                    .tracking(-1.1)
                    .foregroundStyle(theme.onSurface)
                Text("Launch, arrange, and keep an eye on every account.")
                    .font(.robaltBody(14))
                    .foregroundStyle(theme.onSurfaceVariant)
            }
            Spacer()
            HStack(spacing: 10) {
                Button("New instance") { showingNewSheet = true }.pillButton(.filled)
                Button("Tile windows") { model.tileWindows() }.pillButton(.soft)
            }
        }
    }

    private func instanceCard(_ instance: RobloxInstance, index: Int) -> some View {
        ExpressiveCard {
            VStack(alignment: .leading, spacing: 16) {
                PreviewTile(instance: instance, image: model.previews.frames[instance.id])

                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(instance.displayName)
                            .font(.robaltTitle(18))
                            .foregroundStyle(theme.onSurface)
                        Text(instance.appPath.deletingLastPathComponent().lastPathComponent)
                            .font(.robaltBody(11))
                            .foregroundStyle(theme.onSurfaceVariant.opacity(0.8))
                    }
                    Spacer()
                    StatusChip(
                        text: instance.state.rawValue.capitalized,
                        tone: instance.state == .running ? .running : (instance.state == .launching ? .alert : .stopped)
                    )
                }

                HStack(spacing: 8) {
                    if instance.state == .running {
                        Button("Quit") { model.quit(instance) }.pillButton(.soft)
                        Button("Focus") {
                            if let pid = instance.pid, let app = NSRunningApplication(processIdentifier: pid) {
                                app.activate()
                            }
                        }.pillButton(.tonal)
                    } else {
                        Button("Launch") { model.launch(instance) }.pillButton(.filled)
                        Button("Remove") { model.remove(instance) }.pillButton(.soft)
                    }
                    Spacer()
                }
            }
        }
    }

    private var newInstanceSheet: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Add an account")
                .font(.robaltDisplay(28))
                .tracking(-0.8)
                .foregroundStyle(theme.onSurface)
            Text("Robalt makes a separate Roblox copy so this account keeps its own login.")
                .font(.robaltBody(14))
                .foregroundStyle(theme.onSurfaceVariant)
            PillInput(title: "Account name", placeholder: "e.g. Example", text: $newName)
            HStack {
                Spacer()
                Button("Cancel") { showingNewSheet = false }.pillButton(.soft)
                Button("Create instance") {
                    model.createInstance(named: newName)
                    if model.errorMessage == nil {
                        newName = ""
                        showingNewSheet = false
                    }
                }.pillButton(.filled)
            }
        }
        .padding(32)
        .frame(width: 440)
        .background(theme.surfaceContainer)
        .environment(\.robaltTheme, theme)
        .preferredColorScheme(.dark)
    }
}
