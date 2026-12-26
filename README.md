# Robalt

A native macOS manager for running several Roblox accounts side by side. Local-only: no account vault and no cloud service. Input replay is opt-in only.

> "Roblox" is a trademark of Roblox Corporation. Robalt is not affiliated with, endorsed by, or sponsored by Roblox Corporation.

## What it does

- **Multiple instances** — creates per-account copies of the official Roblox app so each account runs in its own window.
- **Live previews** — ScreenCaptureKit feeds for every running instance, with click-to-focus, Show / Minimize / Quit, and right-click tools.
- **RoALT-style home** — centered island title-bar pill, capacity strip, Detailed/Compact density, layout presets, and batch Launch all / Stop all with staggered starts.
- **Monitor** — per-client CPU %, memory, and uptime sampled every 2 seconds, plus inline meters and a total budget hint.
- **Image watcher** — supply a reference screenshot, choose one instance or all, pick an alert frequency, and optionally save a screenshot on match.
- **Discord** — webhook pings that mention your Discord user ID on a visual match, customizable rich presence, and selectable alert events.
- **Settings** — searchable Appearance, Instances, Alerts, Diagnostics, and About sections; accent themes, corner styles, preview quality, launch stagger, MAIN account protection, quick launch links, event history, keyboard shortcuts, and config backup/restore.

- **Macro recorder (opt-in)** — record your own keys and clicks on one account with timestamps and window-relative coordinates, then replay at the original rhythm on a focused follower window with loop modes and release-all-keys safety. Off until you accept the Roblox moderation-risk warning.

No squad automation or live input mirroring is included.

## Requirements

- macOS 14 or later (Apple Silicon tested)
- Accessibility permission for window arrangement and control
- Screen Recording permission for live previews and the image watcher

On first launch, Robalt requests both permissions and opens System Settings if they are off. Because the app is ad-hoc signed for local builds, a new build may require granting them again.

## Build

```bash
swift build
swift run RobaltTests
./scripts/bundle-app.sh
open dist/Robalt.app
```

`scripts/bundle-app.sh` creates `dist/Robalt.app` with fonts bundled and ad-hoc signed.

## Data on your Mac

Everything stays local under `~/Library/Application Support/Robalt/` (instances, settings, backups, diagnostics) and `~/Pictures/Robalt/` (saved match screenshots). Webhooks and user IDs are stored in local preferences and only sent to the Discord webhook you enter.

## Shortcuts

| Shortcut | Action |
|---|---|
| `⌘L` | Launch all accounts |
| `⌘T` | Tile windows |
| `⌘R` | Refresh previews |
| `⌘,` | Open settings |

## Design and roadmap

- Visual direction and feature spec: `docs/design.md`
- Implementation plans and specs: `docs/superpowers/`
