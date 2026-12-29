# Working on Liminal

Running the tests, and what has been checked by hand. Part of [Liminal](../README.md).

## Running the tests

```bash
omarchy plugin validate .
node tests/palette.test.mjs --table   # the colors picked for every theme
node tests/logic.test.mjs             # settings, menu rows, Hyprland Lua, who has the bottom panel
tests/sync.test.sh                    # installing and removing the companions, the lock screen switch and the update hook
tests/shipped.sh                      # before a release: adds the companions' checksums to bundle/shipped.sums
tests/update-hook.test.sh             # what the update hook does after a system update
tests/shader.sh                       # the compiled shader is what its source compiles to (needs qsb 6.12.1)
tests/look.sh /tmp/liminal-look       # the frame in a window of its own, top bar
tests/look.sh /tmp/liminal-look left  # left bar
tests/custom.sh /tmp/liminal-custom   # the Custom style's commands and the Lock Screen switch, for real
tests/bundle.sh                       # the frame running bundle/sync.sh, in a quickshell with no way to the desktop
```

`tests/logic.test.mjs` runs the plain logic outside the shell: where settings
are stored, the rows written to the menu file and the script that writes them,
the Lua sent to Hyprland (run against a stand-in for Hyprland when `lua` is
installed), and the rules for which of the menu and pickers has the frame's
bottom panel. `tests/sync.test.sh` runs `bundle/sync.sh` in a home folder of
its own against a stand-in for the shell that keeps the shell's rules for
switching plugins on and off, and for a lock screen that only ever answers
whether the session is locked; it takes about five minutes. It covers which
companion folders are replaced, kept and removed (made by Liminal or not,
edited or not, copies that fail part-way, folders from 0.10.0 and 0.11.1
taken from the history) and when Liminal's lock screen is used: off on a new
install, on by the switch or by `companions`, kept on an upgrade, and handed
back to Omarchy on an unknown release or when copying or switching on fails.
It also has the lock screen answer true, false, nothing, an error, "false"
with an error and other text, as well as one of those first and false later,
and checks that only a false lets the lock screen or its folder be changed:
as the bar, disabled and removed. Nothing in it locks a screen.

`bundle/shipped.sums` lists the checksum of every companion folder Liminal
has shipped; `bundle/sync.sh` takes on a folder it has no record of only if
it is in that list. `tests/shipped.sh` adds the working tree's and the
history's, and `tests/sync.test.sh` fails if the current ones are missing,
so run it whenever `companions/` changes.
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

`tests/bundle.sh` runs `bundle/Bundle.qml` in a quickshell of its own with
no window, a home and runtime folder of its own, and no Wayland, Hyprland or
session bus to reach, against the same stand-in shell as
`tests/sync.test.sh`. It checks the frame's half of the lock screen switch:
that a change of the setting runs the script, and that an upgrade from 0.11.1
has the frame write the setting the script asks it to. It takes under a
minute and is not run on GitHub, which has no quickshell.

`bundle/sync.sh enter|leave` is what installs and removes the companions; it
can be run by hand, and its header says how.

`blobs/blob.frag.qsb` is built from `blobs/shaders/blob.frag`. After editing
the shader, rebuild it with `blobs/shaders/build.sh` (needs `qsb` from
`qt6-shadertools`).

### Checking the compiled shader

`tests/shader.sh` builds the shader again from its source, in a temporary
folder and with `build.sh`'s own options, and fails unless the result is the
shipped `blobs/blob.frag.qsb`, byte for byte. GitHub runs it on every push
(the `shader` job in `.github/workflows/test.yml`).

`qsb`'s output can differ between Qt versions, so the check needs the one the
shipped file was built with, 6.12.1, and fails with any other. The workflow
uses Arch Linux's signed package, `qt6-shadertools` 6.12.1-1, from Arch's
archive of its repositories on 2026-12-22, in Arch's own container image named
by its digest. To do the same on any machine with Docker or Podman, from the
repository:

