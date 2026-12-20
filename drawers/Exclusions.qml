// SPDX-License-Identifier: GPL-3.0-only
//
// Keeps windows off the frame: Caelestia's modules/drawers/Exclusions.qml. The
// frame window itself reserves nothing (it covers the screen), so four
// invisible one-pixel layer surfaces, one per edge, each reserve that edge's
// thickness. They take no input.
import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
  id: root

  required property var screen
  required property real thickness
  // The bar's edge reserves the bar instead: the top, or else the left.
  required property real barSize
  required property bool horizontal

  ExclusionZone {
    anchors.left: true
    exclusiveZone: Math.round(root.horizontal ? root.thickness : root.barSize)
  }

  ExclusionZone {
    anchors.top: true
    exclusiveZone: Math.round(root.horizontal ? root.barSize : root.thickness)
  }

  ExclusionZone {
    anchors.right: true
  }

  ExclusionZone {
    anchors.bottom: true
  }

  component ExclusionZone: PanelWindow {
    screen: root.screen
    color: "transparent"
    surfaceFormat.opaque: false
    WlrLayershell.namespace: "liminal-exclusion"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: Math.round(root.thickness)
    mask: Region {}
    implicitWidth: 1
    implicitHeight: 1
  }
}
