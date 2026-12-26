# Robalt — UI polish, settings, and monitor design

## Intent
Bring Robalt's manager UI up to the polish of RoALT and RORORO while staying native macOS and Material 3 Expressive. Give the user real control over previews, layout, alerts, and appearance, plus lightweight per-client resource visibility suited to an 8 GB M1 Mac.

## Goals
- **Home command bar:** running/total count, combined CPU/RAM readout, permission chips, card-size control, compact "Island" mode, and batch Launch all / Stop all / Tile windows.
- **Status line:** one RORORO-style banner under the command bar for launch/preview failures and permission fixes, with Dismiss.
- **Live preview cards:** click preview to focus that instance, right-click for Focus / Minimize / Quit / Refresh preview, free card sizing (small / medium / large / custom width), inline CPU + memory sparkline updated every 2 seconds.
- **Monitor:** per-client CPU %, resident memory, uptime, and totals, sampled from `proc_pidinfo` with no external dependencies.
- **Settings:** one searchable page with persisted sections — Appearance (seed presets, custom seed, motion density), Instances (preview width/FPS, card size, staggered launch delay, auto-tile, click-to-focus), Alerts (which Discord events post: matches, launches, quits, crashes), Diagnostics (permission status, request access, view `preview-debug.log`, reset preferences), About.
- Persist all preferences in `UserDefaults` via a Codable `RobaltPreferences` with safe defaults.

## Non-goals
- No input automation or macro recorder in this pass (separate plan pending).
- No encrypted cookie vault, Roblox web API, server browser, or FPS/graphics flag injection.
- No separate floating "island" window — compact mode lives inside the main window.

## Constraints
- macOS 14+, Swift 6, SwiftPM (`RobaltCore` + `RobaltApp`), no new dependencies.
- Material 3 Expressive tokens from `docs/design.md`: dynamic tonal palette from any seed, dark-ambient surfaces (never pure white/black), Capsule controls, 24pt cards, 18pt FAB, Plus Jakarta Sans + Roboto, spring motion, Reduce Motion honored.
- Plain active-voice sentence-case copy; every permission or capture failure names the cause and fix.
- Ad-hoc signing means one rebuild resets macOS TCC grants; bundle this entire pass into one build so the user re-grants once.

## Approaches
- **A — Polish + settings expansion:** command bar, status line, batch actions, searchable persisted Settings, diagnostics.
- **B — RoALT-style Home + Monitor:** click-to-focus and resizable preview cards, per-client CPU/memory sparklines and totals, compact Island mode.
- **C — RORORO-style ops focus:** status line, launch queue with progress, crash recovery, config backup; minimal visual redesign.
- **Chosen: A + B combined.** C's backup/recovery ideas are noted but deferred to keep this pass testable; the status line and batch actions from A cover the user-visible part of C.

## Design
- **`RobaltCore/Preferences/RobaltPreferences.swift`:** Codable struct with `appearance` (seedColor, density, reduceMotionOverride), `previews` (width, fps, cardSize, clickToFocus), `instances` (launchStaggerMs, autoTile), `alerts` (postMatches, postLaunches, postQuits, postCrashes), `interface` (compactIsland). `static let `default``, `static func decode(data:) -> RobaltPreferences`, `func encoded() throws -> Data`, `func validated() -> RobaltPreferences` clamping numeric ranges (preview width 240–960, fps 4–30, launch stagger 0–5000 ms).
- **`RobaltCore/Previews/ProcessMetrics.swift`:** `struct ProcessMetrics: Equatable { let pid: pid_t; let cpuPercent: Double; let memoryBytes: UInt64; let uptimeSeconds: TimeInterval }` and `final class ProcessMetricsSampler` with `func sample(pids: [pid_t]) -> [pid_t: ProcessMetrics]` using `proc_pidinfo` (`PROC_PIDTBSDINFO`, `PROC_PID_TASK_INFO`) and host CPU ticks delta; pure calculation helper `static func cpuPercent(userTicks: UInt64, systemTicks: UInt64, elapsed: TimeInterval, cores: Int) -> Double` for unit tests.
- **Home command bar & status line (`Sources/RobaltApp/Views/CommandBar.swift`):** rendered at the top of `InstancesView`; uses `SlidingNavPill`/`SegmentedPill` and `StatusChip`. Batch actions call new `AppModel.launchAll()` / `stopAll()` respecting `launchStaggerMs`.
- **Preview cards (`PreviewTile.swift`, `InstancesView.swift`):** clickable preview invokes `AppModel.focus(instance:)`; context menu for Focus / Minimize / Quit / Refresh preview; card width bound to `preferences.previews.cardSize`; `Sparkline` view draws the last 30 CPU samples with `theme.tertiary`.
- **Compact Island mode:** toggles the sidebar down to a horizontal pill rail and reduces card padding; state in `RobaltPreferences.interface.compactIsland`.
- **Settings (`SettingsView.swift`):** `Searchable settings` field filters grouped `SettingsRow`s; each control writes through `AppModel.updatePreferences(_:)` so changes apply live and persist. Diagnostics reads `~/Library/Application Support/Robalt/preview-debug.log` in a scrollable card and offers "Request access" + "Reset preferences".
- **AppModel:** owns `var preferences: RobaltPreferences`, applies preview width/fps on next `previews.start`, passes alert event flags to `watcher`/`discord` notifications, and observes metrics sampling on a 2-second timer while instances are running.

## Verification
- Unit tests in `Tests/RobaltTests/PreferencesTests.swift` and `Tests/RobaltTests/ProcessMetricsTests.swift`: defaults, JSON round-trip, clamping out-of-range values, CPU percentage calculation, memory conversion, missing/dead PID handling.
- Build + `swift run RobaltTests` clean; `./scripts/bundle-app.sh` produces ad-hoc `dist/Robalt.app`.
- Manual visual check deferred to the user (avoids unannounced screenshots/focus changes).
