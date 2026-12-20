// SPDX-License-Identifier: GPL-3.0-only
//
// Caelestia's modules/lock/Fetch.qml: a few lines about the system, set as a
// terminal would print them.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons

Rectangle {
  id: root

  required property var view
  required property var stats

  property string osName: ""

  readonly property string uptime: {
    var total = Math.floor(stats.uptimeSeconds / 60)
    var days = Math.floor(total / 1440)
    var hours = Math.floor((total % 1440) / 60)
    var minutes = total % 60
    function part(key, count) { return strings.tn(key, count).arg(Commons.I18n.formatNumber(count)) }
    if (days > 0) return strings.t("uptime.join").arg(part("uptime.days", days)).arg(part("uptime.hours", hours))
    if (hours > 0) return strings.t("uptime.join").arg(part("uptime.hours", hours)).arg(part("uptime.minutes", minutes))
    return part("uptime.minutes", minutes)
  }

  readonly property var lines: {
    var out = []
    var battery = UPower.displayDevice
    var hasBattery = battery && battery.isLaptopBattery
    if (osName) out.push(strings.t("fetch.os").arg(osName))
    out.push(strings.t("fetch.wm").arg("Hyprland"))
    out.push(strings.t("fetch.user").arg(String(Quickshell.env("USER") || "").slice(0, 64)))
    if (stats.uptimeSeconds > 0) out.push(strings.t("fetch.up").arg(uptime))
    if (hasBattery) {
      var charging = battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.FullyCharged
        || battery.state === UPowerDeviceState.PendingCharge
      var percent = Commons.I18n.formatNumber(Math.round(battery.percentage * 100))
      out.push(strings.t(charging ? "fetch.batteryCharging" : "fetch.battery").arg(percent))
    }
    return out
  }

  implicitHeight: layout.implicitHeight + 40
  radius: 12
  color: view.container

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  FileView {
    path: "/etc/os-release"
    printErrors: false
    onLoaded: {
      var match = /^PRETTY_NAME="?([^"\n]*)"?$/m.exec(String(text() || "").slice(0, 8192))
      root.osName = match ? match[1].slice(0, 64) : ""
    }
  }

  ColumnLayout {
    id: layout

    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: 20
    spacing: 8

    RowLayout {
      Layout.fillWidth: true
      spacing: 12

      Rectangle {
        implicitWidth: prompt.implicitWidth + 24
        implicitHeight: prompt.implicitHeight + 12
        radius: 10
        color: root.view.primary

        Text {
          id: prompt

          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: ">"
          color: root.view.surface
          font.family: root.view.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
        }
      }

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: "omarchyfetch.sh"
        color: root.view.ink
        font.family: root.view.fontFamily
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }

      Text {
        textFormat: Text.PlainText
        text: ""
        color: root.view.primary
        font.family: "omarchy"
        font.pixelSize: Style.font.heading * 1.4
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.topMargin: 8
      spacing: 8

      Repeater {
        model: root.lines

        Text {
          required property string modelData

          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: modelData
          color: root.view.ink
          font.family: root.view.fontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }
      }
    }

    // The theme's colours, where Caelestia prints the terminal's.
    RowLayout {
      Layout.alignment: Qt.AlignHCenter
      Layout.topMargin: 8
      spacing: 14

      Repeater {
        model: [Commons.Color.urgent, Commons.Color.warning, Commons.Color.accent, Commons.Color.muted, Commons.Color.foreground]

        Rectangle {
          required property color modelData

          implicitWidth: 22
          implicitHeight: 22
          radius: 8
          color: modelData
        }
      }
    }
  }
}
