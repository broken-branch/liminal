// SPDX-License-Identifier: GPL-3.0-only
//
// Caelestia's modules/lock/Media.qml: what is playing, over its cover, with
// previous, play or pause, and next. A cover is shown only from a local file:
// the lock screen fetches nothing from the network.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Services.Mpris
import qs.Commons
import qs.Commons as Commons

Rectangle {
  id: root

  required property var view

  readonly property var player: {
    var players = Mpris.players.values
    for (var i = 0; i < players.length; i++) if (players[i].isPlaying) return players[i]
    return players.length > 0 ? players[0] : null
  }
  readonly property string artUrl: {
    var url = player ? String(player.trackArtUrl || "") : ""
    return url.indexOf("file://") === 0 ? url : ""
  }

  implicitHeight: layout.implicitHeight + 56
  radius: 28
  color: view.container
  clip: true

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Item {
    anchors.fill: parent
    opacity: cover.status === Image.Ready ? 1 : 0
    layer.enabled: opacity > 0
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: coverMask
    }

    Behavior on opacity { Anim { type: "standardExtraLarge" } }

    Image {
      id: cover

      anchors.fill: parent
      source: root.artUrl
      asynchronous: true
      fillMode: Image.PreserveAspectCrop
      sourceSize.width: 512
      sourceSize.height: 512
    }

    Rectangle {
      anchors.fill: parent
      color: root.view.surface
      opacity: 0.7
    }
  }

  Rectangle {
    id: coverMask

    anchors.fill: parent
    radius: root.radius
    visible: false
    layer.enabled: true
  }

  ColumnLayout {
    id: layout

    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.margins: 28
    spacing: 4

    Text {
      Layout.fillWidth: true
      textFormat: Text.PlainText
      text: root.player ? (String(root.player.trackTitle || "") || strings.t("media.unknownTrack")) : strings.t("media.none")
      color: root.view.primary
      horizontalAlignment: Text.AlignHCenter
      font.family: root.view.fontFamily
      font.pixelSize: Style.font.heading
      font.bold: true
      elide: Text.ElideRight
    }

    Text {
      Layout.fillWidth: true
      textFormat: Text.PlainText
      text: root.player ? (String(root.player.trackArtist || "") || strings.t("media.unknownArtist")) : strings.t("media.noneHint")
      color: root.view.inkSoft
      horizontalAlignment: Text.AlignHCenter
      font.family: root.view.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }

    RowLayout {
      Layout.alignment: Qt.AlignHCenter
      Layout.topMargin: 12
      spacing: 6

      MediaButton {
        glyph: "\u{F04AE}"
        usable: root.player !== null && root.player.canGoPrevious
        onPressed: root.player.previous()
      }

      MediaButton {
        glyph: root.player && root.player.isPlaying ? "\u{F03E4}" : "\u{F040A}"
        usable: root.player !== null && root.player.canTogglePlaying
        lit: root.player !== null && root.player.isPlaying
        implicitWidth: implicitHeight + 40
        onPressed: root.player.togglePlaying()
      }

      MediaButton {
        glyph: "\u{F04AD}"
        usable: root.player !== null && root.player.canGoNext
        onPressed: root.player.next()
      }
    }
  }

  component MediaButton: Rectangle {
    id: button

    required property string glyph
    property bool usable: true
    property bool lit: false

    signal pressed()

    implicitWidth: implicitHeight
    implicitHeight: 40
    // Caelestia's buttons square off as they are pressed.
    radius: mouse.pressed ? 12 : height / 2
    color: lit ? root.view.primary : root.view.containerHigh
    opacity: usable ? 1 : 0.4

    Behavior on radius { Anim { type: "fastSpatial" } }
    Behavior on color { ColorAnimation { duration: Style.duration(200) } }

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: button.glyph
      color: button.lit ? root.view.surface : root.view.ink
      font.family: root.view.fontFamily
      font.pixelSize: 20
    }

    MouseArea {
      id: mouse

      anchors.fill: parent
      enabled: button.usable
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        root.view.host.wakeRequested()
        button.pressed()
      }
    }
  }
}
