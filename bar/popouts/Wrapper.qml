// SPDX-License-Identifier: GPL-3.0-only
//
// Holds the popout the bar is showing and says where on the bar it belongs:
// the state half of Caelestia's modules/bar/popouts/Wrapper.qml. The bar has
// one kind of popout, a widget's tooltip, so it is always loaded; it keeps its
// last text while it slides back in.
import QtQuick
import "../../components"

Item {
  id: root

  // 1 tucked into the bar, 0 fully out; animated by ClipWrapper.
  required property real offsetScale
  property bool horizontal: false

  property string text: ""
  property bool hasCurrent: false
  // Where along the bar, in its coordinates, the popout centres: a y on a
  // left bar, an x on a top one.
  property real currentCenter: 0

  readonly property real nonAnimWidth: tooltip.implicitWidth
  readonly property real nonAnimHeight: tooltip.implicitHeight

  function close() {
    hasCurrent = false
  }

  implicitWidth: nonAnimWidth
  implicitHeight: nonAnimHeight

  // Out, it changes size as the pointer moves to another widget; tucked in,
  // it takes its next size at once.
  Behavior on implicitWidth {
    enabled: root.offsetScale < 1

    Anim {}
  }

  Behavior on implicitHeight {
    enabled: root.offsetScale < 1

    Anim {}
  }

  TooltipPopout {
    id: tooltip

    x: root.horizontal ? (parent.width - width) / 2 : 0
    y: root.horizontal ? 0 : (parent.height - height) / 2
    width: implicitWidth
    height: implicitHeight
    text: root.text
    opacity: root.hasCurrent ? 1 : 0

    Behavior on opacity {
      Anim { type: "defaultEffects" }
    }
  }
}
