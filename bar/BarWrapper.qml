// SPDX-License-Identifier: GPL-3.0-only
//
// The bar's place on the frame's top or left edge: Caelestia's
// modules/bar/BarWrapper.qml for a bar that is always shown. Its extent is
// that edge of the frame, so it folds away with the frame under a fullscreen
// window, and thins to a plain edge when Omarchy's hide-the-bar toggle is on.
import QtQuick
import "../components"

Item {
  id: root

  required property var config
  required property Item popouts
  property var api: null
  property var screen: null
  property bool fullscreen: false

  readonly property bool horizontal: config.horizontal
  // How far the bar reaches in from its edge of the screen.
  property real extent: fullscreen ? 0 : config.barExtent

  // Show a popout with this text at this place along the bar: tests/look.sh.
  function showPopout(text, along) {
    bar.showPopout(text, along)
  }

  clip: true
  visible: extent > 0

  Behavior on extent {
    Anim {}
  }

  // Held against the inner edge, so it slides off the screen as it folds.
  Bar {
    id: bar

    x: root.horizontal ? 0 : root.width - width
    y: root.horizontal ? root.height - height : 0
    width: root.horizontal ? root.width : root.config.barSize
    height: root.horizontal ? root.config.barSize : root.height

    config: root.config
    popouts: root.popouts
    api: root.api
    screen: root.screen
    fullscreen: root.fullscreen

    // Hidden: gone from sight and from the pointer, but still laid out, so a
    // panel summoned by its key still knows which widget it hangs under.
    enabled: !root.config.barHidden
    opacity: root.config.barHidden ? 0 : 1

    Behavior on opacity {
      Anim {}
    }
  }
}
