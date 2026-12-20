// SPDX-License-Identifier: GPL-3.0-only
//
// Slides the on-screen display out of the frame's right edge, halfway down the
// screen: Caelestia's modules/osd/Wrapper.qml and the osdWrapper of its
// Panels.qml. The wrapper stays the size of its content and clips it; the
// content comes in from behind the edge, and the blob rect behind it
// (FrameSurface's osdBg) follows the same numbers.
import QtQuick
import "../components"

Item {
  id: root

  // The frame's Overlays, or nothing (tests/look.sh sets the state itself).
  property var overlays: null
  property string screenName: ""
  // Applied to the content so it stretches with its background.
  property matrix4x4 deformMatrix

  property bool open: !!overlays && overlays.osdOpen && overlays.osdScreen === screenName
  // 1 tucked into the frame, 0 fully out.
  property real offsetScale: open ? 0 : 1
  readonly property alias content: content
  // Where the content is now, across the wrapper.
  readonly property real slide: (content.width + 5) * offsetScale

  // It keeps what it showed while it slides back in.
  property string icon: ""
  property string message: ""
  property bool hasProgress: false
  property real value: 0

  function take() {
    if (!overlays || !open) return
    icon = overlays.osdIcon
    message = overlays.osdMessage
    hasProgress = overlays.osdHasProgress
    value = overlays.osdValue
  }

  onOpenChanged: take()

  Connections {
    target: root.overlays
    ignoreUnknownSignals: true

    function onOsdIconChanged() { root.take() }
    function onOsdMessageChanged() { root.take() }
    function onOsdHasProgressChanged() { root.take() }
    function onOsdValueChanged() { root.take() }
  }

  visible: offsetScale < 1
  clip: true
  implicitWidth: content.implicitWidth
  implicitHeight: content.implicitHeight

  Behavior on offsetScale {
    Anim {}
  }

  // Out, it changes size with what it shows; tucked in, it takes its next
  // size at once.
  Behavior on implicitWidth {
    enabled: root.offsetScale < 1

    Anim {}
  }

  Behavior on implicitHeight {
    enabled: root.offsetScale < 1

    Anim {}
  }

  OsdContent {
    id: content

    x: root.slide
    width: parent.width
    height: parent.height
    icon: root.icon
    message: root.message
    hasProgress: root.hasProgress
    value: root.value
    opacity: 1 - root.offsetScale

    transform: Matrix4x4 {
      matrix: root.deformMatrix
    }
  }
}
