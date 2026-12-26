# Robalt Phase 2 — Macro recorder and player design

## Intent
Let a user record their own keys and clicks while playing one Roblox instance, then replay that sequence at the original rhythm on another instance. This replaces risky live input mirroring with a deliberate, reviewable record → replay workflow.

## Goals
- Record key down/up and left/right mouse down/up with monotonic timestamps and window-relative coordinates.
- Replay at the original rhythm with focus on the chosen follower window, plus loop modes (once, fixed count, infinite).
- Release every pressed key on stop, focus loss, app deactivation, and quit.
- Save/load macros as JSON; show event count and duration in the UI.
- Opt-in with a clear Roblox moderation-risk warning before recording or replaying.

## Non-goals / anti-goals
- No live input mirroring or squad automation.
- No background injection: the follower window must be focused during replay.
- No screenshot-based input finding or third-party macro formats.

## Constraints
- macOS 14+, Swift 6, SwiftPM (`RobaltCore` + `RobaltApp`), no new dependencies.
- Accessibility permission required for CGEventTap listening and CGEventPost; existing `Permissions` API is reused.
- Material 3 Expressive UI tokens and Reduce Motion support; plain user-facing copy.
- Synthetic input may violate Roblox's terms; make the risk explicit and require opt-in.

## Approaches
- **A — Focus + CGEventPost (chosen):** a listen-only `CGEventTap` captures input while the source instance is frontmost; replay raises the target window and posts `CGEvent` keyboard/mouse events through `.cghidEventTap`. Reliable on Roblox's rendered game surface, simple to reason about, and naturally scoped by window focus. Tradeoff: synthetic input carries moderation risk and replay occupies the foreground.
- **B — Accessibility AX injection without focus change (rejected):** previously benchmarked and unreliable against Roblox's rendered game surface; no focus-free path that works.

## Design
- **Core model (`RobaltCore/Macro`):**
  - `enum MacroInputKind: Codable, Equatable` — `.keyDown`, `.keyUp`, `.mouseDown`, `.mouseUp`.
  - `struct MacroEvent: Codable, Equatable` — `kind`, `keyCode: UInt16?`, `flags: UInt64`, `relativePoint: CGPoint?` (points from the source window's top-left), `button: Int?`, `offsetNs: UInt64`.
  - `struct MacroRecording: Codable, Equatable` — `id`, `name`, `sourceWindowSize: CGSize`, `events: [MacroEvent]`, `durationNs: UInt64`, `createdAt: Date`.
  - `enum MacroLoop: Codable, Equatable` — `.once`, `.count(Int)`, `.infinite`.
  - `enum MacroCoordinate` — pure conversion: `relativePoint(for: CGPoint, windowOrigin: CGPoint)` and `screenPoint(for: CGPoint, windowOrigin: CGPoint)`.
  - `enum MacroTimeline` — pure scheduling: `gapsNs(for: [MacroEvent])` and `loops(from: MacroLoop)` expanding to an iteration count.
  - `final class MacroKeyTracker` — tracks currently pressed key codes and produces the exact set of key-up events needed by `releaseAllKeys()`.
  - `struct MacroRecorder` — starts/stops a listen-only `CGEventTap` that filters events while the source PID is frontmost, converts mouse coordinates to window-relative, and timestamps monotonically from start.
  - `actor MacroReplayer` — focuses the target window, walks the timeline with cancellation-aware sleeps, posts keyboard/mouse `CGEvent`s, and calls a injected `postEvent` sink (testable without real input injection) plus the real `CGEventPost` default. `stop()` and focus/deactivation/termination observers invoke `releaseAllKeys()` and cancel the run.

## UI
- New `Macro` page in the existing `MainView` navigation with an opt-in warning card and "I understand the risk" pill toggle.
- Source instance and follower instance pickers, "Record" / "Stop recording" pill, recorded event count and duration, "Save" / "Load" JSON pills, loop selector (Once / 2× / 5× / Infinite), "Replay" / "Stop replay" pill.
- Safety status line showing whether all keys were released after a stop.

## Verification
- Unit tests in `Tests/RobaltTests/MacroTests.swift` for timeline gaps, loop expansion, coordinate conversion, key-tracker release-all behavior, JSON round-trip, replay ordering with injected post sink, and cancellation/focus-loss release-all.
- Manual check with two Roblox instances when available; never inject without the user's approval.
