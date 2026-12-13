#!/bin/bash
# Builds Liquidius.app (universal: Apple silicon + Intel) with the Xcode Command Line Tools.
# Full Xcode is not needed. Install the tools once with:  xcode-select --install
set -euo pipefail
cd "$(dirname "$0")"
APP=build/Liquidius.app
SOURCES=(Sources/main.swift Sources/SettingsWindow.swift)
FRAMEWORKS=(-framework AppKit -framework ServiceManagement -framework QuartzCore -framework SwiftUI)
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" "${FRAMEWORKS[@]}" \
    "${SOURCES[@]}" -o "build/obj/Liquidius-$arch"
done
lipo -create build/obj/Liquidius-arm64 build/obj/Liquidius-x86_64 -output "$APP/Contents/MacOS/Liquidius"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/Wallpaper.jpg Resources/MenuBarIcon.pdf "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built $APP"
echo "Install:  ditto $APP /Applications/Liquidius.app && open /Applications/Liquidius.app"
