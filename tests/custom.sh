#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
#
# Drives style/Styles.qml for real, without installing it: in a quickshell of
# its own (the running shell is not touched), with a stand-in for the shell's
# settings store, a HOME of its own for the menu file, and stand-ins on PATH
# for hyprctl, hyprpicker, the menu prompts and the notifier, so nothing it
# does reaches the desktop. Every command the Custom style adds is called the
# way the menu calls it, over IPC, and what comes back is checked: the
# settings written, the colours the shell is handed, the rows in the menu
# file, and the blur asked of Hyprland. Saves a picture of the frame in each
# look.
#
#   tests/custom.sh [output-dir]
#
# A small floating window is on screen while it runs (about 20 seconds).
set -uo pipefail

plugin=$(realpath "$(dirname "$0")/..")
out=$(realpath -m "${1:-${TMPDIR:-/tmp}/liminal-custom}")
mkdir -p "$out"
OMARCHY_PATH=${OMARCHY_PATH:-/usr/share/omarchy}

work=$(mktemp -d)
pid=""
cleanup() {
  [[ -n $pid ]] && kill "$pid" 2>/dev/null
  rm -rf "$work"
}
trap cleanup EXIT

mkdir -p "$work/config" "$work/bin" "$work/home/.local/state/omarchy" "$work/home/.config/omarchy/extensions"
# The theme in use, so the colours are real ones.
[[ -e $HOME/.local/state/omarchy/current ]] && ln -s "$HOME/.local/state/omarchy/current" "$work/home/.local/state/omarchy/current"
for item in "$OMARCHY_PATH"/shell/*; do
  [[ $(basename "$item") == "shell.qml" ]] || ln -s "$item" "$work/config/$(basename "$item")"
done

# Stand-ins. Each writes what it was asked to a log and answers from a file
# the test fills in.
stub() {
  cat > "$work/bin/$1"
  chmod +x "$work/bin/$1"
}
stub hyprctl <<EOF
#!/bin/bash
# One line per call: whether blur was asked for.
case "\$*" in *"local on = true"*) echo on ;; *"local on = false"*) echo off ;; *) echo other ;; esac >> "$work/hyprctl.log"
echo blurred
EOF
stub hyprpicker <<EOF
#!/bin/bash
printf '%s\n' "\$*" >> "$work/hyprpicker.log"
[[ -s "$work/picked" ]] || exit 1
cat "$work/picked"
EOF
stub omarchy-menu-input <<EOF
#!/bin/bash
printf '%s\n' "\$1" >> "$work/prompt.log"
[[ -s "$work/typed" ]] || exit 1
cat "$work/typed"
EOF
# Answers with the option whose number is in the file, as the menu would:
# the label, and the subtext when the option has one, without the icon.
stub omarchy-menu-select <<EOF
#!/bin/bash
printf '%s\n' "\$*" >> "$work/prompt.log"
shift
options=()
while (( \$# > 0 )) && [[ \$1 != "--" ]]; do options+=("\$1"); shift; done
[[ -s "$work/chosen" ]] || exit 1
option=\${options[\$(cat "$work/chosen")]}
if [[ \$option == *\$'\t'* ]]; then printf '%s\n' "\${option#*\$'\t'}"; else printf '%s\n' "\$option"; fi
EOF
stub omarchy-notification-send <<EOF
#!/bin/bash
printf '%s\n' "\$2" >> "$work/notify.log"
EOF

url() { jq -Rn --arg path "$1" '"file://" + ($path | split("/") | map(@uri) | join("/"))'; }

cat > "$work/config/shell.qml" <<EOF
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

ShellRoot {
  id: root

  // What the shell keeps for the bar in use, and the one way to write it.
  property var stored: ({ bar: { id: "test" } })
  property var styles: null
  property var surface: null
  property var config: null
  property QtObject overlays: QtObject {
    property bool osdOpen: false
    property string osdScreen: ""
    property string osdIcon: ""
    property string osdMessage: ""
    property bool osdHasProgress: false
    property real osdValue: 0
    property string deckScreen: ""
    property real deckWidth: 0
    property real deckHeight: 0
    property string launcherScreen: ""
    property real launcherX: 0
    property real launcherY: 0
    property real launcherWidth: 0
    property real launcherHeight: 0
    property var docks: ({})
    readonly property real deckPadding: 10
    readonly property real deckTop: (root.config ? root.config.barExtent : 0) + deckPadding
    readonly property real deckRight: (root.config ? root.config.thickness : 0) + deckPadding
    function deckTopFor(screenName) { return deckTop }
    function holds(screenName) { return true }
  }

  function mutateShellConfig(mutate) {
    var copy = JSON.parse(JSON.stringify(root.stored))
    mutate(copy)
    root.stored = copy
    if (root.styles) root.styles.source = copy.bar.liminal || ({})
  }

  FloatingWindow {
    implicitWidth: 760
    implicitHeight: 420
    color: "#5a7d9a"
    Item {
      id: host
      anchors.centerIn: parent
      width: 760
      height: 420
      // What glass has to be read over: a bright half and a dark half.
      Rectangle { width: parent.width / 2; height: parent.height; color: "#e8e4da" }
      Rectangle { x: parent.width / 2; width: parent.width / 2; height: parent.height; color: "#10161c" }
      Text {
        z: 5
        anchors.horizontalCenter: parent.horizontalCenter
        y: 6
        textFormat: Text.PlainText
        text: "Liminal  12:34  bar text"
        color: Commons.Color.bar.text
        font.family: Style.font.family
        font.pixelSize: 13
      }
    }
  }

  IpcHandler {
    target: "harness"

    function settings(): string { return JSON.stringify(root.stored.bar.liminal || ({})) }
    function tokens(): string {
      var values = Commons.Color.userShellValues
      return JSON.stringify({ background: values["bar.background"], alpha: values["bar.background-alpha"], text: values["bar.text"], style: values["liminal.style"], menu: values["menu.background-alpha"] })
    }
    function shot(name: string): string {
      host.grabToImage(function(result) { result.saveToFile($(jq -Rn --arg p "$out" '$p') + "/" + name + ".png") })
      return "ok"
    }
  }

  Component.onCompleted: {
    var configComponent = Qt.createComponent($(url "$plugin/config/Config.qml"))
    var surfaceComponent = Qt.createComponent($(url "$plugin/drawers/FrameSurface.qml"))
    var stylesComponent = Qt.createComponent($(url "$plugin/style/Styles.qml"))
    if (stylesComponent.status !== Component.Ready || configComponent.status !== Component.Ready || surfaceComponent.status !== Component.Ready) {
      console.log("CUSTOM_ERROR " + stylesComponent.errorString() + configComponent.errorString() + surfaceComponent.errorString())
      return
    }
    root.config = configComponent.createObject(root, { source: ({}) })
    root.surface = surfaceComponent.createObject(host, { config: root.config, overlays: root.overlays })
    if (root.surface) root.surface.anchors.fill = host
    root.styles = stylesComponent.createObject(host, { shell: root, source: ({}) })
    console.log(root.styles ? "CUSTOM_READY" : "CUSTOM_ERROR " + stylesComponent.errorString())
  }
}
EOF

command="export HOME=${work@Q}/home PATH=${work@Q}/bin:\$PATH OMARCHY_PATH=${OMARCHY_PATH@Q} QT_QPA_PLATFORMTHEME= QT_STYLE_OVERRIDE=; exec timeout 120 quickshell -p ${work@Q}/config --no-color >${work@Q}/log 2>&1"
hyprctl dispatch "hl.dsp.exec_cmd($(jq -Rn --arg c "bash -c ${command@Q}" '$c'), { float = true, no_initial_focus = true })" >/dev/null
for _ in {1..80}; do
  grep -qE "CUSTOM_READY|CUSTOM_ERROR" "$work/log" 2>/dev/null && break
  sleep 0.25
done
# The quickshell itself, not the timeout it runs under.
pid=""
for candidate in $(pgrep -f -- "quickshell -p $work/config"); do
  [[ $(cat "/proc/$candidate/comm" 2>/dev/null) == timeout ]] || pid=$candidate
done
if ! grep -q "CUSTOM_READY" "$work/log" 2>/dev/null || [[ -z $pid ]]; then
  echo "did not start; log:"
  tail -20 "$work/log" 2>/dev/null
  exit 1
fi

failures=0
checks=0
call() { quickshell ipc --pid "$pid" call "$@" 2>&1; }
settle() { sleep "${1:-0.35}"; }
check() {
  checks=$((checks + 1))
  [[ $2 == "$3" ]] && return
  failures=$((failures + 1))
  printf 'FAIL %s\n  got      %s\n  expected %s\n' "$1" "$2" "$3"
}
settings() { call harness settings | jq -cS .; }
token() { call harness tokens | jq -r ".$1"; }
status() { call liminal status | jq -r "$1"; }
menu_rows() { grep -v '^\s*//' "$work/home/.config/omarchy/extensions/omarchy-menu.jsonc" | sed -E ':a;N;$!ba;s/,(\s*[]}])/\1/g' | jq -r "$1"; }
shot() { call harness shot "$1" >/dev/null; settle 0.4; }

