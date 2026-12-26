import SwiftUI
import RobaltCore

struct EventHistoryView: View {
    @Environment(RobaltAppModel.self) private var model
    @Environment(\.robaltTheme) private var theme
    @State private var filter = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Event history").font(.robaltDisplay(26)).foregroundStyle(theme.onSurface)
                Spacer()
                TextField("Filter…", text: $filter)
                    .textFieldStyle(.plain)
                    .font(.robaltBody(13))
                    .foregroundStyle(theme.onSurface)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Capsule().fill(theme.surfaceContainerLow))
                    .frame(width: 220)
                Button("Clear") {
                    model.events = []
                    EventHistory(events: []).save()
                }.pillButton(.soft)
            }
            let visible = model.events.filter { filter.isEmpty || $0.detail.localizedCaseInsensitiveContains(filter) || $0.instanceName.localizedCaseInsensitiveContains(filter) || $0.kind.localizedCaseInsensitiveContains(filter) }
            if visible.isEmpty {
                Text("No events yet. Launch an account to start the timeline.")
                    .font(.robaltBody(13)).foregroundStyle(theme.onSurfaceVariant)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(visible) { event in
                            HStack(spacing: 12) {
                                Text(event.kind.capitalized)
                                    .font(.robaltLabel(10)).foregroundStyle(theme.tertiary)
                                    .frame(width: 62, alignment: .leading)
                                Text(event.instanceName).font(.robaltLabel(13)).foregroundStyle(theme.onSurface)
                                Text(event.detail).font(.robaltBody(12)).foregroundStyle(theme.onSurfaceVariant)
                                    .lineLimit(1)
                                Spacer()
                                Text(event.date, style: .time).font(.robaltLabel(11))
                                    .foregroundStyle(theme.onSurfaceVariant)
                            }
                            .padding(.vertical, 10)
                            .overlay(alignment: .bottom) { Rectangle().fill(theme.divider).frame(height: 1) }
                        }
                    }
                }
            }
        }
    }
}
