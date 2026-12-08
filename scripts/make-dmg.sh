#!/bin/bash
# Packs an app into a .dmg with the One Tool installer window: a themed background,
# the app on the left, an arrow, and the Applications folder on the right.
#   scripts/make-dmg.sh "path/One Tool.app" dist/One-Tool.dmg
# The background is drawn by scripts/make-dmg-background.swift.
# The window layout is set through Finder. The first time, macOS asks to let Terminal control Finder.
# If that is refused, you still get a working .dmg, just without the layout.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="$1"
DMG="$2"
NAME="One Tool"
WORK="dist/dmg-work"
RW="dist/dmg-work.dmg"

rm -rf "$WORK" "$RW" "$DMG"
mkdir -p "$WORK/.background" "$(dirname "$DMG")"
ditto "$APP" "$WORK/$NAME.app"
ln -s /Applications "$WORK/Applications"
cp scripts/dmg/background.tiff "$WORK/.background/background.tiff"

# Use the app icon for the mounted disk too.
ICONSET="dist/VolumeIcon.iconset"
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
for f in App/Assets.xcassets/AppIcon.appiconset/icon_*.png; do cp "$f" "$ICONSET/"; done
iconutil -c icns "$ICONSET" -o "$WORK/.VolumeIcon.icns" 2>/dev/null || true
rm -rf "$ICONSET"

# A writable disk first, so Finder can save the window layout into it.
hdiutil create -volname "$NAME" -srcfolder "$WORK" -fs HFS+ -format UDRW -ov "$RW" >/dev/null
[ -d "/Volumes/$NAME" ] && hdiutil detach "/Volumes/$NAME" -quiet -force || true
hdiutil attach "$RW" -readwrite -noverify -noautoopen -quiet
MOUNT="/Volumes/$NAME"
[ -f "$MOUNT/.VolumeIcon.icns" ] && command -v SetFile >/dev/null && SetFile -a C "$MOUNT" || true

if osascript <<APPLESCRIPT >/dev/null 2>&1
tell application "Finder"
  tell disk "$NAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    try
        set pathbar visible of container window to false
    end try
    set the bounds of container window to {200, 120, 860, 552}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to file ".background:background.tiff"
    set position of item "$NAME.app" of container window to {180, 205}
    set position of item "Applications" of container window to {480, 205}
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
then
  echo "Installer window laid out ✓"
else
  echo "⚠️  Couldn't lay out the installer window (Finder access refused). The .dmg still works."
fi

sync
hdiutil detach "$MOUNT" -quiet || hdiutil detach "$MOUNT" -quiet -force
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null 2>&1
rm -rf "$WORK" "$RW"
echo "$(du -h "$DMG" | cut -f1)  $DMG"
