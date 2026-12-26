# Macro Recorder Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build Robalt's opt-in macro recorder and rhythm-preserving replayer with loop modes and guaranteed key release.

**Architecture:** Pure, testable timing/coordinate/key-state logic in `RobaltCore/Macro`, backed by a listen-only `CGEventTap` recorder and a focus-taking `CGEventPost` replayer whose event sink is injectable for tests. A SwiftUI `MacroView` wires it into the existing `MainView` navigation.

**Tech Stack:** Swift 6 / macOS 14+, CoreGraphics (CGEvent), ApplicationServices (AX), SwiftUI, Foundation JSON. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-26-macro-recorder-design.md`

## Global Constraints
- Project name: **Robalt**. No squad/live input mirroring, no background injection.
- Follower window must be focused during replay; every pressed key released on stop, focus loss, deactivation, and quit.
- Opt-in with an explicit Roblox moderation-risk warning before recording or replaying.
- Material 3 Expressive tokens (`Capsule` buttons, 24pt cards, Reduce Motion guard), plain active-voice sentence-case copy.
- macOS 14.0 deployment target; tests via `swift run RobaltTests` (executable harness).

## Review Focus
1. **Replay interrupted mid-keydown** → Task 2 test `releaseAllKeysPostsKeyUpForEveryPressedKey` asserts the tracker emits key-ups for all held keys, including modifiers.
2. **Focus loss or app deactivation during replay** → Task 2 test `focusLossCancelsReplayAndReleasesKeys` asserts cancellation and key release on the observer path.
3. **Mouse coordinates when source and follower window sizes differ** → Task 1 test `screenPointOffsetsRelativePointByTargetWindowOrigin` and Task 2 test `replayMapsRelativePointIntoTargetWindow` assert correct translation.
4. **Malformed or empty macro JSON on load** → Task 1 test `decodeRejectsEmptyEventsAndUnknownSchema` asserts `MacroRecording.decode(data:)` returns a user-facing error.
5. **Loop mode infinite or zero/negative count** → Task 1 test `loopsFromMacroLoopRejectsNonPositiveCounts` asserts `.count(0)` throws and `.infinite` returns `nil` (unbounded until stopped).

---

### Task 1: Macro model, timeline, coordinates, key tracker, persistence

**Files:**
- Create: `Sources/RobaltCore/Macro/MacroModel.swift`
- Create: `Sources/RobaltCore/Macro/MacroLogic.swift`
- Create: `Tests/RobaltTests/MacroModelTests.swift`
- Modify: `Tests/RobaltTests/main.swift`

**Interfaces:**
- Consumes: Foundation, CoreGraphics.
- Produces:
  - `enum MacroInputKind: String, Codable, Equatable { case keyDown, keyUp, mouseDown, mouseUp }`
  - `struct MacroEvent: Codable, Equatable { var kind: MacroInputKind; var keyCode: UInt16?; var flags: UInt64; var relativePoint: CGPoint?; var button: Int?; var offsetNs: UInt64 }`
  - `struct MacroRecording: Codable, Equatable { var id: UUID; var name: String; var sourceWindowSize: CGSize; var events: [MacroEvent]; var durationNs: UInt64; var createdAt: Date }` with `static func decode(data: Data) throws -> MacroRecording`, `func encoded() throws -> Data`, `static func validate(_ recording: MacroRecording) throws`
  - `enum MacroLoop: Codable, Equatable { case once, count(Int), infinite }`
  - `enum MacroCoordinate { static func relativePoint(for screenPoint: CGPoint, windowOrigin: CGPoint) -> CGPoint; static func screenPoint(for relativePoint: CGPoint, windowOrigin: CGPoint) -> CGPoint }`
  - `enum MacroTimeline { static func gapsNs(for events: [MacroEvent]) -> [UInt64]; static func loops(from loop: MacroLoop) throws -> Int? }`
  - `final class MacroKeyTracker` with `func record(keyCode: UInt16, isDown: Bool)`, `var pressedKeyCodes: Set<UInt16> { get }`, `func releaseAllEvents(offsetNs: UInt64) -> [MacroEvent]`, `func reset()`
  - `enum MacroError: Error, LocalizedError`

- [ ] **Step 1: Write failing tests** in `Tests/RobaltTests/MacroModelTests.swift` covering: `gapsNsForEventsPreservesOriginalRhythm`; `loopsFromMacroLoopRejectsNonPositiveCounts`; `screenPointOffsetsRelativePointByTargetWindowOrigin`; `relativePointSubtractsWindowOrigin`; `keyTrackerReleaseAllPostsKeyUpForEveryPressedKey`; `decodeRejectsEmptyEventsAndUnknownSchema`; `recordingJSONRoundTrip`; add `runMacroModelTests()` to `Tests/RobaltTests/main.swift`.
- [ ] **Step 2: Run `swift run RobaltTests`** and confirm the new tests FAIL.
- [ ] **Step 3: Implement `MacroModel.swift` and `MacroLogic.swift`** with the exact signatures above; `gapsNs` returns deltas between consecutive `offsetNs` values (first gap is the first event's offset), `validate` requires non-empty events and non-negative window size, `releaseAllEvents` emits `.keyUp` with flags 0 in ascending keyCode order and clears the tracker.
- [ ] **Step 4: Run `swift run RobaltTests`** and confirm all tests PASS.
- [ ] **Step 5: Commit** `git commit -m "add macro model, timeline, coordinates, and key tracker"`.

### Task 2: CGEventTap recorder and focus-taking CGEventPost replayer

**Files:**
- Create: `Sources/RobaltCore/Macro/MacroRecorder.swift`
- Create: `Sources/RobaltCore/Macro/MacroReplayer.swift`
- Create: `Tests/RobaltTests/MacroReplayTests.swift`
- Modify: `Tests/RobaltTests/main.swift`

**Interfaces:**
- Consumes: `MacroRecording`, `MacroEvent`, `MacroLoop`, `MacroCoordinate`, `MacroTimeline`, `MacroKeyTracker` (Task 1).
- Produces:
  - `final class MacroRecorder` with `init(sourcePID: pid_t, windowOrigin: @escaping () -> CGPoint?)`, `func start(onFinish: @escaping (Result<MacroRecording, Error>) -> Void) throws`, `func stop()`, `var isRecording: Bool { get }`. Listen-only `CGEventTap` (`.session`), records only while the source PID is frontmost, converts mouse locations via `windowOrigin()`, timestamps via `ProcessInfo.processInfo.systemUptime`.
  - `actor MacroReplayer` with `init(targetPID: pid_t, windowOrigin: @escaping () -> CGPoint?, postEvent: @escaping (MacroEvent, CGPoint) -> Void = MacroReplayer.cgPost)`, `func replay(_ recording: MacroRecording, loop: MacroLoop, onEvent: ((MacroEvent) -> Void)? = nil) async throws`, `func stop()`, `var isReplaying: Bool { get }`, `static func cgPost(_ event: MacroEvent, _ point: CGPoint)`. Observes `NSApplication.didResignActiveNotification` and calls `stop()`.

- [ ] **Step 1: Write failing tests** in `Tests/RobaltTests/MacroReplayTests.swift` covering: `replayPostsEventsInOriginalOrderWithMappedCoordinates`; `replayMapsRelativePointIntoTargetWindow`; `replayHonorsLoopCount`; `stopCancelsInfiniteLoopAndReleasesKeys`; `focusLossCancelsReplayAndReleasesKeys`; `cgPostMapsMacroKindToCGEventTypes`. Use a small injected `postEvent` sink and a tiny test recording with `offsetNs` of 0 and 1000 so the suite runs fast.
- [ ] **Step 2: Run `swift run RobaltTests`** and confirm the new tests FAIL.
- [ ] **Step 3: Implement `MacroRecorder.swift` and `MacroReplayer.swift`.** `MacroReplayer` raises the target app via `NSRunningApplication(processIdentifier:)?.activate(options: [.activateAllWindows])` before the first event, walks `MacroTimeline.gapsNs` with cancellation-aware `Task.sleep`, tracks key state in `MacroKeyTracker`, and on `stop()` / focus loss emits `releaseAllEvents` through the sink with the target's current window origin. `stop()` is idempotent.
- [ ] **Step 4: Run `swift run RobaltTests`** and confirm all tests PASS.
- [ ] **Step 5: Commit** `git commit -m "add macro recorder and focus-taking replayer"`.

### Task 3: Macro UI page and app wiring

**Files:**
- Create: `Sources/RobaltApp/Views/MacroView.swift`
- Modify: `Sources/RobaltApp/RobaltApp.swift` (`RobaltPage` cases, `MainView` switch, `StatusChip` copy)
- Modify: `Sources/RobaltApp/AppModel.swift` (macro state, recorder/replayer ownership, save/load)

**Interfaces:**
- Consumes: `MacroRecording`, `MacroLoop`, `MacroRecorder`, `MacroReplayer`, `RobaltAppModel.instances`, `Permissions` (all above).
- Produces: `Macro` navigation page with source/follower instance pickers, Record/Stop, Replay/Stop, loop selector (Once / 2× / 5× / Infinite), Save/Load JSON, event count + duration, safety status line, and a moderation-risk opt-in toggle persisted in `UserDefaults`.

- [ ] **Step 1: Build `MacroView`** and wire it into `RobaltApp.swift` and `AppModel.swift`, using `ExpressiveCard`, `PillButton`, `StatusChip`, and `theme` tokens. Require the opt-in toggle and Accessibility permission before Record or Replay; call `microphone`/screen permissions never. On `applicationWillTerminate` and `didResignActiveNotification`, stop replay so keys lift.
- [ ] **Step 2: Run `swift build` and `swift run RobaltTests`** and confirm clean build and all tests PASS.
- [ ] **Step 3: Run `./scripts/bundle-app.sh`** and confirm `dist/Robalt.app` is signed with the stable identity.
- [ ] **Step 4: Commit** `git commit -m "add macro UI page and app wiring"`.
