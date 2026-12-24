# Changelog

## 0.12.2

Ready for Omarchy 4.6.2 and 4.6.3.

- **Liminal's lock screen works on Omarchy 4.6.2 and 4.6.3**, as well as on
  4.6.1. It was tested on all three, in virtual machines. On any other
  release Omarchy's own still stays, and it is still off unless turned on.
- The notification that Liminal was made for another Omarchy comes only on a
  release it has not been tested on.
- The companions have what Omarchy changed in its own up to 4.6.3:
  - Lock screen: the screen goes dark only once nothing has been touched for a
    while, and any key, a volume key too, wakes a resting fingerprint reader.
  - Notifications: a list that could not be saved is saved again later, and
    the buttons of a card stay in place while the pointer leaves it.
  - Dock and app grid: the grid scrolls by touch and by pen, the menu and the
    grid close one another, and only a floating window is raised, so that
    going to a tiled one no longer changes the order windows are cycled in.
  - Bar: `omarchy-shell shell hideAll`, new in Omarchy, closes what any widget
    on the bar has open, custom modules included.
  - On-screen display: a headphone icon for the volume when headphones are in
    use (Omarchy 4.6.2 and later).
- Fixed: after an update, the notification that asks for
  `omarchy restart shell` never came. The shell loads the frame twice then,
  which ended the script before it got to say it.
- Fixed: with animations off, the lock screen's password field cut off the
  ends of "Enter Password".

## 0.12.1

Two changes asked for in the Omarchy plugin marketplace's review.

- **Which lock screen is in use only changes on a clear "not locked".** Before
  Liminal switches its lock screen on or off, or replaces its folder, a lock
  screen has to answer that the session is not locked. When it is locked, or
  there is no answer, an error or anything else, the lock screen is left as it
  is and it is tried again. Before, only a "locked" held a change back.
- The same goes for disabling and removing Liminal, which did not ask before.
  The rest is put back at once, and the lock screen as soon as it says that
  the session is not locked.
- If no lock screen is loaded at all, so that nothing can answer, Omarchy's
  own is put back once the shell has said so for half a minute and Hyprland
  says that the session is not locked.
- **The compiled shader is checked against its source.** The tests on GitHub
  build `blobs/blob.frag.qsb` again from `blobs/shaders/blob.frag` with the Qt
  version it was built with, and fail unless it comes out the same, byte for
  byte. `tests/shader.sh` does the same anywhere. The shader has not changed.

## 0.12.0

Two changes asked for in the Omarchy plugin marketplace's review.

- **The lock screen is optional, and off unless turned on.** A new install
  keeps Omarchy's own lock screen. Liminal's, the one in the preview picture,
  is a switch: Appearance > Liminal > Lock Screen, the `lockScreen` setting,
  or `omarchy-shell liminal setLockScreen on` (`lockScreen` says which it
  is). A `companions` list that names `"lock"` asks for it as before.
- Switched on, Liminal's lock screen is still used only on an Omarchy release
  it is known to work with (4.6.1 today), as the copy this Liminal carries,
  and only once the shell has switched it on and a lock screen answers. On
  any other release, or when copying it in or switching it on fails,
  Omarchy's own lock screen stays or is put back, and a notification says
  why. Nothing about the lock screen is changed while the session is locked.
- **Upgrading from 0.11.1 or earlier keeps Liminal's lock screen on** where
  it was in use: the first start turns the setting on, and the switch turns
  it off.
- **Companion folders are only replaced or removed when Liminal made them and
  they are unedited.** Liminal keeps a record of each copy it made, with a
  checksum, in `~/.local/state/liminal/copies/`. A folder that is not on the
  record, or was changed since, is left exactly as it is on update and on
  removal, and a notification says so once. An edited lock screen folder is
  kept but not used.
- A new copy is made beside the old one, checked against its checksum, and
  then moved into its place, so a copy that fails leaves the old one working.
- Folders from 0.11.1 and earlier have no record. One is taken on only if it
  is, byte for byte, a copy some release of Liminal shipped
  (`bundle/shipped.sums` lists them all); anything else is left alone.
- The first-time notification says that the lock screen is not part of what
  changed, unless it was asked for.
- Update Automatically waits for the frame to note the version it copied the
  companions from, instead of comparing folders, before it restarts the
  shell.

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
