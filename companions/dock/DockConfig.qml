// SPDX-License-Identifier: GPL-3.0-only
//
// Liminal: the dock's settings, read straight from shell.json. Omarchy's dock is
// handed the whole shell and takes them from its shellConfig; a plugin that
// stands in for it gets a narrower shell with no config in it. So this reads
// the same two files the shell does, by the shell's own rule (shell.qml's
// applyShellConfig): a user shell.json that parses and says version 1 is the
// config, whole; anything else and Omarchy's default one is. `omarchy dock`
// writes the user file, and this follows it as the shell does.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root

  readonly property string userPath: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
  readonly property string defaultsPath: Quickshell.env("OMARCHY_PATH") + "/config/omarchy/shell.json"

  // The `dock` subtree in use, and the one of Omarchy's defaults.
  property var dock: ({})
  property var defaultDock: ({})

  property bool userRead: false
  property bool defaultsRead: false

  function plain(value) {
    return typeof value === "object" && value !== null && !Array.isArray(value)
  }

  function parse(text) {
    var raw = String(text || "").trim()
    if (!raw) return null
    try {
      var parsed = JSON.parse(raw)
      return plain(parsed) && parsed.version === 1 ? parsed : null
    } catch (e) {
      return null
    }
  }

  function apply() {
    if (!userRead || !defaultsRead) return
    var defaults = parse(defaultsFile.text())
    var user = parse(userFile.text())
    var config = user || defaults
    root.defaultDock = defaults && plain(defaults.dock) ? defaults.dock : ({})
    root.dock = config && plain(config.dock) ? config.dock : ({})
  }

  FileView {
    id: defaultsFile
    path: root.defaultsPath
    watchChanges: true
    printErrors: false
    onLoaded: { root.defaultsRead = true; root.apply() }
    onLoadFailed: { root.defaultsRead = true; root.apply() }
    onFileChanged: reload()
  }

  FileView {
    id: userFile
    path: root.userPath
    watchChanges: true
    printErrors: false
    onLoaded: { root.userRead = true; root.apply() }
    onLoadFailed: { root.userRead = true; root.apply() }
    onFileChanged: reload()
  }
}
