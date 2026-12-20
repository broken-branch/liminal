#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
#
# Looks at the frame without installing it: draws FrameSurface in a small
# floating window of a quickshell of its own (the running shell is not
# touched), opens the popout and the overlays, and saves pictures of it closed, on its way out
# and open. Prints the QML warnings and errors the plugin logged. This is how
# `omarchy agent look plugin` looks at a bar widget, for a full bar.
#
#   tests/look.sh [output-dir] [top|left]
#
# It does not exercise the layer-shell parts: ContentWindow, Regions,
# Exclusions and the Variants in Frame.qml.
set -uo pipefail

plugin=$(realpath "$(dirname "$0")/..")
out=$(realpath -m "${1:-${TMPDIR:-/tmp}/liminal-look}")
mkdir -p "$out"
edge=${2:-top}
[[ $edge == left ]] || edge=top
OMARCHY_PATH=${OMARCHY_PATH:-/usr/share/omarchy}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/config"
for item in "$OMARCHY_PATH"/shell/*; do
  [[ $(basename "$item") == "shell.qml" ]] || ln -s "$item" "$work/config/$(basename "$item")"
done

url() { jq -Rn --arg path "$1" '"file://" + ($path | split("/") | map(@uri) | join("/"))'; }

cat > "$work/config/shell.qml" <<EOF
import QtQuick
import Quickshell
import qs.Commons

ShellRoot {
  id: root
  property var config
  property var surface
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
    readonly property real deckTop: (root.config.horizontal ? root.config.barExtent : root.config.thickness) + deckPadding
    readonly property real deckRight: root.config.thickness + deckPadding
    function deckTopFor(screenName) { return deckTop }
    function holds(screenName) { return true }
  }
  property int step: 0
  property var shots: []

  function shot(name, then) {
    host.grabToImage(function(result) {
      result.saveToFile($(jq -Rn --arg p "$out" '$p') + "/" + name + ".png")
      console.log("LOOK_SHOT " + name + " rects=" + root.surface.blobs.shapes.length
        + " ticking=" + root.surface.blobs.running
        + " popout=" + Math.round(root.surface.popoutsWrapper.width) + "x" + Math.round(root.surface.popoutsWrapper.height)
        + " deform=" + root.surface.popoutBackground.dm00.toFixed(4) + "," + root.surface.popoutBackground.dm11.toFixed(4))
      if (then) then()
    })
  }

  FloatingWindow {
    implicitWidth: 900
    implicitHeight: 560
    color: "#5a7d9a"
    Item { id: host; anchors.centerIn: parent; width: 900; height: 560
      Rectangle { anchors.fill: parent; color: "#5a7d9a" }
    }
  }

  Timer { id: mid; interval: 120; onTriggered: root.shot("2-opening") }
  Timer { id: midClose; interval: 120; onTriggered: root.shot("4-closing") }

  Timer {
    interval: 900
    repeat: true
    running: true
    onTriggered: {
      if (root.step === 0) {
        var configComponent = Qt.createComponent($(url "$plugin/config/Config.qml"))
        var surfaceComponent = Qt.createComponent($(url "$plugin/drawers/FrameSurface.qml"))
        if (configComponent.status !== Component.Ready || surfaceComponent.status !== Component.Ready) {
          console.log("LOOK_ERROR " + configComponent.errorString() + surfaceComponent.errorString())
          Qt.quit()
          return
        }
        // Compiles the entry point and every type it uses, layer-shell ones
        // included, without creating a window.
        var entryComponent = Qt.createComponent($(url "$plugin/Frame.qml"))
        console.log(entryComponent.status === Component.Ready ? "LOOK_ENTRY Frame.qml compiles" : "LOOK_ERROR Frame.qml: " + entryComponent.errorString())
        root.config = configComponent.createObject(root, { source: { edge: "$edge" } })
        root.surface = surfaceComponent.createObject(host, { config: root.config, overlays: root.overlays })
        if (!root.surface) { console.log("LOOK_ERROR " + surfaceComponent.errorString()); Qt.quit(); return }
        root.surface.anchors.fill = host
      } else if (root.step === 2) {
        root.shot("1-closed")
      } else if (root.step === 3) {
        root.surface.bar.showPopout("Friday 11 December", root.config.horizontal ? host.width / 2 : host.height - root.config.barPadding - 30)
        mid.start()
      } else if (root.step === 5) {
        root.shot("3-open")
      } else if (root.step === 6) {
        root.surface.popouts.close()
        midClose.start()
      } else if (root.step === 8) {
        root.shot("5-closed-again")
      } else if (root.step === 9) {
        // What another plugin would hand the frame: a level, a
        // message, then three notifications' worth of panel.
        root.overlays.osdIcon = "\u{f057e}"
        root.overlays.osdMessage = "65%"
        root.overlays.osdValue = 0.65
        root.overlays.osdHasProgress = true
        root.overlays.osdOpen = true
      } else if (root.step === 11) {
        root.shot("6-osd-level")
      } else if (root.step === 12) {
        root.overlays.osdIcon = "\u{f075f}"
        root.overlays.osdMessage = "Muted"
        root.overlays.osdHasProgress = false
      } else if (root.step === 14) {
        root.shot("7-osd-message")
      } else if (root.step === 15) {
        root.overlays.osdOpen = false
        root.overlays.deckWidth = 380
        root.overlays.deckHeight = 150
      } else if (root.step === 17) {
        root.shot("8-notifications")
      } else if (root.step === 18) {
        // Where the menu would say it is: on the bottom edge, in the middle.
        root.overlays.deckHeight = 0
        root.overlays.launcherX = host.width / 2 - 220
        root.overlays.launcherY = host.height - root.config.thickness - 300
        root.overlays.launcherWidth = 440
        root.overlays.launcherHeight = 300
      } else if (root.step === 20) {
        root.shot("9-launcher")
      } else if (root.step === 21) {
        // Where the dock would say it is: out of the bottom edge, in the
        // middle. (The harness window has no screen, so no screen name.)
        root.overlays.launcherHeight = 0
        root.overlays.docks = { "": { edge: "bottom", along: host.width / 2 - 260 - root.surface.insetLeft, length: 520, depth: 64 } }
      } else if (root.step === 23) {
        root.shot("10-dock")
      } else if (root.step === 24) {
        // Tucked away: no way out of the edge, and nothing of it to see.
        root.overlays.docks = { "": { edge: "bottom", along: host.width / 2 - 260 - root.surface.insetLeft, length: 520, depth: 0 } }
      } else if (root.step === 26) {
        root.shot("11-dock-tucked")
      } else if (root.step === 27) {
        // On the right edge, the other one the bar is never on.
        root.overlays.docks = { "": { edge: "right", along: host.height / 2 - 200 - root.surface.insetTop, length: 400, depth: 64 } }
      } else if (root.step === 29) {
        root.shot("12-dock-right")
      } else if (root.step === 30) {
        // Omarchy's hide-the-bar toggle: the bar's edge thins to a plain one.
        root.overlays.docks = ({})
        root.config.barHidden = true
      } else if (root.step === 32) {
        root.shot("13-bar-hidden", function() { console.log("LOOK_DONE"); Qt.quit() })
      }
      root.step++
    }
  }
}
EOF

command="export HOME=${HOME@Q} OMARCHY_PATH=${OMARCHY_PATH@Q} QT_QPA_PLATFORMTHEME= QT_STYLE_OVERRIDE=; exec timeout 60 quickshell -p ${work@Q}/config --no-color >${work@Q}/log 2>&1"
hyprctl dispatch "hl.dsp.exec_cmd($(jq -Rn --arg c "bash -c ${command@Q}" '$c'), { float = true, no_initial_focus = true })" >/dev/null
for _ in {1..120}; do
  grep -qE "LOOK_DONE|LOOK_ERROR" "$work/log" 2>/dev/null && break
  sleep 0.5
done
sleep 0.5
pgrep -f -- "quickshell -p $work/config" | xargs -r kill 2>/dev/null

grep -E "LOOK_" "$work/log" | sed 's/^.*LOOK_/LOOK_/'
echo "pictures: $out"
problems=$(grep -E "WARN|ERROR" "$work/log" | grep -F -e "$plugin" -e "ShaderEffect" -e "shader" | sed -E 's/^ *(WARN|ERROR)[^:]*: //' | sort -u | head -30)
if [[ -n $problems ]]; then
  echo "problems:"
  echo "$problems"
  exit 1
fi
grep -q "LOOK_DONE" "$work/log" || { echo "did not finish; log:"; tail -20 "$work/log"; exit 1; }
