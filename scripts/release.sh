#!/bin/bash
# Builds One Tool, signs it, packs it into dist/One-Tool.dmg and (after you say yes)
# publishes it as a GitHub Release. The website's Download button always points at the
# newest release, so publishing here is all it takes to update the site.
#
#   scripts/release.sh               build, sign, notarize if set up, then ask before publishing
#   scripts/release.sh --no-publish  stop after making the .dmg
#   SIGN_ID="Developer ID Application: Your Name (TEAMID)"   pick a certificate yourself
#   NOTARY_PROFILE=onetool-notary    keychain profile made with `xcrun notarytool store-credentials`
set -euo pipefail
cd "$(dirname "$0")/.."

PUBLISH=1
[[ "${1:-}" == "--no-publish" ]] && PUBLISH=0
NOTARY_PROFILE="${NOTARY_PROFILE:-onetool-notary}"
VERSION=$(awk -F'"' '/MARKETING_VERSION: *"/{print $2; exit}' project.yml)
[ -n "$VERSION" ] || { echo "Can't find the version (MARKETING_VERSION) in project.yml."; exit 1; }
BUILD=$(git rev-list --count HEAD)
APP="build/Build/Products/Release/One Tool.app"
DMG="dist/One-Tool.dmg"

step() { printf "\n\033[1m%s\033[0m\n" "$1"; }
# Apple's time server sometimes doesn't answer. Try again a few times before giving up.
sign() {
  for try in 1 2 3; do
    codesign "$@" && return 0
    [ "$try" -lt 3 ] && { echo "Apple's time server didn't answer. Trying again in 10 seconds…"; sleep 10; }
  done
  return 1
}

if [ -n "$(git status --porcelain)" ]; then
  echo "⚠️  You have uncommitted changes. The release will include them, but GitHub won't have the matching code."
fi

step "1/5  Building One Tool $VERSION ($BUILD) for Apple silicon and Intel"
command -v xcodegen >/dev/null || { echo "Run 'make setup' first."; exit 1; }
# Download Video's helper: always ship the newest yt-dlp, because YouTube changes often.
scripts/fetch-yt-dlp.sh --update
xcodegen generate --quiet
xcodebuild -project OneTool.xcodeproj -scheme OneTool -configuration Release \
  -derivedDataPath build -destination 'generic/platform=macOS' \
  CURRENT_PROJECT_VERSION="$BUILD" build > build.log 2>&1 || {
    grep -E "error:" build.log | sort -u; echo "Build failed. Full log: build.log"; exit 1; }
lipo -info "$APP/Contents/MacOS/One Tool"
HELPER="$APP/Contents/Helpers/yt-dlp"
[ -x "$HELPER" ] || { echo "❌ The yt-dlp helper is missing from the app."; exit 1; }

step "2/5  Signing"
SIGN_ID="${SIGN_ID:-$(security find-identity -v -p codesigning 2>/dev/null \
  | awk -F'"' '/Developer ID Application/{print $2; exit}' || true)}"
if [ -n "$SIGN_ID" ]; then
  # The helper first, with its own entitlement. Then the app, which seals it in. No --deep, so the helper keeps it.
  sign --force --options runtime --timestamp --entitlements App/YtDlpHelper.entitlements --sign "$SIGN_ID" "$HELPER"
  sign --force --options runtime --timestamp --sign "$SIGN_ID" "$APP"
  echo "Signed with: $SIGN_ID"
else
  codesign --force --options runtime --entitlements App/YtDlpHelper.entitlements --sign - "$HELPER"
  codesign --force --sign - "$APP"
  echo "⚠️  No 'Developer ID Application' certificate found, so the app is only ad-hoc signed."
  echo "   It works, but macOS will block the first open (see docs/RELEASING.md → 'Without a Developer ID')."
fi
codesign --verify --strict --deep "$APP" && echo "Signature OK"
"$HELPER" --version >/dev/null && echo "Download helper starts OK"

step "3/5  Making $DMG"
rm -rf dist && mkdir -p dist
scripts/make-dmg.sh "$APP" "$DMG"
[ -n "$SIGN_ID" ] && sign --force --timestamp --sign "$SIGN_ID" "$DMG"

step "4/5  Notarizing"
if [ -n "$SIGN_ID" ] && xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
  echo "Sending to Apple (usually 1–5 minutes)…"
  out=$(xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait 2>&1) || true
  echo "$out" | tail -3
  if echo "$out" | grep -q "status: Accepted"; then
    xcrun stapler staple "$DMG" >/dev/null && echo "Notarized and stapled ✓"
  else
    echo "Notarization failed. See why with: xcrun notarytool log <id> --keychain-profile $NOTARY_PROFILE"
    exit 1
  fi
else
  echo "Skipped (needs a Developer ID certificate and the '$NOTARY_PROFILE' profile; see docs/RELEASING.md)."
fi

step "5/5  Publishing"
if [ "$PUBLISH" = 0 ]; then echo "Skipped (--no-publish). Your file: $DMG"; exit 0; fi
command -v gh >/dev/null || { echo "Install the GitHub CLI: brew install gh && gh auth login"; exit 1; }
TAG="v$VERSION"
BRANCH=$(git rev-parse --abbrev-ref HEAD)
read -r -p "Publish $DMG as release $TAG on GitHub (from branch $BRANCH)? [y/N] " answer
[[ "$answer" =~ ^[Yy]$ ]] || { echo "Not published. Your file: $DMG"; exit 0; }
git push -q origin "$BRANCH"
if gh release view "$TAG" >/dev/null 2>&1; then
  gh release upload "$TAG" "$DMG" --clobber
  echo "Replaced the .dmg on the existing release $TAG."
else
  gh release create "$TAG" "$DMG" --target "$BRANCH" --title "One Tool $VERSION" \
    --notes "Download **One-Tool.dmg**, open it, and drag One Tool into Applications. Requires macOS 14 Sonoma or later."
fi
echo
echo "Done. The website's Download button now gives this version."