settle 1
check "starts solid" "$(call liminal get)" "solid"
check "no custom colour yet" "$(call liminal color)" ""
check "cycling leaves custom out until it has a colour" "$(call liminal cycle; call liminal cycle; call liminal cycle)" $'light-glass\ndark-glass\nsolid'
settle
theme_bar=$(token background)
shot 1-solid

# A colour, solid.
check "setColor answers with the colour" "$(call liminal setColor DEDACF)" "#dedacf"
settle
check "and switches to custom" "$(call liminal get)" "custom"
check "the settings hold the colour and the style" "$(settings)" '{"custom":{"color":"#dedacf"},"style":"custom"}'
check "the shell is handed the colour, opaque" "$(token background) $(token alpha) $(token style)" "#dedacf 1 custom"
check "with dark text on it" "$(status .light)" "true"
check "no blur is asked of Hyprland for a solid colour" "$(tail -n1 "$work/hyprctl.log")" "off"
shot 2-custom-solid
check "a colour that is not one is refused" "$(call liminal setColor 'red; id')" "not a color; three or six hex digits, like #dedacf"
check "and changes nothing" "$(call liminal color)" "#dedacf"

# Glass, and how see-through.
check "glass on" "$(call liminal setGlass on)" "on"
settle
check "glass is see-through at the default opacity" "$(token alpha)" "0.65"
check "the menu's cards are thicker than the frame" "$(token menu)" "0.7"
check "blur is asked of Hyprland" "$(tail -n1 "$work/hyprctl.log")" "on"
shot 3-custom-glass
check "setOpacity takes a percentage" "$(call liminal setOpacity 80%)" "0.8"
settle
check "and the frame follows" "$(token alpha)" "0.8"
check "the settings hold the glass and its opacity" "$(settings)" '{"custom":{"color":"#dedacf","glass":true,"opacity":0.8},"style":"custom"}'
check "an opacity that is not one is refused" "$(call liminal setOpacity thick)" "a number from 35 to 100, or 0.35 to 1"

