// SPDX-License-Identifier: GPL-3.0-only
//
// The battery's charge as a number under the power widget. Omarchy's power
// widget shows its percentage only on a horizontal bar, so on a left bar it
// is drawn here. Nothing on a machine with no battery.
import QtQuick
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons

Item {
  id: root

  property var api: null

  readonly property var device: UPower.displayDevice
  readonly property bool hasBattery: !!device && device.ready && device.isLaptopBattery
  readonly property int percent: hasBattery ? Math.round(device.percentage * 100) : 0

  visible: hasBattery
  implicitHeight: hasBattery ? label.implicitHeight + Style.space(4) : 0

  Text {
    id: label

    anchors.horizontalCenter: parent.horizontalCenter
    textFormat: Text.PlainText
    text: Commons.I18n.formatNumber(root.percent) + "%"
    color: root.api ? root.api.foreground : Commons.Color.bar.text
    opacity: 0.8
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    font.bold: true
  }
}
