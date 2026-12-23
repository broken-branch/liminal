# Changelog

## 0.11.1

- The lock screen no longer reaches into Omarchy's background service for the
  wallpaper it shows behind its card. It reads and decodes the wallpaper
  itself, as it already did for video backgrounds, and looks for a changed
  background whenever the screen locks or the preview opens.

## 0.11.0

- The lock screen's usage circles are named: CPU, Memory and Disk. A laptop's
  battery is a fourth, with its charge and whether it is charging, in place
  of the BATT line in the system card. On a narrow card they go two to a row.
- The lock screen's clock and date are in the desktop clock's format, read
  from the same place the clock reads it (`format` on the `omarchy.clock`
  entry in `shell.json`'s bar layout), so a twelve-hour clock there is one
  on the lock screen too, with the same colon between hours and minutes. The
  empty user picture is gone from the card.
- Update Automatically, a switch under Appearance > Liminal that is off unless
  turned on: Liminal updates itself after each Omarchy system update, and the
  shell restarts only if the version changed. `omarchy-shell liminal
  autoUpdate` and `setAutoUpdate` do the same from a terminal.
- A new picture at the top of the README: Liminal on four themes in light
  and dark glass, and the lock screen.

## 0.10.0

The first public release.

- The frame around every screen, with Omarchy's bar widgets on its top or
  left edge, hover popouts, and panels that drop out of the bar.
- Solid, light glass and dark glass, following the active theme, with text
  kept readable on each. Solid on Battery.
- Custom: a frame color of your own, solid or as glass at an opacity you
  choose, picked from the screen or typed in, with up to twelve favorites.
- The on-screen display, notifications, menu, dock, lock screen, emoji
  picker, reminder prompt and clipboard manager drawn as part of the frame,
  by eight companion plugins that are installed and removed with it.
- Windows flush to the frame.
- A notification the first time it becomes the bar, with the command that
  undoes it, and one when it runs on an Omarchy release other than the one
  its companions were copied from.
