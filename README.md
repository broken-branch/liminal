# Liminal

A seamless frame around the screen for the Omarchy shell, in three styles.
The bar sits on the frame's top edge, controls slide out of it when you hover,
and the whole thing is **solid**, **light glass** or **dark glass**. The
colours come from whatever theme is active, and the text colour is picked so
it stays readable on each. A fourth choice, **Custom**, is a colour of your
own in place of the theme's, solid or as glass as see-through as you like,
with the ones you like kept as favourites.

![Liminal on Stormlight in its three styles, then on Tokyo Night, Catppuccin, Gruvbox and Rose Pine](preview.webp)

The clip at a larger size is [media/liminal-styles.mp4](media/liminal-styles.mp4).

One install, and all of it comes together:

- **The frame.** A border around every screen with the bar on its top edge
  (or its left one). Windows stay inside it. It holds Omarchy's own bar
  widgets, so their clicks, panels and settings are Omarchy's.
- **Hover controls.** The pointer on a widget slides a popout out of the bar,
  merged with the frame like liquid, with the widget's tooltip or its name.
- **Panels.** What a widget opens when clicked (audio, network, Bluetooth,
  agents, the calendar) drops out of the bar as part of the frame too, not as
  a separate card.
- **Everything else grows out of the frame too.** The on-screen display
  slides out of the right edge, notifications sit on a panel in the top right
  corner, the menu stands on the bottom edge, the dock hides into it, and the
  lock screen is a card inside the frame. The emoji picker, the clipboard
  manager, the reminder prompt and the dock's grid of apps slide up out of the
  bottom edge the way the menu does. What they hold and do is Omarchy's.
- **Three styles**, picked from the Omarchy menu, with an option to fall back
  to solid on battery. Password prompts and tooltips take the same colours.
- **Windows flush to the frame.** No window gaps, borders or rounded corners
  while the frame is up, so the frame is the only edge on the screen. Floating
  windows keep their border, since it is all that sets them apart.

