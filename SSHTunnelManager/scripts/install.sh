#!/usr/bin/env bash
#
# Build SSHTunnelManager with Swift Package Manager (Release) and assemble
# a proper SSHTunnelManager.app bundle in ~/Applications. The .app bundle
# is required for macOS Launch-at-Login registration via SMAppService.
#
# Works with just the Xcode Command Line Tools - full Xcode is not required.
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUNDLE_ID="com.sshbot.SSHTunnelManager"
APP_NAME="SSHTunnelManager"
EXECUTABLE="SSHTunnelManager"
VERSION="1.0"
DEST_DIR="$HOME/Applications"
APP_BUNDLE="$DEST_DIR/$APP_NAME.app"

if ! command -v swift >/dev/null 2>&1; then
    echo "error: swift not found. Install Xcode Command Line Tools: xcode-select --install" >&2
    exit 1
fi

cd "$PROJECT_DIR"

echo "==> Building $APP_NAME (release)"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)"
EXEC_SRC="$BIN_PATH/$EXECUTABLE"
if [ ! -x "$EXEC_SRC" ]; then
    echo "error: build did not produce $EXEC_SRC" >&2
    exit 1
fi

if pgrep -x "$EXECUTABLE" >/dev/null 2>&1; then
    echo "==> Quitting running $APP_NAME"
    osascript -e "tell application \"$APP_NAME\" to quit" 2>/dev/null || true
    pkill -x "$EXECUTABLE" 2>/dev/null || true
    sleep 1
fi

if [ -d "$APP_BUNDLE" ]; then
    echo "==> Removing existing $APP_BUNDLE"
    rm -rf "$APP_BUNDLE"
fi

mkdir -p "$DEST_DIR"

echo "==> Assembling $APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$EXEC_SRC" "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE"
chmod +x "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE"

cat > "$APP_BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>$EXECUTABLE</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>SSH Tunnel Manager</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

printf 'APPL????' > "$APP_BUNDLE/Contents/PkgInfo"

echo "==> Signing (ad-hoc)"
codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || {
    echo "warning: codesign failed; the app may still run but Launch-at-Login could fail" >&2
}

echo ""
echo "Installed: $APP_BUNDLE"
echo "Launch it:  open \"$APP_BUNDLE\""
echo "Enable Launch at Login in Preferences > General."
