#!/bin/bash
# Makes your Mac look like One Tool was never installed, so you can test it like a new user.
# It removes One Tool's settings, history and permissions. It never touches your own files.
set -u
BUNDLE_ID="app.onetool.OneTool"

echo "This will:"
echo "  • quit One Tool"
echo "  • delete its settings, favourites, recent results and screenshot index"
echo "  • reset its macOS permissions (Screen Recording, Files and Folders)"
echo "  • move /Applications/One Tool.app to the Bin (if it is there)"
echo "Your own files, screenshots and results are NOT touched."
read -r -p "Continue? [y/N] " answer
[[ "$answer" =~ ^[Yy]$ ]] || { echo "Nothing changed."; exit 0; }

pkill -x "One Tool" 2>/dev/null && sleep 1
defaults delete "$BUNDLE_ID" 2>/dev/null && echo "✓ Settings deleted" || echo "• No settings to delete"
rm -rf "$HOME/Library/Application Support/One Tool" \
       "$HOME/Library/Caches/$BUNDLE_ID" \
       "$HOME/Library/Saved Application State/$BUNDLE_ID.savedState" \
       "$HOME/Library/HTTPStorages/$BUNDLE_ID"
echo "✓ History and caches deleted"
tccutil reset All "$BUNDLE_ID" >/dev/null 2>&1 && echo "✓ Permissions reset"
if [ -d "/Applications/One Tool.app" ]; then
  osascript -e 'tell application "Finder" to delete POSIX file "/Applications/One Tool.app"' >/dev/null \
    && echo "✓ Moved One Tool.app to the Bin"
fi
echo
echo "If you turned on “Open at login”, also check System Settings → General → Login Items."
echo "Now download One Tool from the website, like a new user would."
