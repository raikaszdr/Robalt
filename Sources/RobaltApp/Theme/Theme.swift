import AppKit
import CoreText
import SwiftUI
import RobaltCore

struct RobaltTheme: Sendable {
    let palette: RobaltPalette
    let cornerStyle: String

    init(seed: UInt32, cornerStyle: String = "default") {
        palette = RobaltPalette(seed: seed)
        self.cornerStyle = cornerStyle
    }

    var cardRadius: CGFloat {
        switch cornerStyle {
        case "soft": return 8
        case "round": return 18
        default: return 12
        }
    }

    var surface: Color { Color(hex: palette.surface) }
    var surfaceContainerLow: Color { Color(hex: palette.surfaceContainerLow) }
    var surfaceContainer: Color { Color(hex: palette.surfaceContainer) }
    var surfaceContainerHigh: Color { Color(hex: palette.surfaceContainerHigh) }
    var surfaceContainerHighest: Color { Color(hex: palette.surfaceContainerHighest) }
    var primary: Color { Color(hex: palette.primary) }
    var onPrimary: Color { Color(hex: palette.onPrimary) }
    var primaryContainer: Color { Color(hex: palette.primaryContainer) }
    var onPrimaryContainer: Color { Color(hex: palette.onPrimaryContainer) }
    var tertiary: Color { Color(hex: palette.tertiary) }
    var tertiaryContainer: Color { Color(hex: palette.tertiaryContainer) }
    var error: Color { Color(hex: palette.error) }

    var onSurface: Color { Color(hex: 0xF2F2F4) }
    var onSurfaceVariant: Color { Color(hex: 0x8E8E99) }
    var border: Color { Color(hex: 0x26262C) }
    var divider: Color { Color(hex: 0x1E1E24) }
    var good: Color { Color(hex: 0x4ADE80) }

    nonisolated(unsafe) static var preferredReducedMotion: Bool = false

    static var reduceMotion: Bool {
        preferredReducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static var spatialAnimation: Animation {
        reduceMotion ? .linear(duration: 0.01)
                     : .spring(response: RobaltMotion.spatialResponse,
                               dampingFraction: RobaltMotion.spatialDamping)
    }

    static var pressAnimation: Animation {
        reduceMotion ? .linear(duration: 0.01)
                     : .spring(response: 0.28, dampingFraction: 0.72)
    }

    static var fadeAnimation: Animation {
        reduceMotion ? .linear(duration: 0.01) : .easeOut(duration: RobaltMotion.fadeDuration)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

extension Font {
    static func robaltDisplay(_ size: CGFloat = 34) -> Font {
        .custom("Plus Jakarta Sans", size: size, relativeTo: .largeTitle).weight(.bold)
    }

    static func robaltTitle(_ size: CGFloat = 20) -> Font {
        .custom("Plus Jakarta Sans", size: size, relativeTo: .title2).weight(.bold)
    }

    static func robaltBody(_ size: CGFloat = 14) -> Font {
        .custom("Roboto", size: size, relativeTo: .body)
    }

    static func robaltLabel(_ size: CGFloat = 13) -> Font {
        .custom("Roboto", size: size, relativeTo: .subheadline).weight(.medium)
    }
}

enum RobaltFonts {
    static func register() {
        let bundle = Bundle.module
        let names = ["PlusJakartaSans[wght]", "Roboto[wdth,wght]"]
        for name in names {
            guard let url = bundle.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
                    ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
            else { continue }
            var error: Unmanaged<CFError>?
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
        }
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = RobaltTheme(seed: 0x4C6FFF)
}

extension EnvironmentValues {
    var robaltTheme: RobaltTheme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}
