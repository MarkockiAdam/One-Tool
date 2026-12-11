#!/bin/bash
# Gets the yt-dlp helper that Download Video uses, from yt-dlp's official GitHub releases,
# and checks it against the release's own checksum list. It is kept in Vendor/ (not in git).
#
#   scripts/fetch-yt-dlp.sh            get it if it is missing
#   scripts/fetch-yt-dlp.sh --update   always get the newest one (make release does this)
set -euo pipefail
cd "$(dirname "$0")/.."

DEST="Vendor/yt-dlp"
if [[ -x "$DEST" && "${1:-}" != "--update" ]]; then exit 0; fi

BASE="https://github.com/yt-dlp/yt-dlp/releases/latest/download"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
echo "Getting the newest yt-dlp helper…"
curl -fsSL --retry 3 -o "$TMP/yt-dlp_macos" "$BASE/yt-dlp_macos"
curl -fsSL --retry 3 -o "$TMP/SHA2-256SUMS" "$BASE/SHA2-256SUMS"
expected=$(awk '$2 == "yt-dlp_macos" {print $1}' "$TMP/SHA2-256SUMS")
actual=$(shasum -a 256 "$TMP/yt-dlp_macos" | awk '{print $1}')
if [[ -z "$expected" || "$expected" != "$actual" ]]; then
  echo "❌ The yt-dlp download doesn't match its checksum. Not using it."; exit 1
fi
mkdir -p Vendor
chmod +x "$TMP/yt-dlp_macos"
mv "$TMP/yt-dlp_macos" "$DEST"
echo "yt-dlp $("$DEST" --version 2>/dev/null || echo '(version unknown)') is ready in $DEST"
