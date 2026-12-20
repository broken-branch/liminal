// SPDX-License-Identifier: GPL-3.0-only
//
// What the frame draws for its companions: an on-screen display, and panels
// that grow out of its edges behind notifications, a menu and a dock.
// Omarchy's on-screen display, notifications, menu and dock are windows of
// their own and cannot draw into the frame's, so each has a companion plugin
// (companions/, installed by bundle/) that stands in for it, hands its state
// to the frame over the shell's IPC registry, target "liminal-frame", and
// has it drawn as part of the frame:
//
//   osd(payload)          show this OSD; "ok" if the frame took it
//   osdClose()            hide it
//   deckInsets(screen)    where the notifications go on that screen, as
//                         "top,right" in pixels from the screen's edges; ""
//                         while the frame cannot hold them there
//   deck(screen, w, h)    the size of the notifications on that screen now
//   launcherInset(screen) how wide the frame's bottom edge is on that screen,
//                         which the menu stands on; "" while the frame cannot
//                         hold it there
//   launcher(screen, x, y, w, h)
//                         where the menu is on that screen now; no height
//                         takes its panel away
//   bottomPanel(owner, screen, x, y, w, h)
//                         the same for the pickers that share the menu's
//                         place (emojis, reminders, clipboard); owner says
//                         which one is speaking
//
// And it asks one thing of them: when another takes the bottom panel, the one
// that had it is told to close, as giveWay() on its own target
// "liminal-<owner>" ("liminal-menu" for the menu).
//   dockHolds(screen)     "ok" where the frame can hold the dock on that
//                         screen, "yield" while it can but the menu has the
//                         bottom edge, "" where it cannot
//   dock(screen, edge, along, length, depth)
//                         where the dock is on that screen now: the edge it
//                         is on, where its panel starts along that edge and
//                         how long it is (inside the frame), and how far out
//                         of the edge it has come; no length takes the panel
//                         away
//
// The dock is on every screen at once and stays, so the frame also tells it
// when an answer of dockHolds has changed (`frameSync` on the dock's own
// IPC target; not a name ending in Changed, which the registry takes for a
// property's signal and will not call), and when the pointer is on the stretch of the frame's edge it
// hides behind (`edgeHover`).
//
// A caller that gets no answer (the frame is not the bar, or a fullscreen
// window has folded it away) should draw a card of its own instead. The same
// calls work from a terminal:
// `omarchy-shell liminal-frame osd '{"icon":"󰕾","value":40}'`.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import "Launcher.js" as Launcher

