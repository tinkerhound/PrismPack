#!/bin/bash
# Build PrismPack.app from the SwiftPM package.
# Usage: scripts/build-app.sh [--install]   (--install copies it to /Applications)
# The bundle is named after CFBundleName; the executable inside is
# CFBundleExecutable (both PrismPack).
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=release
MIN_MACOS=$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" Resources/Info.plist)

# Betas are universal (Apple silicon and Intel). Releases are Apple silicon
# only, which about halves the app. PRISMPACK_ARCHS=arm64|universal overrides.
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
if [[ "$VERSION" == *-* ]]; then ARCHS=universal; else ARCHS=arm64; fi
ARCHS="${PRISMPACK_ARCHS:-$ARCHS}"
[[ "$ARCHS" == arm64 || "$ARCHS" == universal ]] || { echo "PRISMPACK_ARCHS must be arm64 or universal." >&2; exit 1; }

# Each half is built in its own folder, at the same time, and joined further down.
ARM=(-c "$CONFIG" --triple "arm64-apple-macosx$MIN_MACOS")
INTEL=(-c "$CONFIG" --triple "x86_64-apple-macosx$MIN_MACOS" --scratch-path .build/intel)
swift build "${ARM[@]}" &
ARM_JOB=$!
INTEL_JOB=""
if [[ "$ARCHS" == universal ]]; then swift build "${INTEL[@]}" & INTEL_JOB=$!; fi
FAILED=""
wait "$ARM_JOB" || FAILED="Apple silicon"
[[ -z "$INTEL_JOB" ]] || wait "$INTEL_JOB" || FAILED="${FAILED:+$FAILED and }Intel"
[[ -z "$FAILED" ]] || { echo "The $FAILED build failed." >&2; exit 1; }

APP_NAME=$(/usr/libexec/PlistBuddy -c "Print :CFBundleName" Resources/Info.plist)
EXE_NAME=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" Resources/Info.plist)
# SwiftPM names the binary after the target; the bundle keeps CFBundleExecutable.
ARM_BIN="$(swift build "${ARM[@]}" --show-bin-path)/PrismPack"
HALF_BINS=("arm64:$ARM_BIN")
if [[ "$ARCHS" == universal ]]; then
    HALF_BINS+=("x86_64:$(swift build "${INTEL[@]}" --show-bin-path)/PrismPack")
fi
APP="build/$APP_NAME.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIconDark.png "$APP/Contents/Resources/AppIconDark.png"
cp Resources/LegacyIcon.png "$APP/Contents/Resources/LegacyIcon.png"
# The terms travel with the app: PrismPack's own, and Sparkle's.
cp LICENSE NOTICE.md "$APP/Contents/Resources/"
cp .build/checkouts/Sparkle/LICENSE "$APP/Contents/Resources/Sparkle-LICENSE.txt"

# SwiftPM records the *deployment target* as the linked-SDK version in
# LC_BUILD_VERSION. AppKit uses that field to pick the UI generation, so the
# app would render in pre-Liquid-Glass compatibility mode (old traffic lights,
# rounded-rect buttons, .glass styles silently falling back). Stamp the real
# SDK version so macOS 26+ draws the current design.
SDK_VERSION=$(xcrun --show-sdk-version)
HALVES=$(mktemp -d)
trap 'rm -rf "$HALVES"' EXIT
for half in "${HALF_BINS[@]}"; do
    out="$HALVES/${half%%:*}"
    cp "${half#*:}" "$out"
    # Drop debug symbols: they hold the build folder path, which must not ship.
    strip -S -x "$out"
    vtool -set-build-version macos "$MIN_MACOS" "$SDK_VERSION" -replace -output "$out" "$out"
done
lipo -create "$HALVES"/* -output "$APP/Contents/MacOS/$EXE_NAME"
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
    --platform macosx --minimum-deployment-target "$MIN_MACOS" \
    --app-icon AppIcon \
    --output-partial-info-plist "$(mktemp)" \
    --errors --warnings >/dev/null

# Embed Sparkle (the executable links it via @executable_path/../Frameworks).
SPARKLE=$(find .build/artifacts/sparkle -name Sparkle.framework -path "*macos*" | head -1)
[[ -z "$SPARKLE" ]] && SPARKLE=$(find .build/artifacts -name Sparkle.framework | head -1)
if [[ "$ARCHS" == universal ]]; then
    cp -R "$SPARKLE" "$APP/Contents/Frameworks/"
else
    ditto --arch arm64 "$SPARKLE" "$APP/Contents/Frameworks/Sparkle.framework"
fi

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

# Never hand over half an app, or more than was asked for.
if [[ "$ARCHS" == universal ]]; then WANT="arm64 x86_64"; else WANT="arm64"; fi
for binary in "$APP/Contents/MacOS/$EXE_NAME" "$APP/Contents/Frameworks/Sparkle.framework/Sparkle"; do
    HAS=$(lipo -archs "$binary" | tr ' ' '\n' | sort | xargs)
    [[ "$HAS" == "$WANT" ]] || { echo "$binary has $HAS, not $WANT" >&2; exit 1; }
done

if [[ "$ARCHS" == universal ]]; then echo "Built $APP (Apple silicon and Intel)"; else echo "Built $APP (Apple silicon only)"; fi

if [[ "${1:-}" == "--install" ]]; then
    rm -rf "/Applications/$APP_NAME.app"
    cp -R "$APP" "/Applications/$APP_NAME.app"
    echo "Installed to /Applications/$APP_NAME.app"
fi
