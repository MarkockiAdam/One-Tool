#!/bin/bash
# First-time setup on a Mac. Safe to run again.
set -e
cd "$(dirname "$0")/.."

say() { printf "\n\033[1m%s\033[0m\n" "$1"; }

say "1/4  Checking Xcode"
if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Xcode is missing (or only the Command Line Tools are selected)."
  echo "→ Install Xcode from the App Store, open it once, then run:"
  echo "  sudo xcode-select -s /Applications/Xcode.app"
  exit 1
fi
xcodebuild -version | head -1

say "2/4  Checking Homebrew and XcodeGen"
if ! command -v brew >/dev/null; then
  echo "Homebrew is missing. Install it from https://brew.sh, then run 'make setup' again."
  exit 1
fi
command -v xcodegen >/dev/null || brew install xcodegen
command -v gh >/dev/null || brew install gh
echo "XcodeGen $(xcodegen --version 2>/dev/null | tail -1)"

say "3/4  Making the Xcode project"
xcodegen generate --quiet
echo "Created OneTool.xcodeproj"

say "4/4  Checking the drive"
fs=$(diskutil info "$(df . | tail -1 | awk '{print $1}')" 2>/dev/null | awk -F: '/Type \(Bundle\)/{gsub(/ /,"",$2); print $2}')
case "$fs" in
  apfs|hfs) echo "Drive format: $fs ✓" ;;
  "") echo "Could not read the drive format (fine to ignore)." ;;
  *) echo "⚠️  This drive is '$fs'. Git and Xcode work badly on exFAT/FAT. Use an APFS drive (see docs/SETUP-ON-YOUR-MAC.md)." ;;
esac

say "Done. Next:"
echo "  make open    → opens Xcode, press ⌘R to run"
echo "  make test    → engine tests"
echo "  make release → publish a download for the website"
