// SPDX-License-Identifier: GPL-3.0-only
//
// A layout entry of type "command": a label printed by a shell command run on
// an interval, as plain text or Waybar-style JSON, with commands for clicks.
// The built-in bar's CustomCommandModule, which is internal to its Bar.qml,
// adapted here from Omarchy 4.6.3 (MIT: see LICENSE.omarchy).
import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui

WidgetButton {
  id: root

  property var entry: null
  property string moduleName: ""
  property var settings: ({})
  property string outputText: ""
  property string outputTooltip: ""
  property bool outputActive: false

  function setting(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }

  function update(raw) {
    var data = Util.parseModuleJson(raw)
    var klass = data.class || data.alt || ""
    outputText = String(data.text || String(raw || "").trim()).slice(0, 64)
    outputTooltip = String(data.tooltip || setting("tooltip", "")).slice(0, 400)
    outputActive = klass === "active" || (Array.isArray(klass) && klass.indexOf("active") !== -1)
  }

  text: outputText || String(setting("text", ""))
  tooltipText: outputTooltip || String(setting("tooltip", ""))
  active: outputActive
  keepSpace: setting("keepSpace", false) === true
  fontSize: Number(setting("fontSize", 12))

  onPressed: function(button) {
    var key = button === Qt.RightButton ? "onRightClick" : button === Qt.MiddleButton ? "onMiddleClick" : "onClick"
    var command = String(setting(key, ""))
    if (command && root.bar) root.bar.run(command)
  }

  Process {
    id: proc

    command: ["bash", "-lc", String(root.setting("exec", ""))]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.update(text)
    }
  }

  Timer {
    interval: Math.max(1, Number(root.setting("interval", 5))) * 1000
    running: String(root.setting("exec", "")) !== ""
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!proc.running) proc.running = true
  }
}
