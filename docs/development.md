# Working on Liminal

Running the tests, and what has been checked by hand. Part of [Liminal](../README.md).

## Running the tests

```bash
omarchy plugin validate .
node tests/palette.test.mjs --table   # the colors picked for every theme
node tests/logic.test.mjs             # settings, menu rows, Hyprland Lua, who has the bottom panel
tests/sync.test.sh                    # installing and removing the companions and the update hook
tests/update-hook.test.sh             # what the update hook does after a system update
tests/look.sh /tmp/liminal-look       # the frame in a window of its own, top bar
tests/look.sh /tmp/liminal-look left  # left bar
tests/custom.sh /tmp/liminal-custom   # the Custom style's commands, for real
```

`tests/logic.test.mjs` runs the plain logic outside the shell: where settings
are stored, the rows written to the menu file and the script that writes them,
the Lua sent to Hyprland (run against a stand-in for Hyprland when `lua` is
installed), and the rules for which of the menu and pickers has the frame's
bottom panel. `tests/sync.test.sh` runs `bundle/sync.sh` in a home folder of
its own against a stand-in for the shell that keeps the shell's rules for
switching plugins on and off; it takes about a minute.
`tests/update-hook.test.sh` runs `bundle/update-hook.sh`, the script Update
Automatically puts among Omarchy's post-update hooks, the way Omarchy runs
it, against a Liminal cloned from a repository made for the test and
stand-ins for `omarchy` and `omarchy-shell`. No system update is run and
nothing is fetched from the network.

`tests/look.sh` draws the frame in a small floating window of its own
quickshell (with an empty bar: the widgets come from the running shell), opens
and closes the popout and the panels, hides the bar, saves thirteen pictures,
and prints any QML errors. It does not touch the running shell.

`tests/custom.sh` runs `style/Styles.qml` in a quickshell of its own, with a
home folder of its own and stand-ins for Hyprland, the color picker and the
menu prompts, and calls every command the Custom style adds the way the menu
does: it checks the settings written, the colors handed to the shell, the
rows in the menu file and the blur asked for, and saves five pictures of the
frame. It does not touch the running shell either.

`bundle/sync.sh enter|leave` is what installs and removes the companions; it
can be run by hand, and its header says how.

`blobs/blob.frag.qsb` is built from `blobs/shaders/blob.frag`. After editing
the shader, rebuild it with `blobs/shaders/build.sh` (needs `qsb` from
`qt6-shadertools`).

## What has been checked

By tests, on every change:

- Text contrast, on every theme Omarchy ships (24), in all three styles, with
  and without blur: `node tests/palette.test.mjs --table`.
- The Custom style's text contrast, on each of those themes, for pale, dark,
  saturated and mid-gray colors, solid and as glass from 0.35 to opaque.
- Settings, the menu file, the Lua sent to Hyprland, and installing and
  removing the companions: the other tests above.

By eye, in a session of its own, in all three styles:

- The frame, a hover popout, the on-screen display, a notification, the menu,
  the dock and its grid of apps, the emoji picker, the reminder prompt, the
  clipboard manager and the lock screen.
- The audio, network, Bluetooth, display, battery, weather, world clock,
  agents and calendar panels.
- The menu, the pickers and the app grid opened one over another, and over a
  fullscreen window; the pickers taking the panel from one another with
  animations on and off, across two monitors, and while a window went
  fullscreen and back.
- The tray drawer, and an app dragged from the grid onto the dock, with real
  clicks. The dock's and the app grid's right-click menus. A dropdown list
  under dark glass.
- The bar hidden and shown with Omarchy's toggle, on a top and a left bar. A
  floating window over a tiled one. The drop-down console.
- A paste from the clipboard manager into a terminal. A monitor plugged in
  and taken away.
- Flush windows with the setting off and on, the plugin disabled and enabled,
  and across a Hyprland config reload.
- The Custom style through the menu with real clicks: an off-white, a dark
  and a green color, solid and as glass; a color typed in and one picked from
  the screen; the opacity list; saving, using and removing favorites.

A fresh install, in a session with Omarchy's stock settings and nothing else
installed: `omarchy plugin add` from this repository, the frame and all eight
companions up, every picker opened, a real lock, an update to a newer
version, `omarchy bar reset` and `omarchy bar defaults` (after each of which
Omarchy's own bar, menu and the rest were back), then
`omarchy plugin remove`, after which the plugin folders were gone and the
settings, the menu file and Hyprland's gaps, borders and blur were the stock
ones again.

The preview was recorded with this build on Rainy Glass, Tokyo Night and
Rose Pine. Password prompts, tooltips, and the Catppuccin Latte and Flexoki
Light themes were looked at with an earlier build of the same frame,
companions and color code.

Not yet checked in a test session, because each needs the real machine:

- Unlocking with a password or a fingerprint. The check itself is Omarchy's
  code, unchanged.
- A lock asked for while the lock screen is on its way out (the lid closed
  just after the password). The code that keeps the session locked then has
  been read, not run.
- The switch to solid on battery, and the power figures on battery.
