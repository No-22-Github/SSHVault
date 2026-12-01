#!/bin/bash
# Build SSHVault.app — a proper macOS .app bundle
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
APP_DIR="$PROJECT_DIR/build/SSHVault.app"

echo "==> Building SSHVault release binary..."
cd "$PROJECT_DIR"
swift build -c release

echo "==> Assembling SSHVault.app bundle..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

# Copy binary and stamp current macOS SDK version so macOS 26+ enables native Liquid Glass controls
cp "$PROJECT_DIR/.build/release/SSHVault" "$APP_DIR/Contents/MacOS/SSHVault"
SDK_VERSION=$(xcrun --show-sdk-version 2>/dev/null || true)
if [ -n "$SDK_VERSION" ] && command -v vtool >/dev/null 2>&1; then
    echo "==> Stamping LC_BUILD_VERSION sdk=$SDK_VERSION (minos=13.0)..."
    vtool -set-build-version macos 13.0 "$SDK_VERSION" -replace -output "$APP_DIR/Contents/MacOS/SSHVault" "$APP_DIR/Contents/MacOS/SSHVault"
fi

# Copy Info.plist
cp "$PROJECT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"

echo "==> Generating app icon..."
bash "$SCRIPT_DIR/gen-icon.sh"
cp "$PROJECT_DIR/build/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"

# Auto-detect local code signing identity so macOS TCC permissions persist across rebuilds
SIGN_IDENTITY="${CODESIGN_IDENTITY:-}"
if [ -z "$SIGN_IDENTITY" ]; then
    SIGN_IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/^[[:space:]]*1) \([0-9A-F]\{40\}\).*/\1/p' | head -n 1 || true)
fi

if [ -n "$SIGN_IDENTITY" ]; then
    echo "==> Code signing with identity: $SIGN_IDENTITY"
    codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR"
else
    echo "==> Code signing (ad-hoc, no local certificate found)..."
    codesign --force --deep --sign - "$APP_DIR"
fi

if [ "${1:-}" = "--no-dmg" ]; then
    echo ""
    echo "================================================"
    echo "  SSHVault.app built successfully! (--no-dmg)"
    echo "  App: $APP_DIR"
    echo "  To launch: open $APP_DIR"
    echo "================================================"
    exit 0
fi

# Extract version from Info.plist for DMG filename
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP_DIR/Contents/Info.plist")
DMG_PATH="$PROJECT_DIR/build/SSHVault-v${VERSION}.dmg"
DMG_RW="$PROJECT_DIR/build/SSHVault-rw.dmg"
DMG_MOUNT="/tmp/sshvault-dmg-$$"
echo "==> Creating DMG..."
rm -f "$DMG_PATH" "$DMG_RW"

# Create a writable DMG with unique mount point to avoid collisions
hdiutil create -size 50m -fs HFS+ -volname "SSHVault" "$DMG_RW"
mkdir -p "$DMG_MOUNT"
DEVICE=$(hdiutil attach "$DMG_RW" -mountpoint "$DMG_MOUNT" -nobrowse | head -1 | awk '{print $1}')
cp -R "$APP_DIR" "$DMG_MOUNT/"
ln -s /Applications "$DMG_MOUNT/Applications"

# Style the DMG Finder window with large icons and drag-to-install layout
echo "==> Styling DMG window..."
osascript - "$DMG_MOUNT" <<'APPLESCRIPT' || echo "  (Finder styling skipped — AppleEvent timeout)"
on run argv
    set mountPath to POSIX file (item 1 of argv) as alias
    tell application "Finder"
        tell folder mountPath
            open
            delay 1
            set current view of container window to icon view
            set toolbar visible of container window to false
            set statusbar visible of container window to false
            set bounds of container window to {200, 200, 720, 500}
            set theViewOptions to icon view options of container window
            set arrangement of theViewOptions to not arranged
            set icon size of theViewOptions to 128
            set position of item "SSHVault.app" of container window to {130, 140}
            set position of item "Applications" of container window to {390, 140}
            delay 1
            close
        end tell
    end tell
end run
APPLESCRIPT

# Detach using device path (reliable, avoids name collisions)
sleep 1
sync
hdiutil detach "$DEVICE" -force
rmdir "$DMG_MOUNT" 2>/dev/null || true

# Wait until fully released
for i in $(seq 1 10); do
    hdiutil info 2>/dev/null | grep -q "$DMG_RW" || break
    sleep 1
done

hdiutil convert "$DMG_RW" -format UDZO -o "$DMG_PATH"
rm -f "$DMG_RW"

echo ""
echo "================================================"
echo "  SSHVault.app built successfully!"
echo ""
echo "  App:  $APP_DIR"
echo "  DMG:  $DMG_PATH"
echo ""
echo "  To install, open the DMG and drag to Applications."
echo "  To launch now:  open $APP_DIR"
echo "================================================"
