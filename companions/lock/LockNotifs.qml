// SPDX-License-Identifier: GPL-3.0-only
//
// Caelestia's modules/lock/NotifDock.qml, as far as a lock screen should go:
// which programs have sent notifications since the screen locked, and how
// many each. What they say stays behind the lock.
//
// Read from the files Omarchy's notification service keeps (and its clone,
// Liminal's notifications, in the same format): live.json for those still on
// screen, history.json for those that have left it.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

Rectangle {
  id: root

  required property var view

  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/omarchy/notifications"
  property var liveRows: []
  property var historyRows: []

  function parse(text) {
    var raw = String(text || "")
    if (!raw.trim() || raw.length > 4194304) return []
    try {
      var rows = JSON.parse(raw)
      return Array.isArray(rows) ? rows.slice(0, 500) : []
    } catch (e) {
      return []
    }
  }

  // One entry per program, most recent first.
  readonly property var groups: {
    var since = Number(view.host.lockedSince) / 1000
    var byApp = ({})
    var order = []
    var rows = liveRows.concat(historyRows)
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i]
      if (!row || typeof row !== "object") continue
      var at = Number(row.ts)
      if (!isFinite(at) || at < since) continue
      var app = String(row.app || "").slice(0, 64) || "?"
      if (!byApp[app]) {
        byApp[app] = { app: app, count: 0, latest: 0 }
        order.push(app)
      }
      byApp[app].count += 1
      byApp[app].latest = Math.max(byApp[app].latest, at)
    }
    return order.map(function(app) { return byApp[app] })
      .sort(function(a, b) { return b.latest - a.latest }).slice(0, 12)
  }
  readonly property int total: {
    var sum = 0
    for (var i = 0; i < groups.length; i++) sum += groups[i].count
    return sum
  }

  radius: 12
  bottomRightRadius: 28
  color: view.container

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  FileView {
    path: root.view.host.shown ? root.stateDir + "/live.json" : ""
    watchChanges: true
    printErrors: false
    onLoaded: root.liveRows = root.parse(text())
    onLoadFailed: root.liveRows = []
    onFileChanged: reload()
  }

  FileView {
    path: root.view.host.shown ? root.stateDir + "/history.json" : ""
    watchChanges: true
    printErrors: false
    onLoaded: root.historyRows = root.parse(text())
    onLoadFailed: root.historyRows = []
    onFileChanged: reload()
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: 16
    spacing: 12

    Text {
      Layout.fillWidth: true
      textFormat: Text.PlainText
      text: root.total > 0
        ? strings.tn("notifications.count", root.total).arg(Commons.I18n.formatNumber(root.total))
        : strings.t("notifications.title")
      color: root.view.outline
      font.family: root.view.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.weight: Font.Medium
      elide: Text.ElideRight
    }

    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true
      clip: true

      Column {
        anchors.centerIn: parent
        spacing: 12
        opacity: root.total > 0 ? 0 : 1

        Behavior on opacity { Anim { type: "standardLarge" } }

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          textFormat: Text.PlainText
          text: "\u{F0A91}"
          color: Util.alpha(root.view.ink, 0.25)
          font.family: root.view.fontFamily
          font.pixelSize: 56
        }

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          textFormat: Text.PlainText
          text: strings.t("notifications.none")
          color: Util.alpha(root.view.ink, 0.35)
          font.family: root.view.fontFamily
          font.pixelSize: Style.font.title
          font.weight: Font.Medium
        }
      }

      ListView {
        anchors.fill: parent
        spacing: 8
        interactive: false
        model: root.groups

        delegate: Rectangle {
          required property var modelData

          width: ListView.view.width
          height: 44
          radius: 16
          color: root.view.containerHigh

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10

            Text {
              textFormat: Text.PlainText
              text: "\u{F009A}"
              color: root.view.primary
              font.family: root.view.fontFamily
              font.pixelSize: 18
            }

            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: modelData.app
              color: root.view.ink
              font.family: root.view.fontFamily
              font.pixelSize: Style.font.body
              elide: Text.ElideRight
            }

            Text {
              textFormat: Text.PlainText
              text: Commons.I18n.formatNumber(modelData.count)
              color: root.view.inkSoft
              font.family: root.view.fontFamily
              font.pixelSize: Style.font.body
              font.bold: true
            }
          }
        }
      }
    }
  }
}
