# Robalt UI overhaul, settings, and monitor plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebuild Robalt's UI in RoALT's visual language and add the approved foundation, resource monitoring, and everyday-convenience features in one build.

**Architecture:** Pure testable state/logic in `RobaltCore` (`Preferences`, `ProcessMetrics`, `LayoutPresets`, `EventHistory`, `ConfigBackup`), consumed by SwiftUI views in `RobaltApp`. One `RobaltAppModel` owns preferences, metrics sampling, and persisted local data.

**Tech Stack:** Swift 6 / macOS 14+, SwiftUI, AppKit, libproc (`proc_pidinfo`), Foundation JSON. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-26-ui-settings-expansion-design.md` and `docs/design.md` (updated to RoALT direction).

## Global Constraints
- Visual direction: RoALT-inspired near-black canvas (`#0D0D10`), hairline dividers, centered island title-bar pill, dense preview cards with inline meters, searchable row-based settings. No pure `#FFFFFF` or `#000000` backgrounds (use `#0D0D10` / `#141418`).
- All commits to `raikaszdr/Robalt`: neutral author `raikaszdr <raikaszdr@users.noreply.github.com>`, run PII guard before pushing; no real names, usernames, home paths, machine names, API keys, webhooks, or Discord IDs.
- No input automation or Roblox network API. Everything local.
- Honor Reduce Motion; plain active-voice sentence-case copy.
- Ad-hoc signing resets TCC grants on rebuild → ship all features in one build.

## Review Focus
1. **Corrupt or missing preferences** → Task 1 test `decodeFallsBackToDefaultsOnCorruptData` asserts safe defaults.
2. **CPU sampling division by zero or dead PID** → Task 2 test `cpuPercentHandlesZeroElapsedAndMultipleCores` and `sampleIgnoresDeadPIDs`.
3. **Layout presets overlap or exceed screen** → Task 2 test `layoutPresetsProduceNonOverlappingFramesWithinScreen`.
4. **Backup restore on damaged config** → Task 4 test `configBackupRestoresLastGoodCopy`.
5. **Batch launch includes MAIN account by accident** → Task 4 test `batchLaunchExcludesMainAccount`.

---

### Task 1: Preferences model and RoALT palette + design doc update

**Files:**
- Create: `Sources/RobaltCore/Preferences/RobaltPreferences.swift`
- Modify: `Sources/RobaltCore/Theme/RobaltPalette.swift`, `Tests/RobaltCoreTests/PaletteTests.swift`, `Tests/RobaltTests/PaletteTests.swift`
- Create: `Tests/RobaltTests/PreferencesTests.swift`
- Modify: `Tests/RobaltTests/main.swift`, `docs/design.md`, `docs/superpowers/specs/2026-12-26-ui-settings-expansion-design.md`, `README.md`

**Interfaces:**
- Produces: `struct RobaltPreferences: Codable, Equatable` with `appearance` (themeMode, themeName, accentSeed, cornerStyle, density, reduceMotion), `previews` (width, fps, cardSize, clickToFocus), `instances` (launchStaggerMs, autoTile, layoutPreset, mainAccountID), `alerts` (postMatches, postLaunches, postQuits, postCrashes), `interface` (compactIsland); `static let `default``, `static func decode(data:) -> RobaltPreferences`, `func encoded() throws -> Data`, `func validated() -> RobaltPreferences`.

- [ ] **Step 1: Write failing tests** in `PreferencesTests.swift`: `defaultPreferencesAreWithinSafeRanges`, `decodeFallsBackToDefaultsOnCorruptData`, `preferencesJSONRoundTrip`, `validatedClampsPreviewWidthFpsAndStagger`, `alertFlagsDefaultToMatchesOnly`. Add `runPreferencesTests()` to `main.swift`. Update `PaletteTests` expectations to RoALT dark tokens first (RED).
- [ ] **Step 2: Run `swift run RobaltTests`** and confirm the new tests FAIL.
- [ ] **Step 3: Implement `RobaltPreferences`** and update `RobaltPalette` to RoALT near-black tokens while keeping dynamic seed recoloring. Update `docs/design.md`, spec, and draft `README.md`.
- [ ] **Step 4: Run `swift run RobaltTests`** and confirm all tests PASS.
- [ ] **Step 5: Commit** with neutral author (PII guard) `add RoALT preferences, palette, design docs, and README`.

### Task 2: Process metrics, layout presets, event history, config backup

**Files:**
- Create: `Sources/RobaltCore/Previews/ProcessMetrics.swift`, `Sources/RobaltCore/Previews/LayoutPresets.swift`, `Sources/RobaltCore/Data/EventHistory.swift`, `Sources/RobaltCore/Data/ConfigBackup.swift`
- Create: `Tests/RobaltTests/OverhaulCoreTests.swift`
- Modify: `Tests/RobaltTests/main.swift`

