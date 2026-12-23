.pragma library
// SPDX-License-Identifier: GPL-3.0-only

// Liminal's rows in the Omarchy menu, under Appearance. The menu has no way
// for a plugin to add rows of its own, so they go where a user's own rows go:
// ~/.config/omarchy/extensions/omarchy-menu.jsonc, between two marker lines.
// Everything between the markers is Liminal's and is taken out again when the
// frame is unloaded (another bar, the plugin disabled or removed); nothing
// else in the file is touched.

var BEGIN = "// liminal:begin"
var END = "// liminal:end"

// The menu reads strict JSON once whole-line comments and trailing commas are
// stripped, so every row is one line that ends in a comma.
function row(id, fields) {
  return "  " + JSON.stringify(id) + ": " + JSON.stringify(fields) + ","
}

// labels: { title, solid, lightGlass, darkGlass, battery, update, lock, custom, use,
// pick, enter, glass, opacity, save, remove }, already translated. The menu shows
// a row's label and nothing else of it, so the colour and opacity in use are
// part of the enter and opacity labels.
// favorites: the labels of the favourites' rows, in order. Every action is a
// fixed command; a favourite's is its place in the list, never its label.
function block(labels, favorites) {
  var custom = "appearance.liminal.custom"
  function style(id, icon, label) {
    return row("appearance.liminal." + id, {
      icon: icon,
      label: label,
      checked: '[[ $(omarchy-shell liminal get 2>/dev/null) == "' + id + '" ]]',
      action: "omarchy-shell -q liminal set " + id
    })
  }
  var rows = [
    "  " + BEGIN + " (added by the Liminal plugin; removed when it is disabled)",
    row("appearance.liminal", { icon: "\u{F00CE}", label: labels.title, aliases: ["liminal", "frame"] }),
    style("solid", "\u{F0764}", labels.solid),
    style("light-glass", "\u{F00B5}", labels.lightGlass),
    style("dark-glass", "\u{F1854}", labels.darkGlass),
    row(custom, {
      icon: "\u{F03D8}",
      label: labels.custom,
      checked: '[[ $(omarchy-shell liminal get 2>/dev/null) == "custom" ]]'
    }),
    row(custom + ".use", {
      icon: "\u{F03D8}",
      label: labels.use,
      checked: '[[ $(omarchy-shell liminal get 2>/dev/null) == "custom" ]]',
      action: "omarchy-shell -q liminal set custom"
    }),
    // Omarchy's own colour picker (its SUPER + PRINT), and the menu's own
    // test for a command that may not be there.
    row(custom + ".pick", { icon: "\u{F020A}", label: labels.pick, when: "omarchy-cmd-present hyprpicker", action: "omarchy-shell -q liminal pick" }),
    row(custom + ".enter", { icon: "\u{F060E}", label: labels.enter, action: "omarchy-shell -q liminal enter" }),
    row(custom + ".glass", {
      icon: "\u{F00B5}",
      label: labels.glass,
      checked: '[[ $(omarchy-shell liminal glass 2>/dev/null) == "on" ]]',
      action: "omarchy-shell -q liminal setGlass toggle"
    }),
    row(custom + ".opacity", { icon: "\u{F05CC}", label: labels.opacity, action: "omarchy-shell -q liminal opacityMenu" }),
    row(custom + ".save", { icon: "\u{F1563}", label: labels.save, action: "omarchy-shell -q liminal saveFavorite" })
  ]
  favorites = Array.isArray(favorites) ? favorites : []
  for (var i = 0; i < favorites.length; i++) {
    rows.push(row(custom + ".favorite-" + i, {
      icon: "\u{F04CE}",
      label: String(favorites[i]),
      checked: '[[ $(omarchy-shell liminal favorite 2>/dev/null) == "' + i + '" ]]',
      action: "omarchy-shell -q liminal useFavorite " + i
    }))
  }
  if (favorites.length)
    rows.push(row(custom + ".remove", { icon: "\u{F1565}", label: labels.remove, action: "omarchy-shell -q liminal removeFavoriteMenu" }))
  rows.push(
    row("appearance.liminal.battery", {
      icon: "\u{F0079}",
      label: labels.battery,
      checked: '[[ $(omarchy-shell liminal battery 2>/dev/null) == "on" ]]',
      action: "omarchy-shell -q liminal setBattery toggle"
    }),
    row("appearance.liminal.update", {
      icon: "\u{F06B0}",
      label: labels.update,
      checked: '[[ $(omarchy-shell liminal autoUpdate 2>/dev/null) == "on" ]]',
      action: "omarchy-shell -q liminal setAutoUpdate toggle"
    }),
    // Liminal's lock screen in place of Omarchy's own: off unless turned on.
    row("appearance.liminal.lock", {
      icon: "\u{F033E}",
      label: labels.lock,
      checked: '[[ $(omarchy-shell liminal lockScreen 2>/dev/null) == "on" ]]',
      action: "omarchy-shell -q liminal setLockScreen toggle"
    }),
    "  " + END
  )
  return rows.join("\n")
}

// bash, run as: bash -c <script> liminal <file> [<block>]. With a block it
// replaces whatever is between the markers (or adds it after the file's
// opening brace); without one it only removes. The file is rewritten in
// place, so a symlinked one stays a symlink, and only when its content would
// change. It is the user's file, so when in doubt it is left as it is: a
// begin marker with no end marker after it, or an end marker with no begin
// marker before it (exit 3), could mean any row near it is theirs, and a
// file with no opening brace (exit 4) is not a menu.
var SCRIPT = [
  'file="$1"',
  'export LIMINAL_BLOCK="${2:-}"',
  'if [[ ! -e $file ]]; then',
  '  [[ -n $LIMINAL_BLOCK ]] || exit 0',
  '  mkdir -p "${file%/*}" && printf "{\\n}\\n" >"$file" || exit 1',
  'fi',
  '[[ -n $LIMINAL_BLOCK ]] || grep -qF -e "' + BEGIN + '" -e "' + END + '" "$file" || exit 0',
  'tmp=$(mktemp) || exit 1',
  "awk '",
  '  BEGIN { block = ENVIRON["LIMINAL_BLOCK"] }',
  '  !skip && !index($0, "' + BEGIN + '") && index($0, "' + END + '") { stray = 1 }',
  '  !skip && index($0, "' + BEGIN + '") { skip = 1 }',
  '  skip { if (index($0, "' + END + '")) skip = 0; next }',
  '  !done && block != "" && $0 !~ /^[[:space:]]*\\/\\// && (at = index($0, "{")) {',
  '    print substr($0, 1, at); print block',
  '    rest = substr($0, at + 1); if (rest ~ /[^[:space:]]/) print rest',
  '    done = 1; next',
  '  }',
  '  { print }',
  '  END { if (skip || stray) exit 3; if (block != "" && !done) exit 4 }',
  "' \"$file\" >\"$tmp\"",
  'status=$?',
  'if (( status == 0 )); then cmp -s "$tmp" "$file" || cat "$tmp" >"$file" || status=1; fi',
  'rm -f "$tmp"',
  'exit $status'
].join("\n")

function command(file, blockText) {
  var argv = ["bash", "-c", SCRIPT, "liminal", file]
  if (blockText) argv.push(blockText)
  return argv
}
