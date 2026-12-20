// SPDX-License-Identifier: GPL-3.0-only
//
// Everything the frame window draws, as a plain Item so it can also be put in
// an ordinary window and looked at (tests/look.sh): the blob surface (frame
// and popout background in one shader pass), the popout sliding over it, and
// the bar. This is the body of Caelestia's modules/drawers/ContentWindow.qml,
// with Panels.qml and the popout part of Interactions.qml folded in. It also
// draws what the companions hand the frame (overlays/Overlays.qml): the
// on-screen display, and the panels behind the notifications and the menu.
import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Commons as Commons
import "../blobs"
import "../bar"
import "../bar/popouts" as Popouts
import "../components"
import "../overlays"

Item {
  id: root

  required property var config
  // The plugin's BarApi, which the bar's widgets are given as their bar.
  property var api: null
  property var screen: null
  // The frame's Overlays: what the OSD and the notifications are showing.
  property var overlays: null
  readonly property string screenName: screen ? String(screen.name) : ""
  // A fullscreen window covers this screen: the frame folds away.
  property bool fullscreen: false

  readonly property alias bar: bar
  readonly property alias popoutsWrapper: popoutsWrapper
  readonly property alias popouts: popoutsWrapper.content
  readonly property alias blobs: blobs
  readonly property alias popoutBackground: popoutBg
  readonly property alias osd: osd
  readonly property alias deckBackground: deckBg
  readonly property alias panelBackground: panelBg
  readonly property alias launcherBackground: launcherBg
  readonly property alias dockBackground: dockBg

  property real fsTransitionProg: fullscreen ? 1 : 0
  // SDF joins are not exact, so push the borders 2px out when folded away.
  readonly property real sdfBorderOffset: 2 * fsTransitionProg
  readonly property real borderThickness: config.thickness * (1 - fsTransitionProg)
  readonly property real roundingScale: 1 - fsTransitionProg
  readonly property bool horizontal: config.horizontal
  // The frame on the bar's two possible edges: the bar on one, a border on
  // the other.
  readonly property real insetLeft: horizontal ? borderThickness : bar.extent
  readonly property real insetTop: horizontal ? bar.extent : borderThickness
  // How far the drawn surface runs past the right and bottom edges.
  readonly property real overdraw: 2

  property color surfaceColor: Commons.Color.bar.background

  onFullscreenChanged: popouts.close()

  Behavior on fsTransitionProg {
    Anim {}
  }

  Behavior on surfaceColor {
    CAnim {}
  }

  Item {
    // With the shadow on this is drawn through a layer texture, which at a
    // fractional scale (1.5) comes out a pixel short of the window's right and
    // bottom edges and leaves a line of wallpaper there. So it runs a little
    // past those two edges, and the frame's borders make up the difference.
    anchors.fill: parent
    anchors.rightMargin: -root.overdraw
    anchors.bottomMargin: -root.overdraw
    opacity: root.surfaceColor.a
    layer.enabled: root.config.shadow
    layer.effect: MultiEffect {
      shadowEnabled: true
      blurMax: 15
      shadowColor: Qt.rgba(0, 0, 0, Math.max(0, 0.7 * (1 - root.fsTransitionProg)))
    }

    BlobGroup {
      id: blobs

      anchors.fill: parent
      color: root.surfaceColor
      smoothing: root.config.smoothing
      // With animations off the popout jumps; a jump has no speed to stretch by.
      physics: !Style.reduceMotion

      frameRadius: root.config.rounding * root.roundingScale
      borderLeft: root.insetLeft - root.sdfBorderOffset
      borderRight: root.borderThickness - root.sdfBorderOffset + root.overdraw
      borderTop: root.insetTop - root.sdfBorderOffset
      borderBottom: root.borderThickness - root.sdfBorderOffset + root.overdraw
    }

    BlobRect {
      id: popoutBg

      // Longer than the popout, reaching back into the bar, so a stretch
      // along the bar cannot pull it loose from the frame.
      property real extra: 0.2

      group: blobs
      x: root.insetLeft + popoutsWrapper.x + (root.horizontal ? 0 : root.popouts.x - root.popouts.width * extra)
      y: root.insetTop + popoutsWrapper.y + (root.horizontal ? root.popouts.y - root.popouts.height * extra : 0)
      width: root.horizontal ? popoutsWrapper.width : root.popouts.width * (1 + extra)
      height: root.horizontal ? root.popouts.height * (1 + extra) : popoutsWrapper.height
      radius: root.config.popoutRounding
      deformScale: ((root.popouts.hasCurrent ? 0.15 : 0.1) * root.config.deformScale) / 10000
    }

    BlobRect {
      id: osdBg

      // Longer than the OSD, reaching back into the frame's right edge.
      property real extra: 0.2

      group: blobs
      x: root.insetLeft + osd.x + osd.slide
      y: root.insetTop + osd.y
      width: osd.visible ? osd.width * (1 + extra) : 0
      height: osd.height
      radius: root.config.popoutRounding
      deformScale: (0.25 * root.config.deformScale) / 10000
    }

    // The panel under what a bar widget opens when clicked. The card is
    // Omarchy's, in a window of its own above this one, with its surface
    // cleared (bar/BarApi.qml); this grows out of the bar under it, and goes
    // back in where it came out.
    BlobRect {
      id: panelBg

      readonly property var card: root.api && root.api.panelRect && root.api.panelRect.screen === root.screenName
        && root.api.panelRect.width > 0 && root.api.panelRect.height > 0 ? root.api.panelRect : null
      readonly property bool shown: !!card
      // The last card, kept while the panel goes back in.
      property real cardX: 0
      property real cardY: 0
      property real cardWidth: 0
      property real cardHeight: 0
      // Room around the card, and how far the panel reaches back into the bar.
      readonly property real pad: 6
      readonly property real reach: 12
      property real grow: shown ? 1 : 0

      function take() {
        if (!card) return
        cardX = card.x
        cardY = card.y
        cardWidth = card.width
        cardHeight = card.height
      }

      onCardChanged: take()
      Component.onCompleted: take()

      Behavior on grow {
        Anim {}
      }
      // One panel taking over from another glides across; the first comes
      // straight out where its widget is.
      Behavior on cardX {
        enabled: panelBg.grow > 0.5
        Anim {}
      }
      Behavior on cardY {
        enabled: panelBg.grow > 0.5
        Anim {}
      }
      Behavior on cardWidth {
        enabled: panelBg.grow > 0.5
        Anim {}
      }
      Behavior on cardHeight {
        enabled: panelBg.grow > 0.5
        Anim {}
      }

      group: blobs
      x: root.horizontal ? cardX - pad : root.insetLeft - reach
      y: root.horizontal ? root.insetTop - reach : cardY - pad
      width: grow <= 0 ? 0 : root.horizontal ? cardWidth + pad * 2 : (reach + cardX - root.insetLeft + cardWidth + pad) * grow
      height: grow <= 0 ? 0 : root.horizontal ? (reach + cardY - root.insetTop + cardHeight + pad) * grow : cardHeight + pad * 2
      radius: root.config.popoutRounding
      deformScale: 0
    }

    // The panel the notifications sit on. The cards are drawn by the
    // notification service in a window of its own, above this one; it reports
    // where they are and this grows out of the frame's corner behind them. It
    // does not stretch: the cards could not stretch with it.
    BlobRect {
      id: deckBg

      readonly property bool shown: !!root.overlays && root.overlays.deckScreen === root.screenName && root.overlays.deckHeight > 0
      readonly property real pad: root.overlays ? root.overlays.deckPadding : 0
      // The room above and below the cards opens with the first of them.
      readonly property real grow: shown ? Math.min(1, root.overlays.deckHeight / 40) : 0
      // How far it reaches up into the bar.
      readonly property real reach: 12

      group: blobs
      x: shown ? root.width - root.overlays.deckRight - root.overlays.deckWidth - pad : 0
      y: root.insetTop - reach
      width: shown ? root.overlays.deckWidth + pad + root.overlays.deckRight + root.overdraw : 0
      height: shown ? reach + (root.overlays.deckTopFor(root.screenName) - root.insetTop + pad) * grow + root.overlays.deckHeight : 0
      radius: root.config.popoutRounding
      deformScale: 0
    }

    // The panel the menu sits on: Caelestia's launcherBg. The menu is drawn by
    // its own plugin in a window above this one, which has the keyboard; it
    // slides up from behind the bottom edge and reports where it is on every
    // frame, and this follows it, reaching down into the edge. It does not
    // stretch: the menu could not stretch with it.
    BlobRect {
      id: launcherBg

      readonly property bool shown: !!root.overlays && root.overlays.launcherScreen === root.screenName && root.overlays.launcherHeight > 0
      readonly property real topEdge: shown ? Math.min(root.overlays.launcherY, root.height) : root.height

      group: blobs
      x: shown ? root.overlays.launcherX : 0
      y: topEdge
      width: shown ? root.overlays.launcherWidth : 0
      height: shown ? root.height - topEdge + root.overdraw : 0
      radius: root.config.popoutRounding
      deformScale: 0
    }

    // The panel the dock stands on. The dock is drawn by its own plugin in a
    // window above this one; it slides out of the frame's edge (the bottom
    // one, or whichever it is set to) and reports how far out it is on every
    // frame, and this follows it, reaching back into the edge.
    BlobRect {
      id: dockBg

      readonly property var dock: root.overlays && root.overlays.docks && root.overlays.docks[root.screenName] ? root.overlays.docks[root.screenName] : null
      readonly property string edge: dock ? dock.edge : ""
      readonly property real depth: dock ? dock.depth : 0
      // All the way in, the panel is taken away: left inside the edge it
      // would still blend with it and raise a swell there.
      readonly property bool on: !!dock && depth > 0
      readonly property real innerRight: root.width - root.borderThickness
      readonly property real innerBottom: root.height - root.borderThickness
      readonly property bool alongX: edge === "top" || edge === "bottom"

      // Whether a point is on the frame's edge where the dock hides, or a
      // corner's width either side of it.
      function atEdge(x, y) {
        if (!dock) return false
        var reach = root.config.rounding
        var from = (alongX ? root.insetLeft : root.insetTop) + dock.along - reach
        var at = alongX ? x : y
        if (at < from || at > from + dock.length + reach * 2) return false
        if (edge === "bottom") return y >= innerBottom
        if (edge === "top") return y < root.insetTop
        if (edge === "left") return x < root.insetLeft
        return x >= innerRight
      }

      group: blobs
      x: !dock ? 0 : edge === "left" ? 0 : edge === "right" ? innerRight - depth : root.insetLeft + dock.along
      y: !dock ? 0 : edge === "top" ? 0 : edge === "bottom" ? innerBottom - depth : root.insetTop + dock.along
      width: !on || !dock ? 0 : alongX ? dock.length : depth + (edge === "left" ? root.insetLeft : root.borderThickness + root.overdraw)
      height: !on || !dock ? 0 : !alongX ? dock.length : depth + (edge === "top" ? root.insetTop : root.borderThickness + root.overdraw)
      radius: root.config.popoutRounding
      deformScale: (0.15 * root.config.deformScale) / 10000
    }
  }

  // The bar opens the popout itself, with the tooltip of the widget under the
  // pointer; the pointer leaving the bar and the popout closes it. Clicks go
  // to whatever is underneath.
  MouseArea {
    id: interactions

    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.NoButton

    // Over the popout, or the stretch of frame it hangs from.
    function inPopout(x, y) {
      var panel = popoutsWrapper
      var left = root.insetLeft + panel.x
      var top = root.insetTop + panel.y
      var reach = root.config.rounding
      if (root.horizontal) return y < top + panel.height && x >= left - reach && x <= left + panel.width + reach
      return x < left + panel.width && y >= top - reach && y <= top + panel.height + reach
    }

    onPositionChanged: function(event) {
      if (root.fullscreen) return
      var offBar = root.config.barHidden || (root.horizontal ? event.y >= bar.extent : event.x >= bar.extent)
      if (offBar && !inPopout(event.x, event.y)) root.popouts.close()
      if (root.overlays && root.overlays.dockEdgeHover) root.overlays.dockEdgeHover(root.screenName, dockBg.atEdge(event.x, event.y))
    }
    onContainsMouseChanged: {
      if (containsMouse) return
      root.popouts.close()
      if (root.overlays && root.overlays.dockEdgeHover) root.overlays.dockEdgeHover(root.screenName, false)
    }

    Item {
      id: panels

      anchors.fill: parent
      anchors.margins: root.borderThickness
      anchors.leftMargin: root.insetLeft
      anchors.topMargin: root.insetTop

      Popouts.ClipWrapper {
        id: popoutsWrapper

        horizontal: root.horizontal
        borderThickness: root.borderThickness
        deformMatrix: popoutBg.deformMatrix
      }

      OsdWrapper {
        id: osd

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        overlays: root.overlays
        screenName: root.screenName
        deformMatrix: osdBg.deformMatrix
      }
    }

    BarWrapper {
      id: bar

      width: root.horizontal ? parent.width : extent
      height: root.horizontal ? extent : parent.height

      config: root.config
      popouts: root.popouts
      api: root.api
      screen: root.screen
      fullscreen: root.fullscreen
    }
  }
}
