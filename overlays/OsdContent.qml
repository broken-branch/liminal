// SPDX-License-Identifier: GPL-3.0-only
//
// What the on-screen display shows inside its popout. A level (volume,
// brightness) is Caelestia's filled slider: a tall pill that fills from the
// bottom, the icon riding the top of the fill, the number underneath. Anything
// else Omarchy sends (a mute, a media key, a launch) is its icon beside its
// text. Display only: the OSD takes no input.
import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../components"

Item {
  id: root

  property string icon: ""
  property string message: ""
  property bool hasProgress: false
  // 0 to 1.
  property real value: 0

  readonly property real padding: Style.space(14)
  readonly property real sliderWidth: Style.space(30)
  readonly property real sliderHeight: Style.space(150)
  readonly property real maxMessageWidth: Style.space(260)
  readonly property real iconSize: Style.font.title

  implicitWidth: (hasProgress ? Math.max(sliderWidth, levelLabel.implicitWidth) : messageRow.implicitWidth) + padding * 2
  implicitHeight: (hasProgress ? level.implicitHeight : messageRow.implicitHeight) + padding * 2

  Column {
    id: level

    anchors.centerIn: parent
    visible: root.hasProgress
    spacing: Style.space(8)

    Rectangle {
      id: track

      anchors.horizontalCenter: parent.horizontalCenter
      width: root.sliderWidth
      height: root.sliderHeight
      radius: width / 2
      color: Util.alpha(Commons.Color.bar.text, 0.16)

      // The fill never gets shorter than the handle that carries the icon.
      Rectangle {
        id: fill

        anchors.bottom: parent.bottom
        width: parent.width
        height: track.width + (track.height - track.width) * root.value
        radius: width / 2
        color: Commons.Color.accent

        Behavior on height {
          Anim { type: "fastEffects" }
        }

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          y: (track.width - height) / 2
          textFormat: Text.PlainText
          text: root.icon
          color: Commons.Color.bar.background
          font.family: Style.font.family
          font.pixelSize: root.iconSize
        }
      }
    }

    Text {
      id: levelLabel

      anchors.horizontalCenter: parent.horizontalCenter
      textFormat: Text.PlainText
      text: root.message
      color: Commons.Color.bar.text
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      font.bold: true
    }
  }

  Row {
    id: messageRow

    anchors.centerIn: parent
    visible: !root.hasProgress
    spacing: Style.space(10)

    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: root.icon
      color: Commons.Color.bar.text
      font.family: Style.font.family
      font.pixelSize: Style.font.displayLarge
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      visible: text !== ""
      width: Math.min(implicitWidth, root.maxMessageWidth)
      textFormat: Text.PlainText
      text: root.message
      color: Commons.Color.bar.text
      font.family: Style.font.family
      font.pixelSize: Style.font.title
      font.bold: true
      elide: Text.ElideRight
      maximumLineCount: 1
    }
  }
}