```bash
docker run --rm -v "$PWD:/liminal:ro" archlinux:base-20261220.0.641360@sha256:ff915a70e9b20e35d4bd0b596df4d5955ad252c3df03b9fcc8f71890ea5ae334 bash -c '
  echo "Server = https://archive.archlinux.org/repos/2026/12/22/\$repo/os/\$arch" >/etc/pacman.d/mirrorlist
  pacman -Syuu --noconfirm --needed qt6-shadertools && /liminal/tests/shader.sh'
```

After building the shipped file with a newer Qt, change the version in
`tests/shader.sh` and the package, date and image in the workflow and here.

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
installed (with 0.11.1, when the lock screen still came with the rest):
`omarchy plugin add` from this repository, the frame and all eight
companions up, every picker opened, a real lock, an update to a newer
version, `omarchy bar reset` and `omarchy bar defaults` (after each of which
Omarchy's own bar, menu and the rest were back), then
`omarchy plugin remove`, after which the plugin folders were gone and the
settings, the menu file and Hyprland's gaps, borders and blur were the stock
ones again.

With 0.12.2, in virtual machines, each a stock Omarchy as its own installer or
image leaves it, on 4.6.1, 4.6.2 and 4.6.3, with a real mouse, keyboard and
password:

- `omarchy plugin add https://github.com/broken-branch/liminal.git --enable`:
  the frame and seven companions up, Omarchy's own lock screen kept. The menu,
  the pickers, the app grid, the on-screen display, notifications and the
  audio panel opened.
- A real lock with the Lock Screen switch off (Omarchy's own) and on
  (Liminal's): a wrong password refused, the right one let in. The screen dark
  after five quiet seconds, lit by a volume key, the mouse and typing.
- `omarchy plugin remove`, with dark glass, Update Automatically and the lock
  screen on: every file in the home folder, the settings, the plugins, the
  services, Hyprland's options and key bindings compared with before the
  install. Only Omarchy's own notification history differed. Omarchy's own
  lock screen locked and unlocked afterwards.
- On 4.6.3: the plugin removed while Liminal's lock screen had the session
  locked, which kept it locked until the password, and then put Omarchy's own
  back. An app dragged from the grid to the dock, the grid's right-click menu,
  a notification's buttons, `omarchy-shell shell hideAll`, the update icon, and
  the lock and unlock with animations on.
- 0.12.1 with its lock screen on updated to 0.12.2 on 4.6.1, then Omarchy
  itself updated to 4.6.3 and restarted: Liminal's lock screen still on, and
  working.
- An update through Update Automatically's hook on 4.6.3: the shell restarted
  once, and not asked for again.

What a release needs before it goes in `lock_known` in `bundle/sync.sh` is
the first three of these.

The moving preview, `preview.gif`, was recorded on 29 December 2026 with
0.12.2 on Omarchy 4.6.3, on a laptop's own desktop rather than in a test
session, with the Stormlight theme and its moving background. It is 280 frames
at 15 a second, four rounds of the background's 4.667 second loop, so the
clouds end where they began. The display was at scale 3, a 1280x800 desktop,
to keep the text readable at the GIF's size. A script moved the pointer, and
the two terminals show a made-up project.

Rainy Glass, Tokyo Night and Rose Pine, password prompts, tooltips, and the
Catppuccin Latte and Flexoki Light themes were looked at with an earlier build
of the same frame, companions and color code.

Not yet checked in a test session, because each needs the real machine:

- What Liminal does when no lock screen is loaded, or one gives no clear
  answer: against the stand-in only.
- Unlocking with a fingerprint, and the reader waking with the screen. That
  is Omarchy's code, unchanged.
- The app grid scrolled by touch or pen, and the headphone icon with real
  headphones.
- A lock asked for while the lock screen is on its way out (the lid closed
  just after the password). The code that keeps the session locked then has
  been read, not run.
- The switch to solid on battery, and the power figures on battery.
