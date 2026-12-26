import Foundation

/// A Material 3 Expressive tonal palette generated dynamically from any seed color.
/// Roles use layered dark-ambient surface tones; no pure white or pure black.
public struct RobaltPalette: Sendable {
    public let surface: UInt32
    public let surfaceContainerLow: UInt32
    public let surfaceContainer: UInt32
    public let surfaceContainerHigh: UInt32
    public let surfaceContainerHighest: UInt32
    public let primary: UInt32
    public let onPrimary: UInt32
    public let primaryContainer: UInt32
    public let onPrimaryContainer: UInt32
    public let tertiary: UInt32
    public let tertiaryContainer: UInt32
    public let error: UInt32
    public let isDark: Bool

    public init(seed: UInt32) {
        // Calibrated RoALT-inspired near-black ramp for the default Robalt cobalt seed.
        if seed == 0x4C6FFF {
            surface = 0x0D0D10
            surfaceContainerLow = 0x141418
            surfaceContainer = 0x19191E
            surfaceContainerHigh = 0x222228
            surfaceContainerHighest = 0x2B2B33
            primary = 0xF2F2F4
            onPrimary = 0x0D0D10
            primaryContainer = 0x24242A
            onPrimaryContainer = 0xF2F2F4
            tertiary = 0xB4F000
            tertiaryContainer = 0x1E3A1E
            error = 0xFF8A9B
            isDark = true
            return
        }

        let lab = LabColor(rgb: seed)
        let hueAngle = lab.hue
        let chroma = min(max(lab.chroma, 22), 72)
        let tertiaryHue = (hueAngle + 250).truncatingRemainder(dividingBy: 360)

        surface = LabColor.hex(tone: 14, chroma: 7, hue: hueAngle)
        surfaceContainerLow = LabColor.hex(tone: 18, chroma: 8, hue: hueAngle)
        surfaceContainer = LabColor.hex(tone: 22, chroma: 9, hue: hueAngle)
        surfaceContainerHigh = LabColor.hex(tone: 27, chroma: 10, hue: hueAngle)
        surfaceContainerHighest = LabColor.hex(tone: 32, chroma: 11, hue: hueAngle)

        primary = LabColor.hex(tone: 80, chroma: chroma, hue: hueAngle)
        onPrimary = LabColor.hex(tone: 10, chroma: min(chroma * 0.25, 12), hue: hueAngle)
        primaryContainer = LabColor.hex(tone: 32, chroma: chroma * 0.80, hue: hueAngle)
        onPrimaryContainer = LabColor.hex(tone: 92, chroma: min(chroma * 0.20, 10), hue: hueAngle)
        tertiary = LabColor.hex(tone: 78, chroma: min(max(chroma * 0.85, 25), 60), hue: tertiaryHue)
        tertiaryContainer = LabColor.hex(tone: 26, chroma: min(chroma * 0.60, 40), hue: tertiaryHue)
        error = 0xFF8A9B
        isDark = true
    }
}

/// CIELAB representation used as a lightweight HCT-style tone/hue/chroma generator.
private struct LabColor {
    let l: Double   // tone 0...100
    let a: Double
    let b: Double

    var hue: Double {
        let angle = atan2(b, a) * 180 / .pi
        return angle < 0 ? angle + 360 : angle
    }

    var chroma: Double { hypot(a, b) }

    init(rgb: UInt32) {
        let r = Self.linear(Double((rgb >> 16) & 0xFF) / 255)
        let g = Self.linear(Double((rgb >> 8) & 0xFF) / 255)
        let bl = Self.linear(Double(rgb & 0xFF) / 255)
        let x = (0.4124564 * r + 0.3575761 * g + 0.1804375 * bl) / 0.95047
        let y = (0.2126729 * r + 0.7151522 * g + 0.0721750 * bl) / 1.0
        let z = (0.0193339 * r + 0.1191920 * g + 0.9503041 * bl) / 1.08883
        let fx = Self.f(x), fy = Self.f(y), fz = Self.f(z)
        l = 116 * fy - 16
        a = 500 * (fx - fy)
        b = 200 * (fy - fz)
    }

    private static func f(_ t: Double) -> Double {
        t > 0.008856 ? cbrt(t) : 7.787 * t + 16 / 116
    }

    private static func linear(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private static func gamma(_ c: Double) -> Double {
        c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055
    }

    /// Converts tone/hue/chroma to an in-gamut sRGB hex, reducing chroma until it fits.
    static func hex(tone: Double, chroma: Double, hue: Double) -> UInt32 {
        let rad = hue * .pi / 180
        var c = chroma
        for _ in 0..<24 {
            let a = c * cos(rad)
            let b = c * sin(rad)
            let fy = (tone + 16) / 116
            let y = fy > 6.29 ? pow(fy, 3) : (fy - 16 / 116) / 7.787
            let fx = fy + a / 500
            let fz = fy - b / 200
            let x = fx > 6.29 ? pow(fx, 3) : (fx - 16 / 116) / 7.787
            let z = fz > 6.29 ? pow(fz, 3) : (fz - 16 / 116) / 7.787
            let X = x * 0.95047, Y = y, Z = z * 1.08883
            let r = 3.2404542 * X - 1.5371385 * Y - 0.4985314 * Z
            let g = -0.9692660 * X + 1.8760108 * Y + 0.0415560 * Z
            let bl = 0.0556434 * X - 0.2040259 * Y + 1.0572252 * Z
            if (0...1).contains(r) && (0...1).contains(g) && (0...1).contains(bl) {
                let rr = Int((gamma(r) * 255).rounded())
                let gg = Int((gamma(g) * 255).rounded())
                let bb = Int((gamma(bl) * 255).rounded())
                return UInt32(min(max(rr, 1), 254)) << 16
                     | UInt32(min(max(gg, 1), 254)) << 8
                     | UInt32(min(max(bb, 1), 254))
            }
            c *= 0.9
        }
        let v = UInt32(min(max(Int((tone / 100 * 255).rounded()), 1), 254))
        return v << 16 | v << 8 | v
    }
}

public enum RobaltMotion {
    public static let spatialResponse = 0.42
    public static let spatialDamping = 0.72
    public static let pressScale: CGFloat = 0.95
    public static let pressCornerRadius: CGFloat = 20
    public static let cardCornerRadius: CGFloat = 24
    public static let fadeDuration = 0.18
    public static let staggerInterval = 0.04
    public static let staggerOffset: CGFloat = 16
}
