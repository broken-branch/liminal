// SPDX-License-Identifier: GPL-3.0-only
//
// What the lock's side cards say about the machine: processor, memory and
// disk use, and how long it has been up. One short command every five
// seconds, and only while the lock is on screen.
import QtQuick
import Quickshell.Io

Item {
  id: root

  property bool running: false

  // 0 to 1; -1 until known.
  property real cpu: -1
  property real memory: -1
  property real disk: -1
  property real uptimeSeconds: 0

  property real lastTotal: 0
  property real lastIdle: 0

  function read(text) {
    var lines = String(text || "").split("\n")
    var memTotal = 0
    var memAvailable = 0
    for (var i = 0; i < lines.length && i < 16; i++) {
      var parts = lines[i].trim().split(/\s+/)
      if (parts[0] === "up") {
        var up = Number(parts[1])
        if (isFinite(up)) uptimeSeconds = up
      } else if (parts[0] === "cpu") {
        var total = 0
        for (var j = 1; j < parts.length && j < 9; j++) total += Number(parts[j]) || 0
        var idle = (Number(parts[4]) || 0) + (Number(parts[5]) || 0)
        if (lastTotal > 0 && total > lastTotal)
          cpu = Math.max(0, Math.min(1, 1 - (idle - lastIdle) / (total - lastTotal)))
        lastTotal = total
        lastIdle = idle
      } else if (parts[0] === "MemTotal:") {
        memTotal = Number(parts[1]) || 0
      } else if (parts[0] === "MemAvailable:") {
        memAvailable = Number(parts[1]) || 0
      } else if (parts[0] === "disk") {
        var used = Number(String(parts[1] || "").replace("%", ""))
        if (isFinite(used)) disk = Math.max(0, Math.min(1, used / 100))
      }
    }
    if (memTotal > 0) memory = Math.max(0, Math.min(1, 1 - memAvailable / memTotal))
  }

  onRunningChanged: {
    if (running) {
      lastTotal = 0
      poll.interval = 1000
      if (!probe.running) probe.running = true
    }
  }

  Process {
    id: probe

    command: ["bash", "-c", "echo up $(cut -d' ' -f1 /proc/uptime); head -n1 /proc/stat; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo; echo disk $(df -P / | awk 'END { print $5 }')"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.read(text)
    }
  }

  // The second reading comes a second after the first, so the processor has
  // something to be measured against; then every five.
  Timer {
    id: poll

    interval: 1000
    repeat: true
    running: root.running
    onTriggered: {
      if (!probe.running) probe.running = true
      interval = 5000
    }
  }
}
