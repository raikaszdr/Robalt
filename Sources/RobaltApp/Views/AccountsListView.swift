import SwiftUI
import RobaltCore

struct AccountsListView: View {
    @Environment(RobaltAppModel.self) private var model
    @Environment(\.robaltTheme) private var theme
    @State private var search = ""
    @State private var favoritesOnly = false
    @State private var expandedID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text("Accounts").font(.robaltDisplay(26)).foregroundStyle(theme.onSurface)
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(theme.onSurfaceVariant)
                    TextField("Search accounts…", text: $search).pillInput(.soft).frame(width: 240)
                }
                Button(favoritesOnly ? "Favorites on" : "Favorites") {
                    favoritesOnly.toggle()
                }.pillButton(favoritesOnly ? .filled : .soft)
            }

            let filtered = model.instances.filter { instance in
                (!favoritesOnly || model.favoriteIDs.contains(instance.id)) &&
                (search.isEmpty || instance.displayName.localizedCaseInsensitiveContains(search))
            }

            if filtered.isEmpty {
                Text("No accounts match. Add one or clear the filter.")
                    .font(.robaltBody(13)).foregroundStyle(theme.onSurfaceVariant)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(filtered) { instance in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 10) {
                                    Button {
                                        model.toggleFavorite(instance.id)
                                    } label: {
                                        Image(systemName: model.favoriteIDs.contains(instance.id) ? "star.fill" : "star")
                                            .foregroundStyle(model.favoriteIDs.contains(instance.id) ? theme.tertiary : theme.onSurfaceVariant)
                                    }.buttonStyle(.plain)
                                    Text(instance.displayName).font(.robaltLabel(14)).foregroundStyle(theme.onSurface)
                                    if model.preferences.instances.mainAccountID == instance.id {
                                        Text("MAIN").font(.robaltLabel(9)).foregroundStyle(theme.onPrimary)
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Capsule().fill(theme.primary))
                                    }
                                    StatusChip(text: instance.state == .running ? "Running" : "Stopped",
                                               tone: instance.state == .running ? .running : .neutral)
                                    Spacer()
                                    Button(instance.state == .running ? "Quit" : "Launch") {
                                        if instance.state == .running { model.quit(instance) } else { model.launch(instance) }
                                    }.pillButton(instance.state == .running ? .soft : .filled)
                                    Button(expandedID == instance.id ? "Hide note" : "Note") {
                                        expandedID = expandedID == instance.id ? nil : instance.id
                                    }.pillButton(.soft)
                                    Button("MAIN") {
                                        var p = model.preferences
                                        p.instances.mainAccountID = instance.id
                                        model.updatePreferences(p)
                                    }.pillButton(.soft)
                                }
                                if expandedID == instance.id {
                                    TextField("Private note for this account", text: Binding(
                                        get: { model.notes[instance.id] ?? "" },
                                        set: { model.setNote($0, for: instance.id) }
                                    ))
                                    .pillInput(.soft)
                                }
                            }
                            .padding(.vertical, 12)
                            .overlay(alignment: .bottom) { Rectangle().fill(theme.divider).frame(height: 1) }
                        }
                    }
                }
            }
        }
    }
}
