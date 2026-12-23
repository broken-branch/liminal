// SPDX-License-Identifier: GPL-3.0-only
//
// Caelestia's modules/lock/Resources.qml: processor, memory and disk, each a
// shape that fills from the bottom as it is used, with its name under it.
// Caelestia's are Material shapes from a C++ plugin; these are circles. A
// laptop's battery is a fourth: how full it is, and under its name whether it
// is charging.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons

Rectangle {
  id: root

  required property var view
  required property var stats

  readonly property var battery: UPower.displayDevice
  readonly property bool hasBattery: !!battery && battery.isLaptopBattery
  readonly property real batteryLevel: hasBattery ? Math.max(0, Math.min(1, battery.percentage)) : -1
  readonly property bool batteryCharging: hasBattery && battery.state === UPowerDeviceState.Charging
  readonly property bool batteryFull: hasBattery && battery.state === UPowerDeviceState.FullyCharged
  readonly property bool batteryHeld: hasBattery && battery.state === UPowerDeviceState.PendingCharge
  readonly property bool batteryLow: hasBattery && !batteryCharging && !batteryFull && !batteryHeld && batteryLevel <= 0.15
  readonly property string batteryState: batteryCharging ? strings.t("resources.charging")
    : batteryFull ? strings.t("resources.charged")
    : batteryHeld ? strings.t("resources.pluggedIn")
    : strings.t("resources.onBattery")

  // All of them in a row while each circle stays big enough to read; on a
  // narrow card, two to a row, and no bigger than they need to be.
  readonly property int count: hasBattery ? 4 : 3
  readonly property real inner: Math.max(0, width - 32)
  function cell(columns, gap) { return (inner - (columns - 1) * gap) / columns }
  readonly property int gap: cell(count, 16) >= 72 ? 16 : 8
  readonly property int columns: cell(count, gap) >= 48 ? count : 2
  readonly property real circle: Math.floor(columns === count ? cell(columns, gap) : Math.min(cell(columns, gap), 64))

  implicitHeight: layout.implicitHeight + 32
  radius: 28
  color: view.container

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  GridLayout {
    id: layout

    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: 16
    columns: root.columns
    columnSpacing: root.gap
    rowSpacing: 12
    uniformCellWidths: true

    Resource { glyph: "\u{F061A}"; label: strings.t("resources.cpu"); value: root.stats.cpu; tint: root.view.primary }
    Resource { glyph: "\u{F035B}"; label: strings.t("resources.memory"); value: root.stats.memory; tint: root.view.ink }
    Resource { glyph: "\u{F02CA}"; label: strings.t("resources.disk"); value: root.stats.disk; tint: root.view.primary }
    Resource {
      visible: root.hasBattery
      glyph: root.batteryCharging ? "\u{F0084}" : root.batteryLow ? "\u{F0083}" : "\u{F0079}"
      label: strings.t("resources.battery")
      detail: root.batteryState
      value: root.batteryLevel
      tint: root.batteryLow ? root.view.error : root.view.ink
    }
  }

  component Resource: Item {
    id: resource

    required property string glyph
    required property string label
    // A second line under the name: the battery's says whether it is charging.
    property string detail: ""
    required property real value
    required property color tint
    property real shown: Math.max(0, value)

    Layout.fillWidth: true
    Layout.alignment: Qt.AlignTop
    implicitHeight: disc.height + 6 + name.implicitHeight + (state.visible ? state.implicitHeight : 0)

    Behavior on shown { Anim {} }

    Item {
      id: disc

      anchors.horizontalCenter: parent.horizontalCenter
      width: root.circle
      height: root.circle

      Rectangle {
        id: shape

        anchors.fill: parent
        radius: width / 2
        color: root.view.containerHigh
      }

      Item {
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
          maskEnabled: true
          maskSource: mask
        }

        Rectangle {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          height: parent.height * resource.shown
          color: Util.alpha(resource.tint, 0.3)
        }
      }

      Rectangle {
        id: mask

        anchors.fill: parent
        radius: width / 2
        visible: false
        layer.enabled: true
      }

      Column {
        anchors.centerIn: parent
        spacing: -2

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          textFormat: Text.PlainText
          text: resource.glyph
          color: root.view.inkSoft
          font.family: root.view.fontFamily
          font.pixelSize: Math.round(disc.width * 0.22)
        }

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          textFormat: Text.PlainText
          text: resource.value < 0 ? "–" : strings.t("percent").arg(Commons.I18n.formatNumber(Math.round(resource.value * 100)))
          color: resource.tint
          font.family: root.view.fontFamily
          font.pixelSize: Math.round(disc.width * 0.24)
          font.bold: true
        }
      }
    }

    // The name under the circle, shrunk before it is cut short.
    Text {
      id: name

      anchors.top: disc.bottom
      anchors.topMargin: 6
      anchors.left: parent.left
      anchors.right: parent.right
      horizontalAlignment: Text.AlignHCenter
      textFormat: Text.PlainText
      text: resource.label
      color: root.view.ink
      font.family: root.view.fontFamily
      font.pixelSize: Math.round(Math.max(10, Math.min(Style.font.body, root.circle * 0.2)))
      fontSizeMode: Text.HorizontalFit
      minimumPixelSize: 8
      elide: Text.ElideRight
      maximumLineCount: 1
    }

    Text {
      id: state

      anchors.top: name.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      visible: resource.detail !== ""
      horizontalAlignment: Text.AlignHCenter
      textFormat: Text.PlainText
      text: resource.detail
      color: root.view.inkSoft
      font.family: root.view.fontFamily
      font.pixelSize: Math.round(Math.max(9, name.font.pixelSize * 0.85))
      fontSizeMode: Text.HorizontalFit
      minimumPixelSize: 8
      elide: Text.ElideRight
      maximumLineCount: 1
    }
  }
}