It goes with the
[Stormlight theme](https://github.com/broken-branch/omarchy-stormlight-theme),
which the styles were tuned on and the preview shows. Liminal works with any
theme; Stormlight is installed on its own.

## Install

```bash
omarchy plugin add https://github.com/broken-branch/liminal --enable
```

Enabling it makes it the bar. It starts in **solid**. In its first few
seconds it also sets up what comes with it, and the first time it tells you
so in a notification, with the command that undoes it:

- Eight small plugins appear beside it in `~/.config/omarchy/plugins/`, named
  `io.github.broken-branch.liminal.osd`, `.notifications`, `.menu`, `.dock`,
  `.lock`, `.emojis`, `.reminders` and `.clipboard`, and are switched on.
  [Why eight](#why-the-companions-are-plugins-of-their-own) is below.
- Hyprland's window gaps, borders and rounding go to zero. See
  [Windows flush to the frame](#windows-flush-to-the-frame).

## Use

Open the Omarchy menu and go to **Appearance > Liminal**. Pick Solid, Light
Glass or Dark Glass; the current one has a check mark. The change is immediate
and is remembered.

**Custom**, in the same menu, is the frame in a colour you choose rather than
the theme's:

- **Use Custom Color** switches to it. Until you have chosen a colour it is
  the theme's own bar colour.
- **Pick Color from Screen** takes the colour of whatever you click on.
  Escape cancels.
- **Enter Color** takes one typed in, as `#dedacf`, `dedacf` or `#ddc`. The
  row shows the colour in use.
- **Glass** makes it see-through, blurred like the two glass styles, and
  **Glass Opacity** sets how much, from 40% to 90%. Lower is more
  see-through.
- **Save as Favorite** keeps the colour on screen, with its glass and opacity
  if it is glass. Each favourite gets a row of its own under it, and picking
  one puts it back. **Remove Favorite** takes one off the list. There is room
  for twelve.

The text on a custom colour is chosen the same way as on a theme's: dark or
light, whichever reads better. Your colour is never changed while it is solid.
As glass it has to stay readable over whatever is behind it, so a colour that
cannot manage that at the opacity you asked for is drawn thicker than you
asked; [How the colours are chosen](#how-the-colours-are-chosen) has the
order. Changing the theme leaves a custom colour as it is. The theme's accent
colours are still used on it.

**Solid on Battery**, in the same menu, shows solid whenever the laptop is
unplugged and goes back to your glass style when it is plugged in again. A
custom colour that is glass stays your colour and is drawn solid. It is
off by default. [What glass costs](#what-glass-costs) has the numbers behind
it.

From a terminal or a keybinding:

| Command | Does |
| --- | --- |
| `omarchy-shell liminal get` | Prints the style: `solid`, `light-glass`, `dark-glass` or `custom` |
| `omarchy-shell liminal set <style>` | Switches to it |
| `omarchy-shell liminal cycle` | Switches to the next one. Custom is in the round once it has a colour |
| `omarchy-shell liminal menu` | Opens the choices as a prompt |
| `omarchy-shell liminal color` | Prints the custom colour, or nothing before one is chosen |
| `omarchy-shell liminal setColor <hex>` | Sets it and switches to Custom |
| `omarchy-shell liminal glass` | Prints `on` or `off` for custom glass |
| `omarchy-shell liminal setGlass on\|off\|toggle` | Changes it |
| `omarchy-shell liminal opacity` | Prints the custom glass opacity asked for, `0.35` to `1` |
| `omarchy-shell liminal setOpacity <value>` | Sets it, as `60`, `60%` or `0.6`, and turns glass on |
| `omarchy-shell liminal favorites` | Prints the favourites, as JSON |
| `omarchy-shell liminal favorite` | Prints the place of the favourite in use, from 0, or `-1` |
| `omarchy-shell liminal useFavorite <n>` | Switches to that favourite |
| `omarchy-shell liminal saveFavorite` | Keeps the custom look in use as a favourite |
| `omarchy-shell liminal removeFavorite <n>` | Takes that favourite off the list |
| `omarchy-shell liminal battery` | Prints `on` or `off` for Solid on Battery |
| `omarchy-shell liminal setBattery on\|off\|toggle` | Changes it |
| `omarchy-shell liminal status` | Prints the colours, opacities and contrast in use, as JSON |

A keybinding, in `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + CTRL + G", "Cycle frame style", "omarchy-shell -q liminal cycle")
```

## The bar on the frame

The bar shows the widgets `bar.layout` in `~/.config/omarchy/shell.json`
names, as Omarchy's own bar does, so `omarchy bar put`, `omarchy bar move` and
`omarchy plugin enable` change what is on it.

| `bar.layout` section | On a top bar | On a left bar |
| --- | --- | --- |
| `left` | left | top |
| `centerBegin`, `center`, `centerEnd` | middle | middle |
| `right` | right | bottom |
| `tray` | inside the tray's drawer | inside the tray's drawer |

Widgets sit directly on the frame's surface, in groups with a gap between
them. The frame adds three things of its own:

- **VPN button** (`liminal.vpn`). Lit while a VPN interface is up. Left click
  toggles the VPN: the `vpnToggle` command from the settings below if you set
  one, otherwise NordVPN, Tailscale or the first NetworkManager VPN, whichever
  is installed. Right click opens the network panel.
- **Camera in use** (`liminal.camera`). A camera in the alert colour while any
  program has a camera open.
- **Battery percentage** beside the power widget.

Both widgets are placed automatically; name `liminal.vpn` or `liminal.camera`
in `bar.layout` to place them yourself, or turn them off in the settings.

Not carried over from Omarchy's bar: dragging widgets along the bar or off it,
dragging the bar to another edge, and the bar's Clear, Glassy and Opaque
backgrounds (the style replaces them). A fullscreen window folds the frame
away; a maximized one keeps it.

Omarchy's hide-the-bar toggle (`omarchy toggle bar`, Super + Shift + Space)
works on the frame: the bar's edge thins to the width of the other three and
its widgets go, leaving an even frame round the screen. Panels opened by their
keys still come out of that edge. The same toggle brings the bar back.

### Settings

Under `liminal` in the `bar` subtree of `~/.config/omarchy/shell.json`. All
are optional:

```json
"bar": { "id": "io.github.broken-branch.liminal", "liminal": { "edge": "left", "thickness": 10 } }
```

| Key | Default | |
| --- | --- | --- |
| `style` | "solid" | `"solid"`, `"light-glass"`, `"dark-glass"` or `"custom"`. The menu sets it |
| `custom` | none | The Custom style's look: `{ "color": "#dedacf", "glass": true, "opacity": 0.7 }`. `glass` and `opacity` are optional. The menu sets it |
| `favorites` | none | Custom looks kept as favourites: a list of the same, up to twelve. The menu sets it |
| `solidOnBattery` | false | Solid while on battery. The menu sets it |
| `edge` | "top" | The edge the bar is on: `"top"` or `"left"` |
| `thickness` | 10 | Frame width on the edges the bar is not on |
| `rounding` | 25 | Radius of the frame's inner corners |
| `smoothing` | 20 | Blend radius where a popout meets the frame |
| `barInnerHeight` | 22 | A top bar's content height; the bar adds 2 px above and below |
| `barInnerWidth` | 40 | A left bar's content width; the bar adds padding either side |
| `popoutRounding` | 28 | Popout corner radius |
| `deformScale` | 1 | How far a moving popout stretches; 0 for none |
| `shadow` | true | Soft shadow under the frame |
| `lockBackground` | "solid" | Behind the lock screen's card: `"solid"`, the theme's background colour; `"screen"`, the screen as it was, blurred; `"wallpaper"`, the wallpaper, blurred |
| `companions` | true | Draw the on-screen display, notifications, menu, dock, lock screen, emoji picker, reminder prompt and clipboard manager inside the frame. `false` hands them all back to Omarchy; a list keeps only those named, from `osd`, `notifications`, `menu`, `dock`, `lock`, `emojis`, `reminders` and `clipboard`, so one without `"lock"` leaves the lock screen Omarchy's |
| `flushWindows` | true | No window gaps, borders or rounding while the frame is up, except on floating windows. `false` leaves Hyprland's own |
| `vpn` | true | Show the VPN button |
| `vpnToggle` | "" | Shell command a click on the VPN button runs |
| `camera` | true | Show the camera-in-use mark |

### Windows flush to the frame

While Liminal is the bar, windows run flush to the frame and to each other:
Hyprland's `gaps_in`, `gaps_out`, `border_size` and `rounding` are set to 0.
This is done in the running Hyprland, not in its config: the values you had
are kept and put back when Liminal is disabled or removed, and your files
under `~/.config/hypr/` are not touched. Hyprland reads its config again
whenever one of its files is saved or the theme changes; Liminal takes the
gaps off again after each.

Floating windows are the exception. One lies on top of the others, and with no
border nothing sets it apart from the window underneath, so floating windows
keep the border width and rounding your Hyprland config gives them. If your
own config sets both to 0, they have none.

To keep your own gaps, borders and corners, set `"flushWindows": false` under
`bar.liminal`. While it is on, `omarchy hyprland window gaps toggle` and
`omarchy hyprland corners` change your config but show no effect.

## The Stormlight theme

Liminal takes its colours from whatever theme is in use. The one it was made
alongside is
[Stormlight](https://github.com/broken-branch/omarchy-stormlight-theme):
storm-cloud blues with an animated background. It is a theme of its own,
installed the way any Omarchy theme is:

```bash
omarchy theme install https://github.com/broken-branch/omarchy-stormlight-theme
```

## What is unusual about this plugin

Said plainly, for anyone deciding whether to install or list it:

- **It installs eight more plugins.** Enabling Liminal copies the eight folders
  in `companions/` into `~/.config/omarchy/plugins/` and switches them on.
  They are in this repository, not downloaded; nothing is fetched from the
  network at any point.
- **The companions stand in for Omarchy's own.** Each carries
  `omarchy.clonedFrom` in its manifest, which is how the shell sends its
  menu, on-screen display, notification, dock, lock, emoji, reminder and
  clipboard calls to a plugin instead of the built-in. The next section says why there is no other way.
  While a companion is on, the built-in of the same name is off; the shell
  puts it back when the companion goes off.
- **The companions are copies of one Omarchy release's.** They were taken
  from Omarchy 4.6.1 and stay as they were when Omarchy moves on, as any
  plugin cloned from a built-in does. On another release Liminal says so
  once, in a notification, since a copy may then lack something the newer
  Omarchy expects of its own. `omarchy bar reset` goes back to Omarchy's
  own bar and the rest; to hand back only some of them until Liminal
  catches up, use `companions` (see [Settings](#settings)).
- **The lock screen.** The lock companion is Omarchy 4.6.1's lock screen with
  a different view on top. Locking, the password check and the fingerprint
  reader are Omarchy's code, unchanged, and the password never leaves it. If
  the view fails to load, Omarchy's own is drawn. A stand-in for the lock
  screen is given the shell's authentication service, which ordinary plugins
  are not; to keep Omarchy's own lock screen, leave `"lock"` out of
  `companions` (see [Settings](#settings)).
- **It reaches into Omarchy's panels.** The panel a bar widget opens is made
  part of the frame by clearing that panel's own background and border
  (`bar/BarApi.qml`). Omarchy has no setting for this. Where it does not find
  the card it expects, it leaves the panel alone.
- **It changes things outside its folder**, all listed under
  [What it changes](#what-it-changes) and all undone on removal: Hyprland's
  blur and window gaps at run time, a marked block in your menu extension
  file, and the shell's record of the eight companions.
- **It runs commands.** For its own work: `bash`, `jq`, `awk`, `diff`, `cp`,
  `rm`, `mktemp`, `cmp`, `hyprctl`, `setpriv`, `omarchy-shell`,
  `omarchy-notification-send` and `omarchy-menu-select`, with arguments it
  builds itself. For the bar: `ip` to see VPN links, and `nmcli` or your VPN
  client's own command when you click the VPN button. For the camera mark:
  `find` over `/proc/*/fd` to see whether any of your programs has a
  `/dev/video*` device open, and `pw-dump` and `inotifywait` where they are
  installed. And whatever command you write yourself into `vpnToggle` or a
  command widget. The companions run what Omarchy's own plugins run. Nothing
  runs as root.

## Why the companions are plugins of their own

Omarchy sends "open the menu", "show this on-screen display", "lock" and
every notification to its built-in plugin of that name, or to one plugin that
stands in for that built-in. A plugin says which built-in it stands in for
with one field in its manifest, and the field holds one name. So one plugin
can take the place of one built-in, and the frame needs eight: the on-screen
display, notifications, menu, dock, lock screen, emoji picker, reminder prompt
and clipboard manager.

The way round it: Liminal carries the eight in `companions/` and, when it
becomes the bar, copies them into the plugins folder beside itself and
switches them on. Each is Omarchy's own plugin with the drawing changed, so
what they do is unchanged: the same menu entries, the same notification
rules, the same locking and authentication, and the same clipboard history,
kept by Omarchy's own scripts in the same place. Where the frame is not showing
(a fullscreen window, or another bar in use) each draws Omarchy's own card.

They are switched off again, and Omarchy's own come back, when Liminal stops
being the bar. If another plugin of yours already stands in for one of the
eight built-ins, Liminal leaves that one alone, and a built-in you have
switched off yourself stays off. The menu companion puts a menu button on the
bar, as Omarchy's own menu does.

## How the colours are chosen

Liminal reads four colours from the active theme (background, foreground,
accent, urgent) and the bar colour the theme names, if it names one. It reads
them again whenever the theme changes.

| Style | Surface colour | Text |
| --- | --- | --- |
| Solid | The theme's bar colour, or its background | Dark or light, whichever contrasts more |
| Light glass | The lightest of the theme's bar, background and foreground, lightened if needed | Dark |
| Dark glass | The darkest of the three, darkened if needed | Light |
| Custom | The colour you chose | Dark or light, whichever contrasts more |

Glass lets the desktop show through, so text has to stay readable over
whatever is behind it. Liminal works out the contrast against the worst case (a
bright backdrop behind dark glass, a black one behind light glass) and keeps
text at 4.5:1 or better, the WCAG AA level for body text. When a theme's
colours fall short it adjusts, in this order, and stops as soon as the text is
readable:

1. Makes the text lighter or darker.
2. Thickens the glass, up to 0.92 opacity.
3. Moves the tint further towards dark or light.
4. Uses pure black or white text.

A custom colour is yours, so the order is different: after the first step
the text goes straight to pure black or white, then the glass is thickened,
and the colour itself is moved only if all of that was not enough. Solid, it
is never moved: black or white text always reads on an opaque colour. Glass
mostly needs thickening in mid-tones and saturated colours (a red, a mid
grey), where neither black nor white text survives the desktop showing
through; pale and dark colours hold at the opacity you ask for.

`omarchy-shell liminal status` lists what was adjusted under `adjusted`, and
the opacities in use under `opacity`.

## Glass settings

Blur, applied to Hyprland while a glass style is on. These are the values of
Omarchy's own glass preset:

| Setting | Value |
| --- | --- |
| Blur size | 4 |
| Blur passes | 2 |
| Brightness | 0.75 |
| Contrast | 1.0 |
| Noise | 0.01 |
| Vibrancy | 0.35 |
| Vibrancy darkness | 0.35 |
| Blur behind popups | On |
| Frame: blur where its opacity is above | 0.3 |
| Menus, notifications, prompts: blur where their opacity is above | 0.55 |

Opacity of each surface:

| Surface | Light glass | Dark glass | Solid |
| --- | --- | --- | --- |
| Frame, bar and popouts | 0.72 | 0.55 | 1.0 |
| Panels, menu, notifications | 0.78 | 0.62 | 1.0 |
| Dropdown lists, right-click menus | 0.94 | 0.94 | 1.0 |
| Password prompt, tooltips | 0.84 | 0.72 | 1.0 (tooltips 0.97) |
| Lock screen field | 0.86 | 0.82 | 1.0 |

Custom glass takes the opacity you give it for the frame, and the other
surfaces follow in the same steps: at 0.55 they are dark glass's, at 0.70
they are 0.75, 0.81, 0.88 and the same 0.94. It goes no lower than 0.35,
which is as thin as Hyprland still blurs behind.

Tint, on the Stormlight theme the styles were tuned on:

| Style | Tint | Text | Contrast, worst case |
| --- | --- | --- | --- |
| Solid | `#17212b` | `#cdd9e3` | 10.7:1 |
| Light glass | `#cdd9e3` | `#17212b` | 5.8:1 |
| Dark glass | `#17212b` | `#e0e7ee` (lightened) | 4.5:1 |

On other themes the tint follows the theme. Dark glass on a pale theme takes
the theme's dark text colour as its tint; light glass on a dark theme takes its
light one. Where Hyprland renders in software and cannot blur, glass surfaces
are thickened to at least 0.9 opacity instead. Dropdown lists and right-click
menus open over the text of the panel they belong to, where nothing is blurred
behind them, so they are next to opaque in every style.

## What glass costs

Blur is redone whenever something behind the glass repaints, and the frame's
window covers the screen. Measured on a 16-inch laptop with integrated Radeon
890M graphics, on mains, from the processor's package power sensor, with the
animated background paused:

| Screen | Solid | Light glass | Dark glass |
| --- | --- | --- | --- |
| Still (empty workspace) | 4.1 W | 3.9 W | 3.9 W |
| Repainting (a terminal animating a spinner) | 8.2 W | 10.6 W | 10.6 W |

On a still screen glass costs nothing that can be measured. While the screen
repaints it costs about 2.4 W more than solid, 30% of what the processor and
graphics were drawing. That is what Solid on Battery is for.

To measure it on your own machine, unplugged for the battery's own reading
(the script reads an AMD graphics power sensor and pauses the background
with Omarchy's `owe`; on other hardware it needs its sensor path changed):

```bash
~/.config/omarchy/plugins/io.github.broken-branch.liminal/tests/measure-power.sh
```

It cycles the three styles for about six minutes and puts your style back.

## Tested on

Text contrast is checked by a test on every theme Omarchy ships (24) in all
three styles, with and without blur: `node tests/palette.test.mjs --table`.

Looked at on screen in all three styles, on Stormlight: the frame, a hover
popout, the on-screen display, a notification, the menu, the dock and its
grid of apps, the emoji picker, the reminder prompt, the clipboard manager
and the lock screen; and the audio, network, Bluetooth, display, battery,
weather, world clock, agents and calendar panels. The menu, the pickers and
the app grid were opened one over another, and over a fullscreen window.
The tray drawer was opened and an app was dragged from the grid onto the dock
with real clicks.
The Custom style's text contrast is checked by the same test on every one of
those themes for pale, dark, saturated and mid-grey colours, solid and as
glass from 0.35 to opaque. It was looked at on Stormlight in a separate
session, through the menu with real clicks: an off-white, a dark and a green
colour, solid and as glass; a colour typed in and one picked from the screen;
the opacity list; saving, using and removing favourites; a notification.

A fresh install was run in a separate session with Omarchy's stock settings
and nothing else installed: `omarchy plugin add`, the frame and all eight
companions up, every picker opened, a real lock, an update to a newer
version, then `omarchy plugin remove`, after which the plugin folders were
gone and the settings, the menu file and Hyprland's gaps, borders and blur
were the stock ones again. In that session these were also looked at: the bar
hidden and shown with Omarchy's toggle, on a top and a left bar; a floating
window over a tiled one; the drop-down console in all three styles; the
dock's and the app grid's right-click menus; a dropdown list under dark
glass; the pickers taking the panel from one another with animations on and
off, across two monitors, and while a window went fullscreen and back; a
paste from the clipboard manager into a terminal; a monitor plugged in and
taken away; and `omarchy bar reset` and `omarchy bar defaults`, after each of
which Omarchy's own bar, menu and the rest were back.

Unlocking with a password, the switch to solid on battery and the power
figure on battery were not tried. Nor was a lock asked for during the lock
screen's way out (the lid closed just after the password): the code that
keeps the session locked then is covered by reading, not by a run.
Flush windows were checked with the setting off and on,
the plugin disabled and enabled, and across a Hyprland config reload. The
preview was recorded with this build on Stormlight, Tokyo Night, Catppuccin,
Gruvbox and Rose Pine. Password prompts, tooltips and four more themes (Tokyo Night,
Gruvbox, Catppuccin Latte and Flexoki Light) were looked at with an earlier
build of the same frame, companions and colour code.

## Dependencies

- Omarchy 4.6 or later (the Quickshell-based shell). Written against 4.6.1.
- Hyprland with its Lua config, as Omarchy ships it (`hyprctl repl`). Written
  against 0.57.
- `bash`, `awk`, `jq`, `diff`, `find`, `ip` and `setpriv`. All are part of Omarchy.
- The Custom style asks its questions with Omarchy's own prompts
  (`omarchy menu select`, `omarchy menu input`) and picks from the screen
  with `hyprpicker`, the colour picker Omarchy installs and binds to
  SUPER + PRINT. Without `hyprpicker` the Pick Color from Screen row is
  hidden; `omarchy-shell liminal setColor` needs none of them.
- Optional: `nmcli`, `nordvpn` or `tailscale` for the VPN button's click;
  `inotifywait` (inotify-tools) makes the camera mark cheaper; `pw-dump` lets
  it see cameras opened through PipeWire.
- `node`, and optionally `lua`, only to run the tests.

It needs no root, installs no packages and downloads nothing. The VPN button runs your VPN client's own connect and
disconnect commands when you click it, and nothing otherwise.

## What it changes

All of this is undone when the plugin is disabled or removed, except that
disabling keeps the companion folders (switched off) and your settings for
next time.

- **The bar in use.** Enabling the plugin sets `bar.id` in
  `~/.config/omarchy/shell.json` to Liminal; disabling it, or
  `omarchy bar reset`, goes back to Omarchy's bar. That is the shell's doing.
- **The shell's theme tokens, in memory.** Liminal adds its colours to the
  layer the shell keeps for `~/.config/omarchy/shell.toml` overrides. No theme
  file and no `shell.toml` is written. Keys you set in your own `shell.toml`
  are kept, except where Liminal sets the same key.
- **Hyprland's blur settings and two layer rules, at run time**, while a glass
  style is on. Nothing is written to Hyprland's config. The blur settings in
  effect before are saved and put back.
- **Hyprland's window gaps, border width and rounding, at run time**, unless
  `flushWindows` is false, and one window rule that keeps the border on
  floating windows. Nothing is written to Hyprland's config. The values in
  effect before are saved and put back, and the rule is switched off.
- **Its rows in the Omarchy menu.** The menu has no way for a plugin to add
  rows, so they go where your own go: a block in
  `~/.config/omarchy/extensions/omarchy-menu.jsonc`, between `// liminal:begin`
  and `// liminal:end`. Nothing outside those two lines is touched. If one
  of the two lines goes missing, Liminal leaves the file exactly as it is
  and says so in the shell's log, rather than guess which rows are yours.
- **Its settings**, under `bar.liminal` in `shell.json`. Only what differs
  from the defaults is written.
- **A note of what it has told you**, in `~/.local/state/liminal/`: two
  small files, so that the first-time notification and the one about a
  different Omarchy release are shown once. Removed with the plugin.
- **Eight plugin folders** beside its own, and the shell's record of them in
  `shell.json` (`plugins`, `disabledPlugins`, `cloneSourceRestores`, and the
  menu button in `bar.layout`). The folders are Liminal's doing; the record
  is the shell's, the same as for any plugin switched on.

## Remove

```bash
omarchy plugin remove io.github.broken-branch.liminal
```

Omarchy's own bar, on-screen display, notifications, menu, dock, lock screen
and pickers are back within a few seconds, with no restart, in the theme's own
colours, and your own window gaps, borders and rounding. The eight companion
folders, the menu rows, the blur rules and the `bar.liminal` settings go too.

That clean-up is done by Liminal's frame as it is unloaded, so it happens
when Liminal is the bar at the time. Removed while another bar is in use, the
eight companion folders (switched off) and the `bar.liminal` settings stay;
`omarchy plugin remove` each companion, or delete the folders.

`omarchy plugin disable io.github.broken-branch.liminal`, `omarchy bar reset`
and `omarchy bar defaults` switch back to Omarchy's own in the same way and
keep the files. The first two keep your settings; `omarchy bar defaults`
resets the whole `bar` subtree, Liminal's settings with it.

Removing it while the shell is not running leaves its pieces behind, because
nothing of Liminal's runs then. To clear them by hand: disable and remove the
eight `io.github.broken-branch.liminal.*` plugins with `omarchy plugin remove`,
and delete the lines from `// liminal:begin` to `// liminal:end` in
`~/.config/omarchy/extensions/omarchy-menu.jsonc`. The blur rules go with the
next `hyprctl reload`. `~/.local/state/liminal/`, where Liminal notes which
notifications it has already shown, can be deleted.

## Good to know

- The styles come with the frame. With another bar in use, Liminal is off.
- The panels that open from bar widgets are still Omarchy's own: the frame
  draws the surface under them and clears the card's own background and
  border. Omarchy has no setting for that, so Liminal reaches into the open
  panel to do it. If a later Omarchy builds its panels differently, they show
  as Omarchy's own cards again and nothing else breaks.
- The companions show in `omarchy plugin list` as eight plugins. Leave them to
  Liminal: it switches them on and off with the frame.
- Three things stay Omarchy's own cards in the middle of the screen: the
  password and fingerprint prompt (a plugin from outside Omarchy is not given
  authentication, and should not be), the image picker and the full-screen
  tools (speed tests, the Wi-Fi code, fingerprint enrolment), which cover the
  whole screen and have no edge to join. The password prompt takes Liminal's
  colours; the others keep Omarchy's.
- The drop-down console (Super + `) is a window, not part of the shell. It
  hangs flush under the bar and in solid reads as one piece with it; in the
  glass styles the bar stays glass above it.
- A companion switched off on its own with `omarchy plugin disable` comes back
  the next time the frame loads. To keep one off, leave its name out of the
  `companions` setting.
- The menu, the pickers and the dock's app grid share the frame's bottom
  edge, one at a time: opening one closes the one that was out.
- A theme that blurs behind the bar or frame itself, with layer rules of its
  own, keeps blurring in solid, so solid saves no power on that theme.
- After updating the plugin, or installing it again in a session that has
  had it before, run `omarchy restart shell`. A running shell keeps the code
  it has already loaded from a plugin's folder and will not load a file added
  to that folder since: the frame then fails to load ("File name case
  mismatch" in the shell's log) and Omarchy's own bar shows instead. A first
  install needs no restart.
- The styles rely on the shell's user theme layer. If a later Omarchy changes
  it, the frame keeps the theme's own colours and says so in the shell's log
  rather than half-applying.

## Working on it

```bash
omarchy plugin validate .
node tests/palette.test.mjs --table   # the colours picked for every theme
node tests/logic.test.mjs             # settings, menu rows, Hyprland Lua, who has the bottom panel
tests/sync.test.sh                    # installing and removing the companions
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

`tests/look.sh` draws the frame in a small floating window of its own
quickshell (with an empty bar: the widgets come from the running shell), opens
and closes the popout and the panels, hides the bar, saves thirteen pictures,
and prints any QML errors. It does not touch the running shell.

`tests/custom.sh` runs `style/Styles.qml` in a quickshell of its own, with a
home folder of its own and stand-ins for Hyprland, the colour picker and the
menu prompts, and calls every command the Custom style adds the way the menu
does: it checks the settings written, the colours handed to the shell, the
rows in the menu file and the blur asked for, and saves five pictures of the
frame. It does not touch the running shell either.

`bundle/sync.sh enter|leave` is what installs and removes the companions; it
can be run by hand, and its header says how.

`blobs/blob.frag.qsb` is built from `blobs/shaders/blob.frag`. After editing
the shader, rebuild it with `blobs/shaders/build.sh` (needs `qsb` from
`qt6-shadertools`).

## Credits and licence

GPL-3.0-only. See [LICENSE](LICENSE).

The frame is [Caelestia's](https://github.com/caelestia-dots/shell) screen
frame, bar and liquid popouts, rebuilt for the Omarchy shell. caelestia-shell
is GPL-3.0, which is why Liminal is too. Caelestia does the blob work in a C++
Quickshell plugin; an Omarchy plugin is QML only, so here the shader runs in
one `ShaderEffect` pass and the spring and the per-frame geometry are
JavaScript. These files are ports or adaptations of Caelestia's:

| Here | Caelestia source |
| --- | --- |
| `Frame.qml` | `modules/drawers/Drawers.qml` |
| `drawers/ContentWindow.qml`, `FrameSurface.qml` | `modules/drawers/ContentWindow.qml`, `Panels.qml`, `Interactions.qml` |
| `drawers/Regions.qml`, `Exclusions.qml` | `modules/drawers/Regions.qml`, `Exclusions.qml` |
| `blobs/BlobGroup.qml` | `plugin/src/Caelestia/Blobs/blobgroup.cpp`, `blobshape.cpp`, `blobinvertedrect.cpp`, `blobmaterial.cpp` |
| `blobs/BlobRect.qml` | `plugin/src/Caelestia/Blobs/blobrect.cpp` |
| `blobs/shaders/blob.frag` | `plugin/src/Caelestia/Blobs/shaders/blob.frag` |
| `bar/Bar.qml`, `BarWrapper.qml` | `modules/bar/` |
| `bar/popouts/` | `modules/bar/popouts/` |
| `components/Anim.qml`, `CAnim.qml` | `components/Anim.qml`, `CAnim.qml` |
| `overlays/OsdWrapper.qml`, `OsdContent.qml` | `modules/osd/` |
| `companions/lock/FrameLockView.qml` | `modules/lock/LockSurface.qml`, `Content.qml` |
| `companions/lock/LockCenter.qml`, `LockFetch.qml`, `LockMedia.qml`, `LockNotifs.qml`, `LockResources.qml` | `modules/lock/Center.qml`, `Fetch.qml`, `Media.qml`, `NotifDock.qml`, `Resources.qml` |
| `companions/lock/Anim.qml`, `Motion.js` | `components/Anim.qml`, `plugin/src/Caelestia/Config/tokens.hpp` |
| `companions/menu/Menu.qml` (the launcher's motion and cursor) | `modules/launcher/` |
| `config/Motion.js`, `Config.qml` | `plugin/src/Caelestia/Config/tokens.hpp`, `borderconfig.hpp` |

From [Omarchy](https://omarchy.org/), which is MIT; its notice is in
[LICENSE.omarchy](LICENSE.omarchy), and in each companion's folder:

- `bar/BarApi.qml`, `bar/WidgetSlot.qml` and `bar/CommandWidget.qml` are
  adapted from Omarchy's bar.
- The eight companions are Omarchy 4.6.1's own on-screen display,
  notifications, menu, dock, lock, emoji, reminder and clipboard plugins
  (`shell/plugins/osd`, `notifications`, `menu`, `dock`, `lock`, `emojis`,
  `reminders`, `clipboard`, and `shell/services/AppLibrary.qml` and
  `AppSearch.js` in the dock), with the changes marked `Liminal:` in each
  file. `Framed.qml` in four of them is Liminal's own.

The backgrounds seen behind the frame in the preview are the themes' own. The
first is the Stormlight theme's, "Stormlight Over Fields" from
[motionbgs.com](https://motionbgs.com/stormlight-over-fields); the others come
with Omarchy's Tokyo Night, Catppuccin, Gruvbox and Rose Pine. None is part of
this repository or covered by its licence.

The styles (`style/`), the frame's own widgets (`bar/VpnButton.qml`,
`CameraIndicator.qml`, `BatteryLabel.qml`), `overlays/Overlays.qml`, `bundle/`
and the tests are Liminal's own.
