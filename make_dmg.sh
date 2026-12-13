#!/bin/bash
# Builds Liquidius.app and packs it into build/Liquidius.dmg: a styled window with the
# background in Resources/dmg, the app on the left and an Applications shortcut on the right.
#
#   ./make_dmg.sh          background matches this Mac's current appearance
#   ./make_dmg.sh light    light background
#   ./make_dmg.sh dark     dark background
#
# Finder shows one fixed picture behind a DMG window and doesn't switch it with the
# viewer's appearance, so the style is picked when the DMG is built.
set -euo pipefail
cd "$(dirname "$0")"
STYLE="${1:-auto}"
if [ "$STYLE" = auto ]; then
  if [ "$(defaults read -g AppleInterfaceStyle 2>/dev/null)" = Dark ]; then STYLE=dark; else STYLE=light; fi
fi
case "$STYLE" in light|dark) ;; *) echo "usage: $0 [light|dark]"; exit 1;; esac
./build.sh

NAME="Liquidius"
STAGE=build/dmg
RW=build/$NAME-rw.dmg
DMG=build/$NAME.dmg
W=660; H=400            # window content size, matches background.png
ICON=96

rm -rf "$STAGE" "$RW" "$DMG"
mkdir -p "$STAGE/.background"
cp -R build/$NAME.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
# 1x + 2x in one TIFF so Retina screens get the sharp version
tiffutil -cathidpicheck Resources/dmg/background-$STYLE.png Resources/dmg/background-$STYLE@2x.png \
  -out "$STAGE/.background/background.tiff"

# Make a writable image, lay out the Finder window, then compress it
hdiutil detach "/Volumes/$NAME" -quiet 2>/dev/null || true
hdiutil create -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW"
DEV=$(hdiutil attach -readwrite -noverify -noautoopen "$RW" | awk '/Apple_HFS/ {print $1}')
sleep 2

osascript <<OSA
tell application "Finder"
  tell disk "$NAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 200 + $W, 120 + $H}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to $ICON
    set text size of opts to 12
    set background picture of opts to file ".background:background.tiff"
    set position of item "$NAME.app" of container window to {170, 190}
    set position of item "Applications" of container window to {490, 190}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
OSA

chmod -Rf go-w "/Volumes/$NAME" || true
sync
hdiutil detach "$DEV" -quiet
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$DMG"
rm -rf "$STAGE" "$RW"
echo "Built $DMG ($STYLE background)"