**Interfaces:**
- Produces: `struct ProcessMetrics: Codable, Equatable { pid, cpuPercent, memoryBytes, uptimeSeconds }`; `final class ProcessMetricsSampler { func sample(pids: [pid_t]) -> [pid_t: ProcessMetrics]; static func cpuPercent(userTicks:systemTicks:elapsedSeconds:cores:) -> Double }`; `enum LayoutPreset: String, Codable, CaseIterable { case twoUp, threeUp, grid, stack, equal }` with `static func frames(for preset: LayoutPreset, instances: Int, screenFrame: NSRect) -> [CGRect]`; `struct RobaltEvent: Codable, Equatable, Identifiable { id, date, kind, instanceName, detail }`; `struct EventHistory { mutating func append(_:), var events: [RobaltEvent], static func load() / func save() }`; `enum ConfigBackup { static func backup(), static func restore() throws }`.

- [ ] **Step 1: Write failing tests** in `OverhaulCoreTests.swift` covering all Review Focus items 2, 3, 4 plus `eventHistoryKeepsNewestFirstAndCapsAt200`. Add `runOverhaulCoreTests()` to `main.swift`.
- [ ] **Step 2: Run `swift run RobaltTests`** and confirm FAIL.
- [ ] **Step 3: Implement** the four core files with the exact signatures above.
- [ ] **Step 4: Run `swift run RobaltTests`** and confirm PASS.
- [ ] **Step 5: Commit** with neutral author (PII guard) `add process metrics, layout presets, event history, and config backup`.

### Task 3: RoALT-style UI shell, Home overview, monitor cards

**Files:**
- Create: `Sources/RobaltApp/Views/IslandBar.swift`, `Sources/RobaltApp/Views/CommandStrip.swift`, `Sources/RobaltApp/Views/Sparkline.swift`
- Modify: `Sources/RobaltApp/RobaltApp.swift`, `Sources/RobaltApp/Views/InstancesView.swift`, `Sources/RobaltApp/Views/PreviewTile.swift`, `Sources/RobaltApp/Theme/Theme.swift`, `Sources/RobaltApp/Theme/ExpressiveComponents.swift`, `Sources/RobaltApp/AppModel.swift`

**Interfaces:**
- Consumes: Task 1 preferences, Task 2 metrics/layout/events/backup, `PreviewStore`, `InstanceManager`.
- Produces: centered `IslandBar` with section icons + running-count chip; `CommandStrip` with capacity readout, Detailed/Compact toggle, batch actions; `PreviewTile` with click-to-focus, right-click actions, CPU/memory meters + `Sparkline`; status line banner; MAIN badge; compact Island mode.

- [ ] **Step 1: Implement the RoALT-style shell and Home views**, wiring `RobaltAppModel` preferences, metrics timer (2 s), `launchAll()`/`stopAll()` with stagger excluding MAIN, `focus(_:)`, `minimize(_:)`, `refreshPreview(_:)`, and event logging.
- [ ] **Step 2: Run `swift build` and `swift run RobaltTests`** and confirm clean build and all tests PASS.
- [ ] **Step 3: Commit** with neutral author (PII guard) `rebuild home UI in RoALT style with monitor cards`.

### Task 4: Searchable settings, quick links, event history UI, shortcuts, diagnostics

**Files:**
- Create: `Sources/RobaltApp/Views/SettingsView.swift` (rewrite), `Sources/RobaltApp/Views/EventHistoryView.swift`, `Sources/RobaltApp/Views/QuickLinksView.swift`, `Sources/RobaltApp/Views/AccountsListView.swift`
- Modify: `Sources/RobaltApp/RobaltApp.swift`, `Sources/RobaltApp/AppModel.swift`

**Interfaces:**
- Consumes: Tasks 1–3.
- Produces: searchable settings with Areas/Goals, theme/accent/corners/density, preview quality, launch stagger, layout preset, alert flags, MAIN picker, backup/restore/Start fresh, diagnostics log viewer; `EventHistoryView`; `QuickLinksView` with saved local place/private-server links; `AccountsListView` with search, favorites, notes; keyboard shortcuts (⌘L, ⌘T, ⌘R, ⌘,).

- [ ] **Step 1: Implement Settings and companion views**, wiring all controls to `RobaltPreferences` persistence and `AppModel` actions.
- [ ] **Step 2: Run `swift build`, `swift run RobaltTests`, `./scripts/bundle-app.sh`** and confirm clean build, all tests PASS, and signed ad-hoc bundle.
- [ ] **Step 3: Add `scripts/check-pii.sh`** scanning staged diff for names, usernames, home paths, machine names, emails, API keys, webhooks, and Discord IDs; wire into commit workflow.
- [ ] **Step 4: Commit and push** with neutral author after PII guard passes.
