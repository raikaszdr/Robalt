import Foundation
@testable import RobaltCore

func runPreferencesTests() {
    test("defaultPreferencesAreWithinSafeRanges") {
        let p = RobaltPreferences.default
        try expect((240...960).contains(p.previews.width), "default preview width out of range")
        try expect((4...30).contains(p.previews.fps), "default preview fps out of range")
        try expect((0...5000).contains(p.instances.launchStaggerMs), "default stagger out of range")
        try expect(p.appearance.themeMode == "dark", "default theme should be dark")
    }

    test("decodeFallsBackToDefaultsOnCorruptData") {
        let corrupt = Data("not json".utf8)
        try expect(RobaltPreferences.decode(data: corrupt) == .default, "corrupt data should yield defaults")
    }

    test("preferencesJSONRoundTrip") {
        var p = RobaltPreferences.default
        p.appearance.accentSeed = 0xB4F000
        p.previews.fps = 15
        p.alerts.postCrashes = true
        let data = try p.encoded()
        try expect(RobaltPreferences.decode(data: data) == p, "round trip should preserve preferences")
    }

    test("validatedClampsPreviewWidthFpsAndStagger") {
        var p = RobaltPreferences.default
        p.previews.width = 99999
        p.previews.fps = 0
        p.instances.launchStaggerMs = -50
        p.appearance.themeMode = "unknown"
        let v = p.validated()
        try expect(v.previews.width == 960, "width should clamp to 960, got \(v.previews.width)")
        try expect(v.previews.fps == 4, "fps should clamp to 4, got \(v.previews.fps)")
        try expect(v.instances.launchStaggerMs == 0, "stagger should clamp to 0, got \(v.instances.launchStaggerMs)")
        try expect(v.appearance.themeMode == "dark", "unknown theme mode should fall back to dark")
    }

    test("alertFlagsDefaultToMatchesOnly") {
        let a = RobaltPreferences.default.alerts
        try expect(a.postMatches && !a.postLaunches && !a.postQuits && !a.postCrashes,
                   "defaults should post only watch matches")
    }
}
