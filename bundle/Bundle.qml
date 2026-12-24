// SPDX-License-Identifier: GPL-3.0-only
//
// What comes with the frame: the eight companion plugins that draw Omarchy's
// on-screen display, notifications, menu, dock, lock screen and pickers
// inside it, and windows that run flush to the frame. bundle/sync.sh says why
// they are plugins of their own and does the work; this runs it when the frame loads
// and again, detached, when the frame is unloaded.
//
// Two settings under `liminal` in shell.json's `bar` subtree, both on unless
// set to false: `companions`, and `flushWindows` (no window gaps, borders or
// rounding while the frame is up; style/Hypr.js). Two more are off unless
// set to true. `autoUpdate`: the script keeps bundle/update-hook.sh among
// Omarchy's post-update hooks while it is on. `lockScreen`: the lock
// companion, the one of the eight that `companions` being on does not bring;
// the script says when Omarchy's own lock screen stays all the same.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../style/Hypr.js" as Hypr
import "../style/MenuEntry.js" as MenuEntry
import "../style/Palette.js" as Palette
import "../style/Settings.js" as Settings

Item {
  id: root

  // The plugin's id, which is also the name of its folder.
  property string pluginId: ""
  // The `liminal` object of shell.json's `bar` subtree.
  property var source: ({})
  // The shell, for the one setting this writes (onKeepLock below).
  property var shell: null

  // "on", "off", or the wanted ones by name: `companions` may be false, or a
  // list such as ["osd", "notifications", "menu", "dock"] to leave one out.
  readonly property string companions: {
    var value = root.source ? root.source.companions : undefined
    if (value === false) return "off"
    if (!Settings.isList(value)) return "on"
    var names = []
    for (var i = 0; i < value.length; i++) {
      var name = String(value[i])
      if (/^[a-z]+$/.test(name)) names.push(name)
    }
    return names.length ? names.join(",") : "off"
  }
  readonly property bool flushWindows: !root.source || root.source.flushWindows !== false
  readonly property bool autoUpdate: !!root.source && root.source.autoUpdate === true
  // "on", "off" or "unset" (style/Settings.js).
  readonly property string lockScreen: Settings.lockSetting(root.source)

  // Where bundle/ and companions/ are, and the plugin's own folder:
  // the same place unless the code sits in a subfolder of it.
  readonly property string codeDir: decodeURIComponent(String(Qt.resolvedUrl("..")).replace(/^[a-z][a-z0-9+.-]*:\/\//i, "")).replace(/\/+$/, "")
  readonly property string pluginDir: {
    var marker = "/" + root.pluginId
    var at = root.pluginId ? root.codeDir.lastIndexOf(marker) : -1
    if (at === -1) return root.codeDir
    var end = at + marker.length
    return end === root.codeDir.length || root.codeDir.charAt(end) === "/" ? root.codeDir.substring(0, end) : root.codeDir
  }
  readonly property string shellConfigPath: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
  readonly property string menuPath: Quickshell.env("HOME") + "/.config/omarchy/extensions/omarchy-menu.jsonc"

  function sync() {
    if (!root.pluginId) return
    if (enter.running) {
      again.restart()
      return
    }
    enter.command = ["bash", root.codeDir + "/bundle/sync.sh", "enter", root.pluginDir, root.codeDir,
      root.companions, root.pluginId, root.autoUpdate ? "on" : "off",
      root.lockScreen === "unset" ? "" : root.lockScreen]
    enter.running = true
  }

  // The settings arrive a moment after the frame is made, so nothing is done
  // on the defaults first: the first run waits for them to settle.
  onPluginIdChanged: settle.restart()
  onCompanionsChanged: settle.restart()
  onFlushWindowsChanged: settle.restart()
  onAutoUpdateChanged: settle.restart()
  onLockScreenChanged: settle.restart()
  Component.onCompleted: settle.restart()

  Timer {
    id: settle

    interval: 150
    onTriggered: {
      root.sync()
      root.syncWindows()
    }
  }

  // Kept in memory: by the time the frame is unloaded the file may be gone.
  FileView {
    id: script

    path: root.codeDir + "/bundle/sync.sh"
    blockLoading: true
  }

  Process {
    id: enter

    // What the script asks of the frame, one line each.
    stdout: SplitParser {
      onRead: function(line) {
        if (line === "liminal:keep-lock") root.keepLock()
        else if (line === "liminal:retry") later.restart()
      }
    }
    stderr: SplitParser {
      onRead: function(line) { if (line) console.warn(line) }
    }
  }

  // Liminal's lock screen was in use here before it had a switch, and the
  // script keeps it on: the setting is written, so the switch shows it and
  // can turn it off. Only where nothing is set either way.
  function keepLock() {
    if (root.lockScreen !== "unset") return
    if (!root.shell || typeof root.shell.mutateShellConfig !== "function") return
    root.shell.mutateShellConfig(function(config) {
      Settings.storeLock(config, true)
    })
  }

  // The session was locked, or the lock screen did not say, so the script left
  // it as it was: once more in a while. One timer, so at most one run waits.
  Timer {
    id: later

    interval: 60000
    onTriggered: root.sync()
  }

  Timer {
    id: again

    interval: 2000
    onTriggered: root.sync()
  }

  // ------------------------------------------------------------- windows

  property bool windowsPending: false

  function syncWindows() {
    if (windows.running) {
      root.windowsPending = true
      return
    }
    root.windowsPending = false
    windows.command = ["hyprctl", "repl", Hypr.windowsScript(root.flushWindows)]
    windows.running = true
  }

  Process {
    id: windows

    onExited: if (root.windowsPending) root.syncWindows()
  }

  // A config reload (saving a Hyprland file, a theme switch) puts Hyprland's
  // own gaps back, so they are taken off again after each.
  Connections {
    target: Hyprland

    function onRawEvent(event) {
      if (event.name === "configreloaded") root.syncWindows()
    }
  }

  // Unloaded. The script waits to see whether Liminal is still the bar (a
  // reload, a shell restart) before it undoes anything, so it is also what
  // takes the glass blur rules out of Hyprland and Liminal's rows out of the
  // user's menu file: style/Styles.qml puts both there.
  Component.onDestruction: {
    var text = script.text()
    if (text && root.pluginId)
      Quickshell.execDetached(["bash", "-c", text, "liminal-sync", "leave", root.pluginDir, root.shellConfigPath,
        Hypr.windowsScript(false), root.pluginId,
        Hypr.script(false, Palette.BLUR, Palette.IGNORE_ALPHA_FRAME, Palette.IGNORE_ALPHA_CARD),
        root.menuPath, MenuEntry.SCRIPT])
  }
}
