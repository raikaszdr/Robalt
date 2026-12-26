import SwiftUI
import RobaltCore

// MARK: - Pill buttons

enum PillStyle {
    case filled
    case tonal
    case soft
}

struct PillButtonStyle: ButtonStyle {
    let style: PillStyle
    @Environment(\.robaltTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let radius: CGFloat = configuration.isPressed ? RobaltMotion.pressCornerRadius : 999
        return configuration.label
            .font(.robaltLabel(14))
            .padding(.horizontal, 20)
            .padding(.vertical, 11)
            .foregroundStyle(foreground)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(background)
                    .animation(RobaltTheme.pressAnimation, value: configuration.isPressed)
            }
            .scaleEffect(configuration.isPressed ? RobaltMotion.pressScale : 1)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(RobaltTheme.pressAnimation, value: configuration.isPressed)
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    private var background: Color {
        switch style {
        case .filled: return theme.primary
        case .tonal: return theme.primaryContainer
        case .soft: return theme.surfaceContainerHigh
        }
    }

    private var foreground: Color {
        switch style {
        case .filled: return theme.onPrimary
        case .tonal: return theme.onPrimaryContainer
        case .soft: return theme.onSurface
        }
    }
}

extension View {
    func pillButton(_ style: PillStyle = .tonal) -> some View {
        buttonStyle(PillButtonStyle(style: style))
    }

    func pillInput(_ style: PillStyle = .soft) -> some View {
        self.textFieldStyle(.plain)
            .font(.robaltBody(13))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(style == .filled ? Color(hex: 0x19191E) : Color(hex: 0x222228)))
    }
}

// MARK: - 24pt expressive cards

struct ExpressiveCard<Content: View>: View {
    var surface: (RobaltTheme) -> Color = { $0.surfaceContainer }
    var interactive: Bool = false
    var onPress: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content

    @Environment(\.robaltTheme) private var theme
    @State private var pressed = false

    var body: some View {
        let radius: CGFloat = pressed ? max(6, theme.cardRadius - 4) : theme.cardRadius
        content()
            .padding(20)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(surface(theme))
                    .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .stroke(theme.border, lineWidth: 1))
                    .animation(RobaltTheme.pressAnimation, value: pressed)
            }
            .scaleEffect(pressed ? RobaltMotion.pressScale : 1)
            .animation(RobaltTheme.pressAnimation, value: pressed)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if interactive { pressed = true } }
                    .onEnded { _ in
                        pressed = false
                        onPress?()
                    }
            )
    }
}

// MARK: - Sliding pill navigation

struct SlidingNavPill<Item: Hashable, Label: View>: View {
    let items: [Item]
    @Binding var selection: Item
    let label: (Item) -> Label
    let namespace: Namespace.ID

    @Environment(\.robaltTheme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.self) { item in
                Button {
                    withAnimation(RobaltTheme.spatialAnimation) { selection = item }
                } label: {
                    label(item)
                        .font(.robaltLabel(14))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .foregroundStyle(selection == item ? theme.onPrimaryContainer : theme.onSurfaceVariant)
                        .background {
                            if selection == item {
                                Capsule()
                                    .fill(theme.primaryContainer)
                                    .matchedGeometryEffect(id: "sliding-pill", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(Capsule().fill(theme.surfaceContainerLow))
        .animation(RobaltTheme.spatialAnimation, value: selection)
    }
}

// MARK: - Segmented pill control

struct SegmentedPill<Item: Hashable, Label: View>: View {
    let items: [Item]
    @Binding var selection: Item
    let label: (Item) -> Label
    let namespace: Namespace.ID

    @Environment(\.robaltTheme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.self) { item in
                Button {
                    withAnimation(RobaltTheme.spatialAnimation) { selection = item }
                } label: {
                    label(item)
                        .font(.robaltLabel(13))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .foregroundStyle(selection == item ? theme.onPrimary : theme.onSurfaceVariant)
                        .background {
                            if selection == item {
                                Capsule()
                                    .fill(theme.primary)
                                    .matchedGeometryEffect(id: "segment-pill", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(Capsule().fill(theme.surfaceContainerHigh))
        .animation(RobaltTheme.spatialAnimation, value: selection)
    }
}

// MARK: - Pill toggle

struct ExpressiveToggle: View {
    let title: String
    let subtitle: String?
    @Binding var isOn: Bool

    @Environment(\.robaltTheme) private var theme

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.robaltLabel(14)).foregroundStyle(theme.onSurface)
                if let subtitle {
                    Text(subtitle).font(.robaltBody(12)).foregroundStyle(theme.onSurfaceVariant)
                }
            }
            Spacer()
            Button {
                withAnimation(RobaltTheme.spatialAnimation) { isOn.toggle() }
            } label: {
                Capsule()
                    .fill(isOn ? theme.primary : theme.surfaceContainerHighest)
                    .frame(width: 52, height: 30)
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        Circle()
                            .fill(isOn ? theme.onPrimary : theme.onSurfaceVariant)
                            .frame(width: 22, height: 22)
                            .padding(.horizontal, 4)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(isOn ? "On" : "Off")
        }
    }
}

// MARK: - Status chip & pill input

struct StatusChip: View {
    let text: String
    let tone: StatusTone
    @Environment(\.robaltTheme) private var theme

    enum StatusTone { case running, stopped, alert, neutral }

    var body: some View {
        Text(text)
            .font(.robaltLabel(12))
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .foregroundStyle(foreground)
            .background(Capsule().fill(background))
    }

    private var background: Color {
        switch tone {
        case .running: return theme.tertiaryContainer
        case .stopped: return theme.surfaceContainerHighest
        case .alert: return theme.primaryContainer
        case .neutral: return theme.surfaceContainerHigh
        }
    }

    private var foreground: Color {
        switch tone {
        case .running: return theme.tertiary
        case .stopped: return theme.onSurfaceVariant
        case .alert: return theme.onPrimaryContainer
        case .neutral: return theme.onSurface
        }
    }
}

struct PillInput: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false

    @Environment(\.robaltTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.robaltLabel(13)).foregroundStyle(theme.onSurfaceVariant)
            Group {
                if isSecure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .textFieldStyle(.plain)
            .font(.robaltBody(14))
            .foregroundStyle(theme.onSurface)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Capsule().fill(theme.surfaceContainerHigh))
        }
    }
}
