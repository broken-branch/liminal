// SPDX-License-Identifier: GPL-3.0-only
//
// The frame's camera-in-use mark: a camera in the bar's alert colour while
// any program has a camera open, nothing otherwise. Omarchy's own camera
// widget is its tuning panel and shows only where camera tuning is installed;
// where that one is showing, this one stays out of its way.
//
// A camera counts as in use while a process holds a /dev/video* device open
// or PipeWire reports a video source running. The watcher sleeps on inotify
// until a video device it may read is opened or closed (or half a minute passes, which
// also picks up a camera plugged in since), so it costs nothing while idle.
// Without inotify-tools it looks every few seconds instead.
import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root

  property bool cameraActive: false
  readonly property bool omarchyShowing: {
    var slots = bar && bar.slots ? bar.slots : []
    for (var i = 0; i < slots.length; i++)
      if (slots[i] && slots[i].moduleName === "omarchy.camera" && slots[i].shown) return true
    return false
  }

  readonly property string watcher: "
    in_use() {
      find /proc/[0-9]*/fd -lname '/dev/video*' 2>/dev/null | grep -q . && return 0
      command -v pw-dump >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 1
      pw-dump 2>/dev/null | jq -e 'any(.[]; .type == \"PipeWire:Interface:Node\" and .info.props[\"media.class\"] == \"Video/Source\" and .info.state == \"running\")' >/dev/null 2>&1
    }
    last=
    while true; do
      if in_use; then now=active; else now=inactive; fi
      [ \"$now\" = \"$last\" ] || { echo \"$now\"; last=$now; }
      set --
      for device in /dev/video*; do [ -r \"$device\" ] && set -- \"$@\" \"$device\"; done
      if [ $# -gt 0 ] && command -v inotifywait >/dev/null 2>&1; then
        inotifywait -qq -t 30 -e open -e close \"$@\" 2>/dev/null
        [ $? -ne 1 ] || sleep 5
        sleep 0.3
      else
        sleep 4
      fi
    done"

  visible: cameraActive && !omarchyShowing
  implicitWidth: button.implicitWidth
  implicitHeight: visible ? button.implicitHeight : 0

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("../i18n")
  }

  WidgetButton {
    id: button

    anchors.fill: parent
    bar: root.bar
    text: "\u{F05A0}"
    active: true
    pressable: false
    tooltipText: strings.t("camera.inUse")
  }

  // setpriv: the watcher goes with the shell even when the shell is killed
  // or crashes, as Omarchy's own clipboard watchers do.
  Process {
    command: ["setpriv", "--pdeathsig", "TERM", "bash", "-c", root.watcher]
    running: true
    stdout: SplitParser {
      onRead: function(line) { root.cameraActive = String(line).trim() === "active" }
    }
  }
}