Item {
  id: root

  required property var config

  // Screens with a frame on them that is not folded away, by name. Each
  // frame window keeps its own entry.
  property var ready: ({})

  function setReady(screenName, value) {
    var name = String(screenName || "")
    if (!name || ready[name] === value) return
    var next = ({})
    for (var key in ready) next[key] = ready[key]
    if (value) next[name] = true
    else delete next[name]
    ready = next
    notifyDock()
    if (!value) {
      setDock(name, "", 0, 0, 0)
      if (osdScreen === name) osdOpen = false
      if (deckScreen === name) deckHeight = 0
      Launcher.fold(launcherState, name)
      launcherChanged()
    }
    // The menu and the pickers ask whether the frame is showing when the
    // shell's IPC registry changes: one that is open while the frame folds
    // away or comes back asks again, and is Omarchy's own card or the
    // frame's accordingly.
    IpcRegistry.touch()
  }

  function holds(screenName) {
    return ready[String(screenName || "")] === true
  }

  // --- the on-screen display -------------------------------------------------

  property bool osdOpen: false
  property string osdScreen: ""
  property string osdIcon: ""
  property string osdMessage: ""
  property bool osdHasProgress: false
  // 0 to 1.
  property real osdValue: 0

  function showOsd(state) {
    var monitor = Hyprland.focusedMonitor
    var name = monitor ? String(monitor.name) : ""
    if (!holds(name)) {
      osdOpen = false
      return false
    }
    var max = Number(state.max)
    var value = Number(state.value)
    osdHasProgress = state.hasProgress === true && isFinite(value) && isFinite(max) && max > 0
    osdValue = osdHasProgress ? Math.max(0, Math.min(1, value / max)) : 0
    osdIcon = String(state.icon || "").slice(0, 8)
    osdMessage = String(state.message || "").slice(0, 200)
    osdScreen = name
    osdOpen = true
    var duration = Number(state.duration)
    if (!isFinite(duration)) duration = 1200
    if (duration > 0) {
      osdHide.interval = Math.min(duration, 60000)
      osdHide.restart()
    } else {
      osdHide.stop()
    }
    return true
  }

  function closeOsd() {
    osdHide.stop()
    osdOpen = false
  }

  Timer {
    id: osdHide

    onTriggered: root.osdOpen = false
  }

  // --- the notifications -----------------------------------------------------

  // Room between the frame and the cards, and around them inside the panel.
  readonly property real deckPadding: Style.space(10)
  readonly property real deckTop: (config.horizontal ? config.barExtent : config.thickness) + deckPadding

  // The bar's API (bar/BarApi.qml), for the panel a widget has open.
  property var api: null

  // Where the deck starts on a screen: under the frame's top edge, or under
  // the panel a bar widget has open there when that panel is in the corner
  // the deck hangs from. Both are text on the frame's surface with no card
  // behind them, so one over the other could not be read.
  function deckTopFor(screenName) {
    var panel = root.api ? root.api.panelRect : null
    if (!panel || panel.screen !== String(screenName) || !(panel.width > 0) || !(panel.height > 0)) return root.deckTop
    var screens = Quickshell.screens
    var width = 0
    var height = 0
    for (var i = 0; i < screens.length; i++) {
      if (screens[i].name !== panel.screen) continue
      width = screens[i].width
      height = screens[i].height
    }
    var reach = root.deckRight + Math.max(root.deckWidth, 560) + root.deckPadding
    if (width <= 0 || panel.x + panel.width < width - reach) return root.deckTop
    var top = Math.max(root.deckTop, panel.y + panel.height + root.deckPadding)
    // A panel that leaves no room for a card under it keeps the corner.
    return top > height - 200 ? root.deckTop : top
  }
  readonly property real deckRight: config.thickness + deckPadding

  property string deckScreen: ""
  property real deckWidth: 0
  property real deckHeight: 0

  function setDeck(screenName, width, height) {
    var name = String(screenName || "")
    if (!holds(name)) return false
    var w = Number(width)
    var h = Number(height)
    if (!isFinite(w) || !isFinite(h)) return false
    // One deck at a time: an empty report from another screen is not news.
    if (name !== deckScreen && h <= 0) return true
    deckScreen = name
    deckWidth = Math.max(0, Math.min(w, 4000))
    deckHeight = Math.max(0, Math.min(h, 8000))
    return true
  }

  // --- the menu --------------------------------------------------------------

  property string launcherScreen: ""
  property real launcherX: 0
  property real launcherY: 0
  property real launcherWidth: 0
  property real launcherHeight: 0

  // One panel, several that use it: the menu and the pickers. The one that
  // came out last has it. One it was taken from is asked to close; it is
  // still speaking while it slides away, and is not listened to until it
  // says it has gone.
  // The bookkeeping is Launcher.js; these are its state, for the frame to
  // draw from.
  property string launcherOwner: ""
  property var launcherState: Launcher.fresh()

  function launcherChanged() {
    launcherOwner = launcherState.owner
    launcherScreen = launcherState.screen
    launcherX = launcherState.x
    launcherY = launcherState.y
    launcherWidth = launcherState.width
    launcherHeight = launcherState.height
  }

  function giveWay(owner) {
    var heard = false
    try {
      var result = IpcRegistry.call("liminal-" + owner, "giveWay", [])
      heard = !!result && result.ran === true
    } catch (e) {}
    if (!heard) Launcher.unheard(launcherState, owner)
  }

  function setLauncher(screenName, x, y, width, height, owner) {
    var name = String(screenName || "")
    var result = Launcher.report(launcherState, holds(name), String(owner || "menu"), name, x, y, width, height)
    launcherChanged()
    if (result.ask) Qt.callLater(giveWay, result.ask)
    return result.ok
  }

  // --- the dock --------------------------------------------------------------

  // By screen name: { edge, along, length, depth }.
  property var docks: ({})
  // The screen and state of the last edgeHover sent.
  property string dockHoverScreen: ""

  function setDock(screenName, edge, along, length, depth) {
    var name = String(screenName || "")
    if (!name) return false
    var values = [Number(along), Number(length), Number(depth)]
    for (var i = 0; i < values.length; i++) if (!isFinite(values[i])) return false
    var side = String(edge || "")
    var on = values[1] > 0 && ["top", "bottom", "left", "right"].indexOf(side) >= 0
    if (on && !holds(name)) return false
    if (!on && !docks[name]) return true
    var next = ({})
    for (var key in docks) next[key] = docks[key]
    if (on) next[name] = { edge: side, along: Math.max(-8000, Math.min(values[0], 8000)), length: Math.min(values[1], 8000), depth: Math.max(0, Math.min(values[2], 2000)) }
    else delete next[name]
    docks = next
    if (!on && dockHoverScreen === name) dockHoverScreen = ""
    return true
  }

  function callDock(method, args) {
    try { IpcRegistry.call("omarchy.dock", method, args) } catch (e) {}
  }

  function notifyDock() {
    Qt.callLater(callDock, "frameSync", [])
  }

  // Whether the pointer is on the frame's edge where that screen's dock is.
  function dockEdgeHover(screenName, inside) {
    var name = String(screenName || "")
    if (inside) {
      if (dockHoverScreen === name) return
      if (dockHoverScreen) callDock("edgeHover", [dockHoverScreen, "false"])
      dockHoverScreen = name
      callDock("edgeHover", [name, "true"])
    } else if (dockHoverScreen === name) {
      dockHoverScreen = ""
      callDock("edgeHover", [name, "false"])
    }
  }

  // The menu comes out of the bottom edge where the dock is: the dock stands
  // aside for it.
  readonly property string launcherOn: launcherHeight > 0 ? launcherScreen : ""
  onLauncherOnChanged: notifyDock()
  Component.onCompleted: notifyDock()

  ShellIpc {
    target: "liminal-frame"

    function osd(payload: string): string {
      var state = null
      try { state = JSON.parse(payload || "{}") } catch (e) { return "" }
      if (!state || typeof state !== "object") return ""
      return root.showOsd(state) ? "ok" : ""
    }

    function osdClose(): string {
      root.closeOsd()
      return "ok"
    }

    function deckInsets(screen: string): string {
      return root.holds(screen) ? Math.round(root.deckTopFor(screen)) + "," + Math.round(root.deckRight) : ""
    }

    function deck(screen: string, width: real, height: real): string {
      return root.setDeck(screen, width, height) ? "ok" : ""
    }

    function launcherInset(screen: string): string {
      return root.holds(screen) ? String(Math.round(root.config.thickness)) : ""
    }

    function launcher(screen: string, x: real, y: real, width: real, height: real): string {
      return root.setLauncher(screen, x, y, width, height, "menu") ? "ok" : ""
    }

    function bottomPanel(owner: string, screen: string, x: real, y: real, width: real, height: real): string {
      if (!/^[a-z]{1,24}$/.test(owner)) return ""
      return root.setLauncher(screen, x, y, width, height, owner) ? "ok" : ""
    }

    function dockHolds(screen: string): string {
      if (!root.holds(screen)) return ""
      return root.launcherOn === screen ? "yield" : "ok"
    }

    function dock(screen: string, edge: string, along: real, length: real, depth: real): string {
      return root.setDock(screen, edge, along, length, depth) ? "ok" : ""
    }

    function ping(): string { return "ok" }
  }
}
