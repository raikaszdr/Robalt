#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/.build/arm64-apple-macosx/debug/RobaltApp"
APP="$ROOT/dist/Robalt.app"

if [ ! -x "$BIN" ]; then
  echo "bundle-app: missing $BIN — run 'swift build' first" >&2
  exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/Robalt"
cp -R "$ROOT/Sources/RobaltApp/Resources/Fonts" "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleExecutable</key><string>Robalt</string>
    <key>CFBundleIdentifier</key><string>com.robalt.Robalt</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>Robalt</string>
    <key>CFBundleDisplayName</key><string>Robalt</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><false/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

printf 'APPL????' > "$APP/Contents/PkgInfo"

KC="$HOME/Library/Application Support/Robalt/RobaltDev.keychain-db"
IDENTITY="Robalt Development"
if [ -f "$KC" ] && "$ROOT/scripts/make-signing-cert.sh" >/dev/null 2>&1 &&
   security find-identity -v -p codesigning "$KC" 2>/dev/null | grep -q "$IDENTITY"; then
  codesign --force --deep --sign "$IDENTITY" --keychain "$KC" "$APP"
  echo "signed: $IDENTITY (stable TCC grants)"
else
  codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
  echo "signed: ad-hoc (permissions reset on rebuild; run scripts/make-signing-cert.sh)"
fi
echo "bundled: $APP"
