// SPDX-License-Identifier: GPL-3.0-only
//
// What Omarchy's bar widgets know as `bar`: the part of the built-in bar's
// root (shell/plugins/bar/Bar.qml) that widgets, PopupCard and KeyboardPanel
// reach for, so the widgets the shell ships can sit on the frame's bar
// unchanged. One for the whole plugin, shared by every screen's bar, as the
// built-in bar's root is. Adapted from Omarchy 4.6.3 (MIT: see
// LICENSE.omarchy).
//
// It holds no layout engine: no dragging widgets along the bar or the bar to
// another edge. The layout is read from shell.json's bar.layout, the edge
// from the frame's own settings.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons

Item {
  id: api

  // Frame.qml's root: shell, barConfig, barWidgetRegistry.
  required property var frame
  required property var config

  readonly property var shell: frame.shell
  readonly property var registry: frame.barWidgetRegistry
  readonly property var layoutConfig: {
    var layout = frame.barConfig ? frame.barConfig.layout : null
    return layout && typeof layout === "object" ? layout : ({})
  }

  // --- what widgets read -------------------------------------------------

  property color foreground: Commons.Color.bar.text
  readonly property color barForeground: foreground
  readonly property color themeForeground: foreground
  readonly property color background: Commons.Color.bar.background
  readonly property color urgent: Commons.Color.bar.active
  readonly property string fontFamily: Style.font.family
  readonly property string position: config.edge
  readonly property bool vertical: !config.horizontal
  // A widget is as wide as a vertical bar and as tall as a horizontal one, so
  // this is the bar's content column or row. Panels ask barSizeFor() instead,
  // which is the whole bar, and place themselves past its edge.
  readonly property int barSize: Math.round(config.barInner)
  readonly property bool barHidden: config.barHidden
  readonly property bool sessionLocked: !!(shell && shell.sessionLocked)
  readonly property bool transparent: false
  readonly property bool foregroundAnimationEnabled: true
  readonly property bool traySectionDragActive: false
  readonly property bool traySectionPopoutOpen: {
    if (!activePopout) return false
    for (var i = 0; i < slots.length; i++)
      if (slots[i] && slots[i].region === "tray" && slots[i].item === activePopout) return true
    return false
  }
  readonly property int iconSlot: Style.bar.iconSlot
  readonly property int statusSlot: Style.bar.statusSlot
  readonly property int iconSize: Style.bar.iconSize
  readonly property int iconCanvas: Style.bar.iconCanvas
  readonly property int iconFont: Style.bar.iconFont
  readonly property int sizeHorizontal: Style.bar.sizeHorizontal

  Behavior on foreground {
    ColorAnimation { duration: Style.duration(200) }
  }

  function barSizeFor(screenName) {
    return Math.round(config.barExtent)
  }

  function run(command) {
    if (command) Util.execDetached(command)
  }

  // The built-in bar hides its centre widgets under a hovered neighbour; the
  // frame's bar never does, so there is nothing to hold back.
  function setCenterHoverRevealSuppressed(value) {}

  // --- the widgets on the bar --------------------------------------------

  // Every WidgetSlot, on every screen.
  property var slots: []

  function registerSlot(slot) {
    if (slots.indexOf(slot) !== -1) return
    slots = slots.concat([slot])
  }

  function unregisterSlot(slot) {
    slots = slots.filter(function(other) { return other !== slot })
    // A widget that goes while its panel is open takes the panel with it,
    // and an object that is destroyed says nothing: look again.
    Qt.callLater(function() { api.panelRevision++ })
  }

  // Switching to the frame from another bar (`omarchy plugin enable` on this plugin
  // while Omarchy's bar is up), the shell can hand over a registry that
  // lists every widget with no component, and leave it so until its next
  // plugin scan. A widget on the bar that is still without one a moment after
  // its slot appeared asks for that scan: twice at most for one registry, so
  // a widget that cannot load is not asked after for ever.
  property int rescansAsked: 0

  onRegistryChanged: rescansAsked = 0
  onSlotsChanged: componentCheck.restart()

  function slotLacksComponent(slot) {
    if (!slot || slot.customType || !registry || !registry.widgets) return false
    var registered = registry.widgets[slot.registryId]
    return !!registered && !registered.component
  }

  Timer {
    id: componentCheck

    interval: 1500
    onTriggered: {
      if (api.rescansAsked >= 2 || !api.slots.some(api.slotLacksComponent)) return
      api.rescansAsked++
      Quickshell.execDetached(["omarchy-shell", "-q", "shell", "rescanPlugins"])
      restart()
    }
  }

  function moduleWidgets(pluginId) {
    var id = String(pluginId || "")
    var items = []
    if (!id) return items
    for (var i = 0; i < slots.length; i++)
      if (slots[i] && slots[i].item && slots[i].moduleName === id) items.push(slots[i].item)
    return items
  }

  function targetWindow(target) {
    return target && target.QsWindow ? target.QsWindow.window : null
  }

  function targetBelongsToWindow(target, window) {
    return !!target && !!window && targetWindow(target) === window
  }

  function isInside(target, ancestor) {
    for (var item = target; item; item = item.parent)
      if (item === ancestor) return true
    return false
  }

  function slotOf(owner) {
    for (var i = 0; i < slots.length; i++)
      if (slots[i] && slots[i].item === owner) return slots[i]
    return null
  }

  function isPanel(item) {
    return !!item && typeof item.open === "function" && typeof item.close === "function" && item.opened !== undefined
  }

  // The centre's three sections count as one when stepping between panels.
  function navigationRegions(region) {
    return region === "centerBegin" || region === "center" || region === "centerEnd"
      ? ["centerBegin", "center", "centerEnd"] : [region]
  }

  // The panels of a region in bar order, on one window or on all of them.
  function panelSlots(region, window) {
    var regions = navigationRegions(region)
    var found = []
    for (var r = 0; r < regions.length; r++) {
      var inRegion = slots.filter(function(slot) {
        return slot && slot.region === regions[r] && slot.shown && isPanel(slot.item)
          && (!window || targetWindow(slot) === window)
      })
      inRegion.sort(function(a, b) { return a.order - b.order })
      found = found.concat(inRegion)
    }
    return found
  }

  function panelWidgetIdAt(region, index) {
    var screen = focusedScreenName()
    var found = panelSlots(String(region || ""), null).filter(function(slot) {
      return !screen || slot.screenName === screen
    })
    var slot = found[Math.round(Number(index)) - 1]
    return slot ? slot.moduleName : ""
  }

  function switchPanelFrom(owner, direction) {
    var current = slotOf(owner)
    if (!current) return false
    var found = panelSlots(current.region, targetWindow(current))
    var index = found.indexOf(current)
    if (found.length < 2 || index < 0) return false
    var next = found[(index + (direction < 0 ? -1 : 1) + found.length) % found.length]
    if (!next || next.item === owner) return false
    next.item.open()
    return true
  }

  function focusedScreenName() {
    var monitor = Hyprland.focusedMonitor
    return monitor ? String(monitor.name || "") : ""
  }

  // The live widget a hotkey or `omarchy-shell shell summon` acts on: an open
  // one first, then the one on the focused screen.
  function findPanelWidget(pluginId) {
    var id = String(pluginId || "")
    if (!id) return null
    var found = slots.filter(function(slot) { return slot && slot.moduleName === id && isPanel(slot.item) })
    var open = found.filter(function(slot) { return slot.item.opened === true })
    if (open.length > 0) found = open
    var screen = focusedScreenName()
    var focused = found.filter(function(slot) { return slot.screenName === screen })
    if (focused.length > 0) found = focused
    var drawn = found.filter(function(slot) { return slot.shown })
    if (drawn.length > 0) found = drawn
    return found.length > 0 ? found[0].item : null
  }

  // --- clicks forwarded from an open panel -------------------------------

  // A KeyboardPanel covers the screen while it is open and hands presses on
  // the bar's strip to the button under them, found in this list.
  property var clickTargets: []

  function registerClickTarget(target) {
    if (!target || clickTargets.indexOf(target) !== -1) return
    clickTargets = clickTargets.concat([target])
  }

  function unregisterClickTarget(target) {
    clickTargets = clickTargets.filter(function(other) { return other !== target })
  }

  // --- one popout at a time ----------------------------------------------

  property var activePopout: null
  property var popoutCard: null

  function requestPopout(owner) {
    if (activePopout === owner) return
    if (activePopout) {
      if ("closeForPopoutSwitch" in activePopout) activePopout.closeForPopoutSwitch()
      else if ("close" in activePopout) activePopout.close()
    }
    activePopout = owner
    clearTooltip()
    adoptPanel(owner)
  }

  function releasePopout(owner) {
    if (activePopout === owner) activePopout = null
  }

  // Everything a widget has open, the one popout or not, as Omarchy's own bar
  // closes them.
  function closePopouts() {
    var popouts = activePopout ? [activePopout] : []
    for (var i = 0; i < slots.length; i++) {
      var widget = slots[i] ? slots[i].item : null
      if (widget && widget.opened === true && popouts.indexOf(widget) === -1) popouts.push(widget)
    }
    for (var j = 0; j < popouts.length; j++) {
      try {
        if (typeof popouts[j].close === "function") popouts[j].close()
      } catch (error) {
        console.warn("liminal: a bar popout did not close:", error)
      }
    }
  }

  function popoutSectionOf(owner) {
    var slot = slotOf(owner)
    return slot ? navigationRegions(slot.region).join(" ") : ""
  }

  // Where the open panel's card is, so the next panel in the same section can
  // start from it and morph (KeyboardPanel does the morphing).
  function notePopoutCard(card) {
    popoutCard = card ? { screen: String(card.screen || ""), section: popoutSectionOf(activePopout),
                          x: Number(card.x) || 0, y: Number(card.y) || 0,
                          width: Number(card.width) || 0, height: Number(card.height) || 0 } : null
  }

  function popoutCardFor(owner) {
    var card = popoutCard
    if (!card || !card.section || card.section !== popoutSectionOf(owner)) return null
    return { screen: card.screen, x: card.x, y: card.y, width: card.width, height: card.height }
  }

  // --- panels on the frame -----------------------------------------------

  // The panel a widget opens when clicked (audio, network, the clock, the
  // tray's drawer) is Omarchy's: a KeyboardPanel, which is a window of its
  // own over the screen, or a PopupCard, a popup of the frame's window. Either
  // draws a card with a background and a border. On the frame the card has
  // neither: the frame draws a panel out of the bar under it instead
  // (drawers/FrameSurface.qml), so what the widget opens is part of the frame
  // as the hover popout is.
  //
  // Omarchy gives a bar no say in how its cards are drawn, so this finds the
  // open panel under the widget that asked for the popout and clears its
  // card's surface there. Where that does not work (a later Omarchy builds its
  // panels differently) nothing is found, the card keeps its own surface and
  // the frame draws no panel under it: Omarchy's card, as before.
  property var framedPanel: null
  property int panelRevision: 0
  // overlays/Overlays.qml, which knows the screens the frame is drawn on.
  property var overlays: null

  function isPanelWindow(object) {
    return !!object && typeof object === "object"
      && ("anchorItem" in object) && ("contentWidth" in object) && ("coordinatorKey" in object) && ("open" in object)
  }

  // The open panel that belongs to `owner`: the owner itself, or a panel
  // among what it holds.
  function findPanel(owner) {
    var queue = [owner]
    var looked = 0
    while (queue.length && looked < 400) {
      var object = queue.shift()
      looked++
      if (!object || typeof object !== "object") continue
      if (isPanelWindow(object)) {
        if (object.open) return object
        continue
      }
      var lists = [object.data]
      for (var l = 0; l < lists.length; l++) {
        var list = lists[l]
        if (!list || typeof list.length !== "number") continue
        for (var i = 0; i < list.length; i++) queue.push(list[i])
      }
      if (("item" in object) && ("sourceComponent" in object)) queue.push(object.item)
    }
    return null
  }

  // The card is the surface a panel's content sits in: up from the first
  // thing the panel holds (its `contentItem` is that list, not a window's).
  function cardOf(panel) {
    var held = panel ? panel.contentItem : null
    var item = held && typeof held.length === "number" && held.length > 0 ? held[0] : null
    for (var up = 0; item && up < 5; up++) {
      if (("borderSpec" in item) && ("shown" in item) && ("color" in item)) return item
      item = item.parent
    }
    return null
  }

  // A fullscreen window folds the frame away and takes it back: the open
  // panel's card follows.
  Connections {
    target: api.overlays
    ignoreUnknownSignals: true

    function onReadyChanged() {
      if (api.activePopout) api.adoptPanel(api.activePopout)
    }
  }

  function screenNameOf(panel) {
    var screen = panel ? (("popupScreen" in panel) ? panel.popupScreen : panel.screen) : null
    return screen ? String(screen.name) : ""
  }

  // The card's own surface back, as Omarchy binds it.
  function releaseCard(panel, card) {
    card.color = Qt.binding(function() { return Commons.Color.popups.background })
    if ("borderSpec" in panel) card.borderSpec = Qt.binding(function() { return panel.borderSpec })
  }

  function adoptPanel(owner) {
    var panel = null
    try {
      panel = findPanel(owner)
      var card = cardOf(panel)
      if (!card) panel = null
      else if (!api.overlays || !api.overlays.holds(screenNameOf(panel))) {
        // No frame on that screen to draw under it (a fullscreen window has
        // folded it away): the card is Omarchy's own again.
        releaseCard(panel, card)
        panel = null
      } else {
        // The border keeps its width, so nothing inside the card moves.
        var spec = card.borderSpec
        var clear = Border.flat("transparent", 0)
        if (spec && spec.widths) clear.widths = spec.widths
        card.color = "transparent"
        card.borderSpec = clear
      }
    } catch (error) {
      console.warn("liminal: could not put the panel on the frame:", error)
      panel = null
    }
    framedPanel = panel
  }

  // Where the open panel's card is on its screen, or nothing.
  readonly property var panelRect: {
    var revision = panelRevision
    var panel = framedPanel
    if (!panel || !activePopout || !panel.open) return null
    if ("cardTarget" in panel) {
      var target = panel.cardTarget
      return { screen: panel.screen ? String(panel.screen.name) : "", x: target.x, y: target.y, width: target.width, height: target.height }
    }
    // A PopupCard: placed in the frame's window, which covers its screen.
    var screen = panel.popupScreen
    return { screen: screen ? String(screen.name) : "", x: panel.anchor.rect.x, y: panel.anchor.rect.y,
             width: panel.implicitWidth, height: panel.implicitHeight }
  }

  // --- tooltips ----------------------------------------------------------

  // The frame shows a tooltip as a popout that slides out of the bar beside
  // the widget (bar/Bar.qml). Few of Omarchy's bar widgets have a tooltip, so
  // a widget with none gets its name: the slot the pointer is over offers a
  // label (hoverSlot), and a tooltip a widget asks for itself goes ahead of
  // it. The first popout waits a moment; while one is out, or was a moment
  // ago, the next shows at once, so it glides along the bar from widget to
  // widget.
  property var widgetTipTarget: null
  property string widgetTipText: ""
  property var hoveredSlot: null

  readonly property var wantedTipTarget: activePopout ? null : (widgetTipTarget || (hoveredSlot && hoveredSlot.label ? hoveredSlot : null))
  readonly property string wantedTipText: !wantedTipTarget ? "" : (widgetTipTarget ? widgetTipText : hoveredSlot.label)

  property var tooltipTarget: null
  property string tooltipText: ""
  readonly property bool tooltipShown: tooltipTarget !== null && tooltipText !== ""

  onWantedTipTargetChanged: updateTooltip()
  onWantedTipTextChanged: updateTooltip()

  function showTooltip(target, text) {
    var value = String(text || "").slice(0, 600)
    if (!target || !value) {
      if (widgetTipTarget === target) hideTooltip(target)
      return
    }
    widgetTipText = value
    widgetTipTarget = target
  }

  function hideTooltip(target) {
    if (widgetTipTarget !== target) return
    widgetTipTarget = null
    widgetTipText = ""
  }

  function hoverSlot(slot, hovered) {
    if (hovered) hoveredSlot = slot
    else if (hoveredSlot === slot) hoveredSlot = null
  }

  function clearTooltip() {
    widgetTipTarget = null
    widgetTipText = ""
    hoveredSlot = null
  }

  function updateTooltip() {
    if (!wantedTipTarget || !wantedTipText) {
      tooltipDelay.stop()
      if (tooltipShown) tooltipWarm.restart()
      tooltipTarget = null
      tooltipText = ""
    } else if (tooltipShown || tooltipWarm.running) {
      tooltipTarget = wantedTipTarget
      tooltipText = wantedTipText
    } else {
      tooltipDelay.restart()
    }
  }

  Timer {
    id: tooltipDelay
    interval: 300
    onTriggered: {
      api.tooltipTarget = api.wantedTipTarget
      api.tooltipText = api.wantedTipText
    }
  }

  Timer {
    id: tooltipWarm
    interval: 500
  }

  // --- what the shell asks of the active bar -----------------------------

  function summonBarWidget(pluginId) {
    var item = findPanelWidget(pluginId)
    if (!item) return false
    item.open()
    return true
  }

  function hideBarWidget(pluginId) {
    var item = findPanelWidget(pluginId)
    if (!item) return false
    item.close()
    return true
  }

  function isBarWidgetOpen(pluginId) {
    var item = findPanelWidget(pluginId)
    return !!item && item.opened === true
  }
}
