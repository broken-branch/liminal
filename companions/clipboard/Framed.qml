// SPDX-License-Identifier: GPL-3.0-only
//
// Liminal: what ties one of Omarchy's pickers to the frame. Where the frame
// is showing, the picker's card stands on the frame's bottom edge, on a panel
// the frame draws, and slides up out of it and back, as the menu does
// (Caelestia's modules/launcher/Wrapper.qml). Where the frame is not showing
// (it is not the bar, or a fullscreen window has folded it away) `held` stays
// false and the picker is Omarchy's own card.
//
// The frame is asked, over the shell's IPC registry, how wide its bottom edge
// is on the screen the picker opens on, and is told where the card is every
// time it moves.

import QtQuick
import qs.Commons

Item {
  id: frame
  visible: false

  // Set by the picker: its name to the frame, its OverlayWindow (overlay),
  // its card (surface), and whether it is open.
  property string owner: ""
  property var overlay: null
  property Item surface: null
  property bool wanted: false

  // Another picker, or the menu, has taken the frame's panel: this one closes.
  signal passed()

  // Read by the picker.
  property bool held: false
  property real inset: 0
  // 1 tucked under the frame's bottom edge, 0 fully out.
  property real offsetScale: wanted && held && !!overlay && overlay.contentRevealed ? 0 : 1
  readonly property bool lingering: offsetScale < 1
  readonly property real cardOpacity: Math.max(0, Math.min(1, 1 - offsetScale))

  // Caelestia's default spatial motion (config/Motion.js in the frame).
  Behavior on offsetScale {
    NumberAnimation {
      duration: Style.duration(500)
      easing.type: Easing.BezierSpline
      easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1]
    }
  }

  // The card's height on the frame: its own, where the screen has the room.
  function fit(height) {
    if (!overlay) return height
    return Math.max(0, Math.min(height, overlay.height - inset - Style.space(48)))
  }

  // Where the card's top goes on the frame.
  function rise(height) {
    if (!overlay) return 0
    return overlay.height - inset - height + (height + 5) * offsetScale
  }

  function sync() {
    var screen = overlay ? overlay.targetScreen : null
    if (!screen) return
    var answer = -1
    try {
      var result = IpcRegistry.call("liminal-frame", "launcherInset", [String(screen.name)])
      if (result && result.ran === true && result.output) answer = Number(result.output)
    } catch (e) {}
    held = isFinite(answer) && answer >= 0
    inset = held ? Math.min(answer, 1000) : 0
  }

  // The screen whose frame was last told the card is out, until it is told
  // the card has gone.
  property string reportedScreen: ""
  function tell(screenName, x, y, width, height) {
    try {
      IpcRegistry.call("liminal-frame", "bottomPanel", [frame.owner, String(screenName), Number(x) || 0, Number(y) || 0, Number(width) || 0, Number(height) || 0])
    } catch (e) {}
  }
  function gone() {
    if (!reportedScreen) return
    tell(reportedScreen, 0, 0, 0, 0)
    reportedScreen = ""
  }
  function report() {
    if (!overlay || !surface) return
    var screen = overlay.targetScreen
    if (!(held && offsetScale < 1 && !!screen)) {
      gone()
      return
    }
    // On another screen than the one last told: that one first.
    var name = String(screen.name)
    if (reportedScreen !== name) gone()
    tell(name, surface.x, surface.y, surface.width, surface.height)
    reportedScreen = name
  }

  onOffsetScaleChanged: report()
  onHeldChanged: report()
  Component.onDestruction: gone()

  // The frame took its panel for another and listens to this one again once
  // it has said it is gone. Opened again while still sliding away, it says
  // so at once and starts over.
  property bool gaveWay: false
  onWantedChanged: {
    if (!wanted || !gaveWay) return
    gaveWay = false
    gone()
    report()
  }
  onReportedScreenChanged: if (!reportedScreen) gaveWay = false

  ShellIpc {
    target: frame.owner ? "liminal-" + frame.owner : ""

    function giveWay(): string {
      // With nothing out there is nothing to wait for: said, so the frame
      // does not.
      if (frame.reportedScreen) frame.gaveWay = true
      else frame.tell("", 0, 0, 0, 0)
      if (frame.wanted) frame.passed()
      return "ok"
    }
  }

  Connections {
    target: frame.surface
    function onXChanged() { frame.report() }
    function onYChanged() { frame.report() }
    function onWidthChanged() { frame.report() }
    function onHeightChanged() { frame.report() }
  }
  Connections {
    target: frame.overlay
    function onTargetScreenChanged() { frame.sync(); frame.report() }
  }
  Connections {
    target: IpcRegistry
    function onRevisionChanged() { frame.sync() }
  }
}