# Favourites.
check "saved as a favourite" "$(call liminal saveFavorite)" "saved"
check "saving it again keeps the one" "$(call liminal saveFavorite)" "kept"
check "it is the favourite in use" "$(call liminal favorite)" "0"
call liminal setColor '#17212b' >/dev/null
call liminal setOpacity 55 >/dev/null
settle
check "a dark colour gets light text" "$(status .light)" "false"
check "a second favourite" "$(call liminal saveFavorite)" "saved"
shot 4-custom-dark-glass
call liminal setGlass off >/dev/null
call liminal setColor '#3a5f4a' >/dev/null
check "a third, solid" "$(call liminal saveFavorite)" "saved"
settle
check "the favourites, in order" "$(call liminal favorites | jq -c .)" '[{"color":"#dedacf","glass":true,"opacity":0.8},{"color":"#17212b","glass":true,"opacity":0.55},{"color":"#3a5f4a"}]'
check "the menu has a row for each" "$(menu_rows '[to_entries[] | select(.key | test("favorite-")) | .value.label] | join(" | ")')" "#dedacf, glass 80% | #17212b, glass 55% | #3a5f4a"
check "and the colour and opacity in use on their rows" "$(menu_rows '."appearance.liminal.custom.enter".label + " | " + ."appearance.liminal.custom.opacity".label')" "Enter Color (#3a5f4a) | Glass Opacity (55%)"
check "using the first brings its look back" "$(call liminal useFavorite 0; settle; token background; token alpha; call liminal favorite)" $'ok\n#dedacf\n0.8\n0'
check "a favourite that is not there" "$(call liminal useFavorite 9)" "no such favorite"
check "nor is one named by anything but a number" "$(call liminal useFavorite '0; id')" "no such favorite"

