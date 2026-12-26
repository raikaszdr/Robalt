# Robalt — v1 Design Spec

## What Robalt is
A macOS control panel for running several Roblox accounts side by side, watching their screens, and getting pinged on Discord when something appears on screen.

**Explicitly out of scope:** squad / live input mirroring (permanently scrapped). **Phase 2:** live macro recorder/player (record keys/clicks on one instance, replay on another with the target window focused). v1 ships **no input automation** and therefore no moderation-risk surface.

## v1 features
1. **Instances** — create, launch, quit, and remove per-account Roblox app copies (RORORO-style copying + semaphore cleanup, verified against the local RORORO install).
2. **Live previews** — a grid of live window feeds (ScreenCaptureKit), plus one-click side-by-side layout (exits fullscreen first, then tiles equal windows).
3. **Image watcher**
   - User supplies a reference image by pasting, dropping a file, or cropping a saved preview.
   - **Watch target picker:** one chosen instance, or all instances.
   - **Alert frequency:** `Once` (first match per farm session) / `Every appearance` (each not-found → found transition) / `Cooldown` (re-alert after 30s).
   - **Save match screenshot** toggle: saves timestamped PNG to `~/Pictures/Robalt/`, shows a thumbnail in Recent Matches, and attaches the image to the Discord ping.
   - On match: POST to the linked Discord webhook with `<@USER_ID>` so Discord pings the user, naming the instance.
   - "Test alert" button to verify webhook + user ID without a live match.
4. **Discord** — webhook URL, Discord user ID (entered before starting a farm), customizable Discord RPC status, test ping.

## Visual system — Material 3 Expressive on a RoALT backbone
Structure follows RoALT's familiar layout (left navigation + instance cards + compact controls). Look and feel follows Material 3 Expressive: vibrant dynamic tonal palettes, layered surfaces, pill geometry, bold editorial typography, spring physics.

### Color & surfaces
- Default seed: **Robalt cobalt `#4C6FFF`** (vibrant, ambient). Seed is user-changeable in Settings; a tonal palette is generated dynamically from any seed color (HCT-based), so the whole app recolors from one pick.
- No pure `#FFFFFF` or `#000000` anywhere. Depth comes from layered tonal containers, **no drop shadows, no harsh borders**.
- Default dark-ambient tokens (light variant uses the same tonal roles inverted):
  - `surface` `#111325`
  - `surface-container-low` `#181B32`
  - `surface-container` `#1E2240`
  - `surface-container-high` `#262B4F`
  - `surface-container-highest` `#30365E`
  - `primary` `#A8BCFF` / `on-primary` `#0E1633`
  - `primary-container` `#344A9E` / `on-primary-container` `#E4EAFF`
  - `tertiary` `#62E5D2` / `tertiary-container` `#1D4F4B`
  - `error` `#FF8A9B`

### Typography
- **Plus Jakarta Sans** (Bold / ExtraBold) — oversized, bold, rounded geometric headings.
- **Roboto** (Regular / Medium) — body, labels, and controls.
- Sentence case throughout. No all-caps eyebrow labels, no middle-dot meta strings, no numbered decorative markers. Hierarchy comes from scale, weight, and generous internal padding rather than divider lines.

### Shape
- Full pills (`Capsule`) for all buttons, chips, inputs, segmented controls, and active navigation indicators.
- 24pt continuous corner radius for cards, modals, bottom sheets, and drop zones.
- 18pt continuous squircle for the primary FAB (add instance).

### Layout (left-aligned)
```
+-------------------------------------------------------------------+
|  [ Robalt ]                                        [ seed • ][+]  |
+---------------+---------------------------------------------------+
| ( Instances ) |  Your instances                       [ Tile ]    |
|   Watch       |  [ + New instance ]  [ Start farm ]               |
|   Discord     |  +----------------+  +----------------+           |
|   Settings    |  |  [live preview]|  |  [live preview]|           |
|               |  |  Account 1     |  |  Account 2     |           |
|  pill slides  |  |  ( Running )   |  |  ( Stopped )   |           |
|               |  | [Focus][Quit]  |  | [Launch]       |           |
|               |  +----------------+  +----------------+           |
+---------------+---------------------------------------------------+
```
- **Watch** page: reference image drop zone (24pt), target pill (`Account 1` / `Account 2` / `All`), alert frequency segmented pill (`Once` | `Every appearance` | `Cooldown`), "Save match screenshot" toggle pill, "Test alert" pill, Recent Matches thumbnail strip.
- **Discord** page: webhook pill input, user ID pill input, RPC status card, "Send test ping" pill.
- Generous internal padding and gaps; zero divider lines.

### Motion (Material 3 Expressive springs)
- **Spatial transitions** (nav pill slide, sheets, expanding cards): SwiftUI `.spring(response: 0.42, dampingFraction: 0.72)` — subtle overshoot-and-settle, ~350–450ms (equivalent to `cubic-bezier(0.38, 1.21, 0.22, 1.0)`).
- **Press feedback:** buttons/chips/cards compress to `scale 0.95` and morph corner radius `24 → 20`, springing back on release.
- **Sliding indicators & lists:** shared-element sliding/stretching pill on nav/tab changes; 16px upward staggered entrances (~40ms stagger) for instance cards and match thumbnails.
- **Color & opacity fades:** 0.18s ease-out (`cubic-bezier(0.31, 0.94, 0.34, 1.0)`), zero bounce.
- Honor `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` (disable springs/staggers when set).

## Copy rules
Plain, active voice, sentence case, user-facing words ("Start farm", "Send test ping", "Found it on Account 2"), never implementation words ("POST webhook", "template match"). Errors say what went wrong and the fix. Empty states invite the next action.
