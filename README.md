# Liquidius

Rounded corners for every Mac display, just like Apple Liquid displays. Liquidius stays on through sleep, wake and the lock screen, so the corners never pop or fly. No permissions needed (no Screen Recording, no Accessibility).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/hero-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/hero-light.png">
    <img src="docs/hero-light.png" width="720" alt="Liquidius rounding the top-left corner of a MacBook Pro screen">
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
using [dmgbuild](https://github.com/dmgbuild/dmgbuild), which the script installs once into
`.dmgbuild-venv` (needs `python3` and an internet connection the first time). There's no Finder
scripting, so no permission prompt. The app is ad-hoc signed, not notarized, so on another Mac
the first launch needs right-click > Open (or System Settings > Privacy & Security > Open Anyway).

### DMG from GitHub

`.github/workflows/release.yml` builds the app and both DMGs on a GitHub Mac:

- **Release:** push a version tag, for example `git tag v1.0 && git push origin v1.0`. A GitHub
  Release is created with `Liquidius.dmg` (light window) and `Liquidius-Dark.dmg` attached.
- **Just the files:** in the repo's Actions tab, pick **Build DMG** > **Run workflow**. The DMGs
  are under the run's Artifacts.

## Settings panel

Opens the first time you launch Liquidius. After that, click the Liquidius icon in the menu bar,
or double-click Liquidius in Applications, whether or not it's already running. When Liquidius
starts at login it stays out of the way and just rounds the corners.

- **Corner checkboxes** on the wallpaper preview: turn each corner on or off.
- **Shape** (Continuous matches Apple's squircle; Circular is a plain arc) and **Radius**.
- **Primary display** and **Secondary displays**: choose which screens get rounded corners (both on by default). Turning one off drains its corners away; plugging a display in pours them in.
- **Round desktops when switching Spaces** (on by default): each desktop gets its own rounded
  corners that slide with it when you swipe between Spaces, so the moving wallpaper has rounded
  edges too, while the corners on the glass stay put. Every Space gets its corners right away,
  including one you've just added in Mission Control (Liquidius checks the list of Spaces once a
  second). This reads the Spaces list and moves only Liquidius' own windows, through private
  SkyLight calls, so it needs no permissions. If a macOS update removes them, a desktop instead gets
  its corners the first time you visit it.
  These desktop corners belong to the desktop, so macOS would scale them with it during the
  lock-screen animation. To avoid that they hide after 10 seconds without input, when the display
  sleeps or the screen locks, and come back as soon as you use the keyboard, mouse or trackpad.
  The corners on the glass are never affected.
- **Keep pointer inside rounded corners** (off by default): when the pointer moves into a
  rounded corner it slides along the curve instead of going into the black, like the top corners
  of a MacBook with a notch. No permissions: Liquidius watches mouse movement (allowed for any app)
  and nudges the pointer back onto the curve. Because it corrects each move as it arrives rather
  than filtering it beforehand (that would need Accessibility), a fast flick into a corner can show
  the pointer past the curve for a single frame.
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
