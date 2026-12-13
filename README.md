# Liquidius

Rounded corners for every Mac display, poured in like liquid. Liquidius stays on through
sleep, wake and the lock screen, so the corners never pop or fly. No permissions needed
(no Screen Recording, no Accessibility).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Resources/dmg/background-dark@2x.png">
    <source media="(prefers-color-scheme: light)" srcset="Resources/dmg/background-light@2x.png">
    <img src="Resources/dmg/background-light@2x.png" width="660" alt="The Liquidius DMG window">
  </picture>
</p>

## Build and install

1. Install the Command Line Tools once (skip if `swiftc --version` works): `xcode-select --install`
2. Quit Displaperture.
3. In Terminal, from this folder:
   ```
   ./build.sh
   ditto build/Liquidius.app /Applications/Liquidius.app
   open /Applications/Liquidius.app
   ```
4. Turn on Launch at login in the panel that opens.

## Make a DMG

```
./make_dmg.sh
```


This builds a universal app (Apple silicon and Intel) and writes `build/Liquidius.dmg`
with an Applications shortcut. The DMG window background comes in light and dark versions
(`Resources/dmg/background-light.png` / `background-dark.png`, drawn by `design/make_dmg_background.py`).
Finder can't switch a DMG background with the viewer's appearance, so the script uses your Mac's
current appearance, or pass `light` or `dark` (`./make_dmg.sh dark`). It sets the window size and icon positions
through Finder, so the first run asks once to let Terminal control Finder. The app is ad-hoc signed, not notarized, so on another Mac
the first launch needs right-click > Open (or System Settings > Privacy & Security > Open Anyway).

## Settings panel

Opens the first time you launch Liquidius. After that, click the Liquidius icon in the menu bar,
or double-click Liquidius in Applications while it's running.

- **Corner checkboxes** on the wallpaper preview: turn each corner on or off.
- **Shape** (Continuous matches Apple's squircle; Circular is a plain arc) and **Radius**.
- **Primary display** and **Secondary displays**: choose which screens get rounded corners (both on by default). Turning one off drains its corners away; plugging a display in pours them in.
- **Lock screen**
  - **Stay on** (default): corners sit in a private WindowServer layer at lock-screen level,
    so they stay on the lock screen and don't scale with the desktop. Uses private SkyLight
    API, loaded at runtime; if a macOS update removes it, Liquidius falls back to the option below.
  - **Pour in after unlock**: public API only. The corners go square on lock, then pour back in
    with a ~1.3 s liquid spring once the desktop finishes scaling up.
- **Launch at login**, **Show menu bar icon** (when hidden, double-click Liquidius in Applications to open the panel), and **Quit**.

## Why Displaperture jumps

Displaperture draws each corner as a normal window at level 999 with no special
collection behaviour, and rebuilds the windows whenever screen parameters change
(wake, display changes). On macOS 26+ the lock animation scales the desktop's normal
windows down and back up, and the corner windows get carried along with that scale
while the wallpaper animates separately, so the corners fly. Liquidius never rebuilds windows on wake, and in Stay On mode its windows are not
part of the layer that scales.

## Untested

Written on Linux; not yet compiled or run on a Mac. Menu bar icon: design/menubar/menubar-icon-final.svg (option G3).

## Icon

`Resources/AppIcon.icns` is generated from `design/make_icon_final.py` (Python + Pillow) using
your wallpaper. The menu bar logo comes from `design/menu-logo.svg`: `python3 design/make_icon.py <wallpaper.png> out.png design/menu-logo.svg` (needs `pip install pillow cairosvg`).

## Credits

The lock-screen layer uses the same private SkyLight calls as
[SkyLightWindow](https://github.com/Lakr233/SkyLightWindow) (MIT).
