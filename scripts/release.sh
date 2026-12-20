#!/bin/bash
# Cut a release: build, test, zip, sign, publish on GitHub, then update the feed.
# Usage: scripts/release.sh [--channel beta] <version> <notes.html> <notes.md>
#
# Betas are released from dev, stable versions from main. appcast.xml, the feed
# every installed copy reads, lives on main only: it is updated last, through a
# temporary checkout, so it never lists a download that isn't there yet.
set -euo pipefail
cd "$(dirname "$0")/.."

USAGE="usage: scripts/release.sh [--channel beta] <version> <notes.html> <notes.md>"
CHANNEL=""
if [[ "${1:-}" == "--channel" ]]; then CHANNEL="${2:?$USAGE}"; shift 2; fi
VERSION="${1:?$USAGE}"
NOTES_HTML="$(cd "$(dirname "${2:?$USAGE}")" && pwd)/$(basename "$2")"   # shown in Sparkle's update window
NOTES_MD="${3:?$USAGE}"                                                  # shown on the release page

REPO="tinkerhound/PrismPack"   # keep in step with AppIdentity.repo
OWNER="tinkerhound"
PLIST=Resources/Info.plist
ZIP="build/PrismPack-$VERSION-macos.zip"

stop() { echo "$1" >&2; exit 1; }
if [[ -n "$CHANNEL" ]]; then WANT=dev; else WANT=main; fi
[[ "$VERSION" == *-* && -z "$CHANNEL" ]] && stop "$VERSION looks like a beta: add --channel beta."
BRANCH=$(git rev-parse --abbrev-ref HEAD)
[[ "$BRANCH" == "$WANT" ]] || stop "Release $VERSION from '$WANT', not '$BRANCH'."
[[ -z "$(git status --porcelain)" ]] || stop "Commit or put away your changes first."
[[ "$(gh api user --jq .login)" == "$OWNER" ]] || stop "Switch gh to $OWNER first."

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$PLIST"
BUILD=$(( $(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$PLIST") + 1 ))
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$PLIST"

swift test
scripts/build-app.sh
rm -f "$ZIP"
ditto -c -k --keepParent build/PrismPack.app "$ZIP"
SIGN_UPDATE=$(find .build/artifacts/sparkle -name sign_update -not -path "*old_dsa*" | head -1)
SIGNATURE=$("$SIGN_UPDATE" "$ZIP")   # both attributes: edSignature and length

git add "$PLIST"
git commit -m "Release $VERSION"
git tag "v$VERSION"
git push origin "$BRANCH" "v$VERSION"
if [[ -n "$CHANNEL" ]]; then
    gh release create "v$VERSION" "$ZIP" --repo "$REPO" --title "PrismPack $VERSION" --notes-file "$NOTES_MD" --prerelease
else
    gh release create "v$VERSION" "$ZIP" --repo "$REPO" --title "PrismPack $VERSION" --notes-file "$NOTES_MD"
fi

# The feed, on main.
if [[ "$BRANCH" == main ]]; then FEED=.; else
    FEED=$(mktemp -d)/feed
    git fetch origin main
    git worktree add --detach "$FEED" origin/main
fi
python3 scripts/appcast.py "$FEED/appcast.xml" "$VERSION" "$BUILD" "$SIGNATURE" "$NOTES_HTML" "$CHANNEL"
git -C "$FEED" add appcast.xml
git -C "$FEED" commit -m "Add $VERSION to the update feed"
git -C "$FEED" push origin HEAD:main
[[ "$FEED" == . ]] || git worktree remove "$FEED"

echo "Released $VERSION: the download is up and the feed lists it."
