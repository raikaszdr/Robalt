import Foundation
@testable import RobaltCore

func runPaletteTests() {
    test("defaultSeedProducesSpecTokens") {
        let p = RobaltPalette(seed: 0x4C6FFF)
        try expect(p.surface == 0x0D0D10, "surface was \(String(p.surface, radix: 16))")
        try expect(p.surfaceContainerLow == 0x141418, "surfaceContainerLow")
        try expect(p.surfaceContainer == 0x19191E, "surfaceContainer")
        try expect(p.surfaceContainerHigh == 0x222228, "surfaceContainerHigh")
        try expect(p.surfaceContainerHighest == 0x2B2B33, "surfaceContainerHighest")
        try expect(p.primary == 0xF2F2F4, "primary")
        try expect(p.onPrimary == 0x0D0D10, "onPrimary")
        try expect(p.primaryContainer == 0x24242A, "primaryContainer")
        try expect(p.onPrimaryContainer == 0xF2F2F4, "onPrimaryContainer")
        try expect(p.tertiary == 0xB4F000, "tertiary")
        try expect(p.tertiaryContainer == 0x1E3A1E, "tertiaryContainer")
        try expect(p.error == 0xFF8A9B, "error")
    }

    test("changingSeedRecolorsAccentsWithoutPureWhiteOrBlackSurfaces") {
        let cobalt = RobaltPalette(seed: 0x4C6FFF)
        let coral = RobaltPalette(seed: 0xFF6A4C)
        try expect(cobalt.primary != coral.primary, "primary should change with seed")
        try expect(cobalt.primaryContainer != coral.primaryContainer, "primaryContainer should change with seed")

        for p in [cobalt, coral] {
            let surfaces = [
                p.surface, p.surfaceContainerLow, p.surfaceContainer,
                p.surfaceContainerHigh, p.surfaceContainerHighest,
            ]
            for token in surfaces {
                try expect(token != 0xFFFFFF, "surface must not be pure white")
                try expect(token != 0x000000, "surface must not be pure black")
            }
        }
    }

    test("primaryContrastAgainstOnPrimaryAtLeast4Point5") {
        let p = RobaltPalette(seed: 0x4C6FFF)
        try expect(contrastRatio(p.primary, p.onPrimary) >= 4.5, "contrast was \(contrastRatio(p.primary, p.onPrimary))")
    }
}

private func contrastRatio(_ a: UInt32, _ b: UInt32) -> Double {
    func luminance(_ hex: UInt32) -> Double {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let bl = Double(hex & 0xFF) / 255
        func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(bl)
    }
    let l1 = luminance(a), l2 = luminance(b)
    return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
}
