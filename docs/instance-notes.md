# Instance technique — findings from local RORORO install

Source of truth: `/Applications/RORORO.app`, `~/Applications/RORORO/instances/<UUID>/`, `~/Library/Application Support/RORORO/`.

1. **Per-account app copy:** each instance lives at `instances/<UUID>/<Alias>.app` (a copy of `/Applications/Roblox.app`). Inside some UUID folders there is also a pristine `Roblox.app` used as the copy source.
2. **Identity patch** (`Info.plist` of the copy, e.g. `Example.app`):
   - `CFBundleDisplayName` = `"Roblox · <Alias>"`
   - `CFBundleIdentifier` = `"com.626labs.RORORO.instance.uid<accountUserId>"` — Robalt uses `"com.robalt.instance.<uuid-hex>"` to avoid colliding with RORORO identities.
   - `LSMultipleInstancesProhibited` = `false`
3. **Re-sign:** ad-hoc `codesign --force --deep --sign - --entitlements <plist>` with `com.apple.security.cs.disable-library-validation = true` (RORORO resource `roblox-resign.plist`). Required because copied app's signature breaks after Info.plist edits.
4. **Singleton semaphore:** POSIX name `/RobloxPlayerUniq` (cached in `roblox-compat.cache.json`, fetched from a remote compat feed by RORORO). `sem_unlink("/RobloxPlayerUniq")` immediately before each launch frees the singleton lock. Robalt uses the same default and reads an optional override from `~/Library/Application Support/Robalt/semaphore.txt` if Roblox ever renames it.
5. **Launch:** `NSWorkspace`/`/usr/bin/open -n <app>` spawns a fresh process; Robalt tracks the resulting `RobloxPlayer` pid by matching the patched `CFBundleIdentifier`.
6. Notes from RORORO binary strings: "Each Launch As spawns a fresh Roblox instance via per-launch app copy + sem_unlink"; `LSUIElement = true` on the copy (no dock icon).