# The prompts behind the menu rows, answered by the stand-ins.
# With a line of chatter before it, as a later hyprpicker might print.
printf 'selected at 10,10\n#3366CC\n' > "$work/picked"
call liminal pick >/dev/null
settle 1
check "a colour picked from the screen is the custom colour" "$(call liminal color)" "#3366cc"
: > "$work/picked"
call liminal pick >/dev/null
settle 1
check "picking nothing (Escape) leaves it" "$(call liminal color)" "#3366cc"
printf ' aBc \n' > "$work/typed"
call liminal enter >/dev/null
settle 0.6
check "a colour typed in, three digits and no hash" "$(call liminal color)" "#aabbcc"
printf 'purple\n' > "$work/typed"
call liminal enter >/dev/null
settle 0.6
check "one that is not a colour leaves it, and says so" "$(call liminal color) $(tail -n1 "$work/notify.log" 2>/dev/null | grep -c 'not a color')" "#aabbcc 1"
printf '0\n' > "$work/chosen"
call liminal opacityMenu >/dev/null
settle 0.6
check "an opacity from the list (its first, 40%)" "$(call liminal opacity)" "0.4"
check "the list marks the one in use" "$(grep -c -- '--selected 80%' "$work/prompt.log")" "1"
printf '1\n' > "$work/chosen"
call liminal removeFavoriteMenu >/dev/null
settle 0.6
check "the second favourite removed from its prompt" "$(call liminal favorites | jq -c '[.[].color]')" '["#dedacf","#3a5f4a"]'
check "removeFavorite by place" "$(call liminal removeFavorite 0; call liminal favorites | jq -c '[.[].color]')" $'ok\n["#3a5f4a"]'

# What was asked for and what is on screen can differ: text has to stay
# readable, so thin glass in a colour that fights it is thickened.
call liminal setColor '#ff0000' >/dev/null
call liminal setOpacity 40 >/dev/null
settle
check "thin red glass is thickened, and says so" "$(status '(.opacity.frame > 0.4 | tostring) + " " + (.contrast >= 4.5 | tostring) + " " + (.adjusted | map(select(test("thickened"))) | length | tostring)')" "true true 1"
check "the setting is still what was asked for" "$(call liminal opacity)" "0.4"
shot 5-custom-red-glass

# Back among the other styles.
check "with a colour, cycling takes in custom" "$(call liminal set dark-glass; call liminal cycle; call liminal cycle)" $'ok\ncustom\nsolid'
settle
check "solid is the theme's own colour again" "$(token background) $(token style)" "$theme_bar solid"
check "the custom look is kept for next time" "$(settings | jq -c .custom)" '{"color":"#ff0000","glass":true,"opacity":0.4}'
call liminal removeFavorite 0 >/dev/null
call liminal set custom >/dev/null
call liminal setGlass off >/dev/null
settle
check "no favourites left: no rows for them, and none to remove" "$(menu_rows '[keys[] | select(test("favorite-|remove"))] | length')" "0"
check "the menu file still reads as a menu, with the Custom rows" "$(menu_rows '[keys[] | select(test("^appearance.liminal.custom"))] | length')" "7"

# The Lock Screen switch: a setting and its row in the menu. Nothing here
# locks, and nothing of Liminal's lock screen is loaded.
check "the lock screen switch starts off" "$(call liminal lockScreen)" "off"
check "its row is in the menu, and toggles the setting" "$(menu_rows '."appearance.liminal.lock" | .label + " | " + .action')" "Lock Screen | omarchy-shell -q liminal setLockScreen toggle"
check "switched on" "$(call liminal setLockScreen on; settle; call liminal lockScreen)" $'on\non'
check "the setting is written" "$(settings | jq -c .lockScreen) $(status .lockScreen)" "true true"
check "toggled off" "$(call liminal setLockScreen toggle; settle; call liminal lockScreen)" $'off\noff'
check "off is written too, not dropped" "$(settings | jq -c .lockScreen)" "false"
check "anything but on, off and toggle is refused" "$(call liminal setLockScreen 'on; id'; call liminal lockScreen)" $'one of: on, off, toggle\noff'

problems=$(grep -E "WARN|ERROR" "$work/log" | grep -F -e "$plugin" | sed -E 's/^ *(WARN|ERROR)[^:]*: //' | sort -u | head -20)
kill "$pid" 2>/dev/null
pid=""
echo "pictures: $out"
if [[ -n $problems ]]; then
  echo "problems:"
  echo "$problems"
  failures=$((failures + 1))
fi
if (( failures == 0 )); then echo "ok: $checks checks"; else echo "$failures failure(s) of $checks checks"; fi
exit $(( failures == 0 ? 0 : 1 ))
