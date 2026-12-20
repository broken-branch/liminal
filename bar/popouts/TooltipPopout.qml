// SPDX-License-Identifier: GPL-3.0-only
//
// What the bar's popout shows: the tooltip of the widget the pointer is on.
import QtQuick
import qs.Commons
import qs.Commons as Commons

Item {
  id: root

  property string text: ""
  readonly property real padding: Style.space(14)
  readonly property real maxTextWidth: Style.space(320)

  implicitWidth: Math.min(label.implicitWidth, maxTextWidth) + padding * 2
  implicitHeight: label.height + padding * 2

  Text {
    id: label

    x: root.padding
    y: root.padding
    width: Math.min(implicitWidth, root.maxTextWidth)
    textFormat: Text.PlainText
    text: root.text
    wrapMode: Text.Wrap
    maximumLineCount: 12
    elide: Text.ElideRight
    color: Commons.Color.bar.text
    font.family: Style.font.family
    font.pixelSize: Style.font.subtitle
  }
}
