# Robalt — v1 Design Spec

## What Robalt is
A macOS control panel for running several Roblox accounts side by side, watching their screens, and getting pinged on Discord when something appears on screen.

**Explicitly out of scope:** squad / live input mirroring (permanently scrapped). **Phase 2 (implemented):** opt-in macro recorder/player that records keys/clicks on one instance and replays them at the original rhythm on a focused follower window, with loop modes and release-all-keys safety, behind a moderation-risk warning. No background injection.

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

## Visual system — RoALT-inspired native macOS
Structure and visual language follow RoALT: a near-black canvas, a centered island pill in the title bar, a capacity strip, dense preview cards with inline meters, and a searchable row-based Settings page. Subtle spring motion and bold typography carry over from the earlier Material 3 Expressive pass.

### Color & surfaces
- Default seed: **Robalt cobalt `#4C6FFF`** drives dynamic accent recoloring (HCT-style); the default calibrated palette is RoALT-like near-black.
- No pure `#FFFFFF` or `#000000` backgrounds. Depth comes from subtle steps and hairline dividers, no heavy shadows.
- Default dark tokens:
  - `surface` `#0D0D10`
  - `surface-container-low` `#141418`
  - `surface-container` `#19191E`
  - `surface-container-high` `#222228`
  - `surface-container-highest` `#2B2B33`
  - `primary` `#F2F2F4` / `on-primary` `#0D0D10`
  - `primary-container` `#24242A` / `on-primary-container` `#F2F2F4`
  - `tertiary` `#B4F000` / `tertiary-container` `#1E3A1E`
  - `error` `#FF8A9B`

### Typography
- **Plus Jakarta Sans** (Bold / ExtraBold) — oversized, bold, rounded geometric headings.
- **Roboto** (Regular / Medium) — body, labels, and controls.
- Sentence case throughout. No all-caps eyebrow labels, no middle-dot meta strings, no numbered decorative markers. Hierarchy comes from scale, weight, and generous internal padding rather than divider lines.

### Shape
- Full pills (`Capsule`) for buttons, chips, inputs, segmented controls, and the centered island bar.
- 12pt–20pt continuous corner radius for cards and panels (configurable Corners setting: Soft / Default / Round).
- Hairline `#222228` dividers between rows and cards.

### Layout
```
+---------------------------------------------------------------------------+
| ROBALT ▾     [ ▤ | ▶ | ◎ | ◉ | ⚙ | 2/2 running | ● 2 ]     ⟳ ▦ ⚙ − ▢ ×  |
+---------------------------------------------------------------------------+
|  Overview   Previews   Monitor   +                                         |
|  2 accounts playing                                                        |
|  Auto-tile is off. Screen Recording is on.                                 |
|  [ ● Plenty of room | CPU 24% | Memory 2.8 GB | Detailed | Tile | ... ]    |
|  +-------------+  +-------------+  +-------------+  +-------------+        |
|  | [preview]   |  | [preview]   |  | [preview]   |  | + Add acct   |        |
|  | Account A       |  | Alt 02      |  | Example     |  |              |        |
|  | CPU ▬ 24%   |  | CPU ▬ 14%   |  | Stopped     |  |              |        |
|  | [Show][Min] |  | [Show][Min] |  | [Launch]    |  |              |        |
|  +-------------+  +-------------+  +-------------+  +-------------+        |
+---------------------------------------------------------------------------+
```
- **Watch** page: reference image drop zone, target pill, alert frequency segmented pill, "Save match screenshot" toggle, "Test alert", Recent Matches strip.
- **Discord** page: webhook pill input, user ID pill input, RPC status, event toggles, "Send test ping".
- **Settings** page: left search + Areas/Goals + section list; right title and label/description/control rows.
- Compact Island mode collapses the sidebar into a horizontal pill rail.

### Motion (Material 3 Expressive springs)
- **Spatial transitions** (nav pill slide, sheets, expanding cards): SwiftUI `.spring(response: 0.42, dampingFraction: 0.72)` — subtle overshoot-and-settle, ~350–450ms (equivalent to `cubic-bezier(0.38, 1.21, 0.22, 1.0)`).
- **Press feedback:** buttons/chips/cards compress to `scale 0.95` and morph corner radius `24 → 20`, springing back on release.
- **Sliding indicators & lists:** shared-element sliding/stretching pill on nav/tab changes; 16px upward staggered entrances (~40ms stagger) for instance cards and match thumbnails.
- **Color & opacity fades:** 0.18s ease-out (`cubic-bezier(0.31, 0.94, 0.34, 1.0)`), zero bounce.
- Honor `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` (disable springs/staggers when set).

## Copy rules
Plain, active voice, sentence case, user-facing words ("Start farm", "Send test ping", "Found it on Account 2"), never implementation words ("POST webhook", "template match"). Errors say what went wrong and the fix. Empty states invite the next action.
