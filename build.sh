#!/bin/bash
# Build EjectAll.swift into a sticky menu-bar .app bundle and install a
# LaunchAgent so it relaunches at login. Idempotent: re-run to update.
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
APP="$DIR/EjectAll.app"
MACOS="$APP/Contents/MacOS"
LABEL="com.tatsu.ejectall"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

echo "Compiling (universal: arm64 + x86_64)..."
mkdir -p "$MACOS"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
for ARCH in arm64 x86_64; do
    swiftc -O -swift-version 6 -default-isolation MainActor \
        -target "$ARCH-apple-macos12.0" \
        "$DIR/EjectAll.swift" -o "$TMP/EjectAll-$ARCH"
done
lipo -create "$TMP/EjectAll-arm64" "$TMP/EjectAll-x86_64" -output "$MACOS/EjectAll"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Ejector</string>
    <key>CFBundleDisplayName</key><string>Ejector</string>
    <key>CFBundleIdentifier</key><string>$LABEL</string>
    <key>CFBundleExecutable</key><string>EjectAll</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>LSMinimumSystemVersion</key><string>12.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
EOF

# Ad-hoc sign so the binary runs without Gatekeeper friction.
codesign --force --sign - "$APP" 2>/dev/null || true

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>$MACOS/EjectAll</string>
    </array>
    <key>RunAtLoad</key><true/>
    <!-- Relaunch after a crash, but let "Quit Ejector" actually quit (clean exit). -->
    <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
</dict>
</plist>
EOF

echo "Installing LaunchAgent..."
launchctl unload "$PLIST" 2>/dev/null || true
launchctl load "$PLIST"

echo "Done. Menu-bar eject icon is now running and will relaunch at login."
