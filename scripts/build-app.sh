#!/bin/bash
# Build PrismPack.app from the SwiftPM package.
# Usage: scripts/build-app.sh [--install]   (--install copies it to /Applications)
# The bundle is named after CFBundleName; the executable inside is
# CFBundleExecutable (both PrismPack).
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=release
swift build -c "$CONFIG"

APP_NAME=$(/usr/libexec/PlistBuddy -c "Print :CFBundleName" Resources/Info.plist)
EXE_NAME=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" Resources/Info.plist)
# SwiftPM names the binary after the target; the bundle keeps CFBundleExecutable.
BIN=".build/$CONFIG/PrismPack"
APP="build/$APP_NAME.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN" "$APP/Contents/MacOS/$EXE_NAME"
# Drop debug symbols: they hold the build folder path, which must not ship.
strip -S -x "$APP/Contents/MacOS/$EXE_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIconDark.png "$APP/Contents/Resources/AppIconDark.png"
cp Resources/LegacyIcon.png "$APP/Contents/Resources/LegacyIcon.png"
# The terms travel with the app: PrismPack's own, and Sparkle's.
cp LICENSE NOTICE.md "$APP/Contents/Resources/"
cp .build/checkouts/Sparkle/LICENSE "$APP/Contents/Resources/Sparkle-LICENSE.txt"

# SwiftPM records the *deployment target* (15.0) as the linked-SDK version in
# LC_BUILD_VERSION. AppKit uses that field to pick the UI generation, so the
# app would render in pre-Liquid-Glass compatibility mode (old traffic lights,
# rounded-rect buttons, .glass styles silently falling back). Stamp the real
# SDK version so macOS 26+ draws the current design.
SDK_VERSION=$(xcrun --show-sdk-version)
vtool -set-build-version macos 15.0 "$SDK_VERSION" -replace \
      -output "$APP/Contents/MacOS/$EXE_NAME" "$APP/Contents/MacOS/$EXE_NAME"
/usr/libexec/PlistBuddy -c "Add :DTSDKName string macosx$SDK_VERSION" "$APP/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :DTPlatformVersion string $SDK_VERSION" "$APP/Contents/Info.plist" 2>/dev/null || true
# Compile the Icon Composer source. On macOS 26+ the system renders the
# layered Assets.car icon natively with Liquid Glass; a bare .icns is treated
# as a legacy icon and drawn inside a grey squircle frame. actool also emits a
# flattened AppIcon.icns as the fallback for older macOS.
# Full paths: actool runs through a helper that can keep an earlier build's
# working directory, so relative paths may land in another checkout.
xcrun actool "$PWD/Resources/AppIcon.icon" \
    --compile "$PWD/$APP/Contents/Resources" \
    --platform macosx --minimum-deployment-target 15.0 \
    --app-icon AppIcon \
    --output-partial-info-plist "$(mktemp)" \
    --errors --warnings >/dev/null

# Embed Sparkle (the executable links it via @executable_path/../Frameworks).
SPARKLE=$(find .build/artifacts/sparkle -name Sparkle.framework -path "*macos*" | head -1)
[[ -z "$SPARKLE" ]] && SPARKLE=$(find .build/artifacts -name Sparkle.framework | head -1)
cp -R "$SPARKLE" "$APP/Contents/Frameworks/"

# Sign (inside out) with the self-signed "PrismPack Signing" certificate in
# the login keychain. Its designated requirement stays the same from build
# to build, so Full Disk Access survives updates; an ad-hoc signature changes
# every build and macOS drops the grant (31 Oct 2026 test). Without the
# certificate (another Mac, CI) it falls back to ad hoc, with a warning.
# PRISMPACK_SIGN_IDENTITY overrides the name, for example with a Developer ID.
IDENTITY="${PRISMPACK_SIGN_IDENTITY:-PrismPack Signing}"
sign() { codesign --force --sign "$IDENTITY" "$1" 2>/dev/null; }
if sign "$APP/Contents/Frameworks/Sparkle.framework" && sign "$APP"; then
    echo "Signed with \"$IDENTITY\""
else
    echo "warning: \"$IDENTITY\" isn't available; signing ad hoc. Full Disk Access won't survive this build." >&2
    codesign --force --sign - "$APP/Contents/Frameworks/Sparkle.framework"
    codesign --force --sign - "$APP"
fi

echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    rm -rf "/Applications/$APP_NAME.app"
    cp -R "$APP" "/Applications/$APP_NAME.app"
    echo "Installed to /Applications/$APP_NAME.app"
fi
