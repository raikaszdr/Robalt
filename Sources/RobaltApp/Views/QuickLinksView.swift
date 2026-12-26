import SwiftUI
import RobaltCore

struct QuickLinksView: View {
    @Environment(RobaltAppModel.self) private var model
    @Environment(\.robaltTheme) private var theme
    @State private var title = ""
    @State private var url = ""
    @State private var selectedInstanceID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Quick launch links").font(.robaltDisplay(26)).foregroundStyle(theme.onSurface)
            Text("Save a place or private-server link on this Mac, then send an account straight in.")
                .font(.robaltBody(13)).foregroundStyle(theme.onSurfaceVariant)

            HStack(spacing: 10) {
                TextField("Name", text: $title).pillInput(.soft)
                TextField("https://… or roblox://…", text: $url).pillInput(.soft)
                Button("Save link") {
                    model.addQuickLink(title: title, url: url)
                    title = ""; url = ""
                }.pillButton(.filled)
            }

            if let error = model.errorMessage {
                Text(error).font(.robaltBody(12)).foregroundStyle(theme.error)
            }

            Picker("Send to", selection: $selectedInstanceID) {
                Text("Choose an account").tag(nil as UUID?)
                ForEach(model.instances) { Text($0.displayName).tag(Optional($0.id)) }
            }
            .pickerStyle(.menu)
            .foregroundStyle(theme.onSurface)

            if model.quickLinks.isEmpty {
                Text("No saved links yet.").font(.robaltBody(13)).foregroundStyle(theme.onSurfaceVariant)
            } else {
                ForEach(model.quickLinks) { link in
                    HStack(spacing: 12) {
                        Image(systemName: link.isFavorite ? "star.fill" : "link")
                            .foregroundStyle(theme.tertiary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(link.title).font(.robaltLabel(13)).foregroundStyle(theme.onSurface)
                            Text(link.url).font(.robaltBody(11)).foregroundStyle(theme.onSurfaceVariant)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button("Open") {
                            guard let id = selectedInstanceID,
                                  let instance = model.instances.first(where: { $0.id == id }) else {
                                model.errorMessage = "Choose an account before opening a link."
                                return
                            }
                            guard let url = URL(string: link.url) else {
                                model.errorMessage = "That link is not valid."
                                return
                            }
                            model.launch(instance)
                            NSWorkspace.shared.open([url], withApplicationAt: instance.appPath,
                                                    configuration: NSWorkspace.OpenConfiguration(),
                                                    completionHandler: nil)
                        }.pillButton(.soft)
                        Button("Remove") { model.removeQuickLink(link) }.pillButton(.soft)
                    }
                    .padding(12)
                    .background(theme.surfaceContainerLow)
                    .clipShape(RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
                        .stroke(theme.border, lineWidth: 1))
                }
            }
            Spacer()
        }
    }
}
