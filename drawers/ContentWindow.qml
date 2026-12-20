// SPDX-License-Identifier: GPL-3.0-only
//
// One screen's frame: a transparent layer surface over the whole screen that
// draws the frame, the bar and the popouts, and takes input only where those
// are (Regions). Caelestia's modules/drawers/ContentWindow.qml; what it draws
// is in FrameSurface.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
  id: root

  required property var frameConfig
  required property var barApi
  // The frame's Overlays, told whether this screen's frame can hold the OSD
  // and the notifications: it cannot while a fullscreen window covers it.
  property var overlays: null
  readonly property string screenName: screen ? String(screen.name) : ""

  function report(value) {
    if (overlays && screenName) overlays.setReady(screenName, value)
  }

  onHasFullscreenChanged: report(!hasFullscreen)
  onScreenNameChanged: report(!hasFullscreen)
  Component.onCompleted: report(!hasFullscreen)
  Component.onDestruction: report(false)

  readonly property var monitor: Hyprland.monitorFor(screen)
  // A workspace also reports a maximized window as fullscreen, and that one
  // stays inside the frame: only a real fullscreen window (mode bit 2) folds
  // it away. As Omarchy's bar decides it (BarModel.fullscreenOn).
  readonly property bool hasFullscreen: {
    var workspace = monitor ? monitor.activeWorkspace : null
    if (!workspace || !workspace.hasFullscreen) return false
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i]
      if (!toplevel || !toplevel.workspace || toplevel.workspace.id !== workspace.id) continue
      var ipc = toplevel.lastIpcObject
      if (ipc && (Number(ipc.fullscreen) & 2) !== 0) return true
    }
    return false
  }

  // Hyprland's window snapshot is what says which kind it is; ask for a
  // fresh one when a window enters or leaves fullscreen.
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "fullscreen" || name === "activewindowv2" || name === "moveworkspacev2") {
        Hyprland.refreshToplevels()
        Hyprland.refreshWorkspaces()
      }
    }
  }

  color: "transparent"
  surfaceFormat.opaque: false
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.namespace: "liminal"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

  mask: hasFullscreen ? emptyRegion : regions

  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }

  Region {
    id: emptyRegion
  }

  Regions {
    id: regions

    bar: surface.bar
    popoutsWrapper: surface.popoutsWrapper
    win: root
    thickness: root.frameConfig.thickness
    horizontal: root.frameConfig.horizontal
  }

  FrameSurface {
    id: surface

    anchors.fill: parent
    config: root.frameConfig
    api: root.barApi
    overlays: root.overlays
    screen: root.screen
    fullscreen: root.hasFullscreen
  }
}
