# Layout of the Liquidius DMG window, for dmgbuild (used by make_dmg.sh).
# make_dmg.sh passes: -D app=<path to Liquidius.app> -D background=<path to background png>
# dmgbuild picks up the matching @2x png next to it for Retina screens.
import os

app = defines["app"]
appname = os.path.basename(app)

format = "UDZO"
files = [app]
symlinks = {"Applications": "/Applications"}

background = defines["background"]
window_rect = ((200, 120), (660, 400))      # matches the 660 x 400 background
default_view = "icon-view"
icon_size = 96
text_size = 12
icon_locations = {
    appname: (170, 190),
    "Applications": (490, 190),
}
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
