// SPDX-License-Identifier: GPL-3.0-only
//
// Slides the popout out of the bar: Caelestia's
// modules/bar/popouts/ClipWrapper.qml. The wrapper grows from nothing at the
// bar's edge (sideways from a left bar, down from a top one) while its content
// slides in from behind that edge, clipped, so the popout appears to come out
// of the frame. The blob rect behind it
// (FrameSurface's popoutBg) follows the same numbers, which is what merges
// the two.
import QtQuick
import "../../components"

Item {
  id: root

  required property real borderThickness
  // The bar is on the top edge: the popout drops down instead of sideways.
  property bool horizontal: false
  // Applied to the content so it stretches with its background.
  property matrix4x4 deformMatrix

  readonly property alias content: content
  property real offsetScale: content.hasCurrent ? 0 : 1

  visible: width > 0 && height > 0
  clip: true

  implicitWidth: horizontal ? content.implicitWidth : Math.max(0, content.implicitWidth * (1 - offsetScale))
  implicitHeight: horizontal ? Math.max(0, content.implicitHeight * (1 - offsetScale)) : content.implicitHeight

  // Centred on the bar entry it belongs to, kept inside the frame.
  function along(size, room) {
    var off = content.currentCenter - borderThickness - size / 2
    var diff = room - Math.floor(off + size)
    if (diff < 0) return off + diff
    return Math.max(off, 0)
  }

  x: horizontal ? along(content.nonAnimWidth, parent.width) : 0
  y: horizontal ? 0 : along(content.nonAnimHeight, parent.height)

  Behavior on offsetScale {
    Anim {}
  }

  // Only while it is out: a closed popout jumps to where it opens next.
  Behavior on x {
    enabled: root.offsetScale < 1

    Anim {}
  }

  Behavior on y {
    enabled: root.offsetScale < 1

    Anim {}
  }

  Wrapper {
    id: content

    offsetScale: root.offsetScale
    horizontal: root.horizontal

    x: root.horizontal ? (parent.width - width) / 2 : (-implicitWidth - 5) * root.offsetScale
    y: root.horizontal ? (-implicitHeight - 5) * root.offsetScale : (parent.height - height) / 2

    transform: Matrix4x4 {
      matrix: root.deformMatrix
    }
  }
}
