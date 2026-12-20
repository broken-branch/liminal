// SPDX-License-Identifier: GPL-3.0-only
//
// Where the frame window takes input: Caelestia's modules/drawers/Regions.qml.
// The window covers the whole screen, so by default it would swallow every
// click. This region is the screen inside the frame, combined with the window
// by XOR: input lands on the frame and the bar and passes through everywhere
// else. The popout, while it is out, is cut back out of the pass-through area.
import QtQuick
import Quickshell

Region {
  id: root

  required property Item bar
  required property Item popoutsWrapper
  required property var win
  required property real thickness
  required property bool horizontal

  // The frame on the bar's two possible edges: the bar on one, a border on
  // the other.
  readonly property real insetLeft: horizontal ? thickness : bar.extent
  readonly property real insetTop: horizontal ? bar.extent : thickness

  x: insetLeft
  y: insetTop
  width: win.width - insetLeft - thickness
  height: win.height - insetTop - thickness
  intersection: Intersection.Xor

  Region {
    x: root.popoutsWrapper.x + root.insetLeft
    y: root.popoutsWrapper.y + root.insetTop
    width: root.horizontal ? root.popoutsWrapper.width : Math.max(0, root.popoutsWrapper.width * (1 - root.popoutsWrapper.offsetScale))
    height: root.horizontal ? Math.max(0, root.popoutsWrapper.height * (1 - root.popoutsWrapper.offsetScale)) : root.popoutsWrapper.height
    intersection: Intersection.Subtract
  }
}
