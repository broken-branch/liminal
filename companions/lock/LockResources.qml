// SPDX-License-Identifier: GPL-3.0-only
//
// Caelestia's modules/lock/Resources.qml: processor, memory and disk, each a
// shape that fills from the bottom as it is used. Caelestia's are Material
// shapes from a C++ plugin; these are circles.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons

Rectangle {
  id: root

  required property var view
  required property var stats

  implicitHeight: layout.implicitHeight + 32
  radius: 28
  color: view.container

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  RowLayout {
    id: layout

    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: 16
    spacing: 16

    Resource { glyph: "\u{F061A}"; value: root.stats.cpu; tint: root.view.primary }
    Resource { glyph: "\u{F035B}"; value: root.stats.memory; tint: root.view.ink }
    Resource { glyph: "\u{F02CA}"; value: root.stats.disk; tint: root.view.primary }
  }

  component Resource: Item {
    id: resource

    required property string glyph
    required property real value
    required property color tint
    property real shown: Math.max(0, value)

    Layout.fillWidth: true
    implicitHeight: width

    Behavior on shown { Anim {} }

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
        font.pixelSize: Math.round(resource.width * 0.22)
      }

      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        textFormat: Text.PlainText
        text: resource.value < 0 ? "–" : strings.t("percent").arg(Commons.I18n.formatNumber(Math.round(resource.value * 100)))
        color: resource.tint
        font.family: root.view.fontFamily
        font.pixelSize: Math.round(resource.width * 0.24)
        font.bold: true
      }
    }
  }
}
