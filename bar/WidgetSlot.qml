// SPDX-License-Identifier: GPL-3.0-only
//
// One widget's place on the bar. It loads the widget its layout entry names
// (a component from the shell's bar-widget registry, a custom QML or command
// module, or one of the frame's own) and hands it what the built-in bar hands
// a widget: the bar, its id, its settings and the edge its section grows from
// (shell/plugins/bar/Bar.qml's WidgetHost, Omarchy 4.6.1, MIT: see
// LICENSE.omarchy, which this is adapted from). A widget that hides itself, as the
// camera does until a camera is in use, takes no room; it grows in and out
// with the frame's motion. On a top bar a widget is as tall as the bar's row
// and as wide as it asks; on a left bar, as wide as the column and as tall as
// it asks.
import QtQuick
import Quickshell
import qs.Commons
import "../components"

Item {
  id: slot

  required property var api
  // The layout entry: an id, or an object with an id and the widget's settings.
  required property var entry
  property string region: ""
  // Position in its region, for stepping between panels in bar order.
  property int order: 0
  property string fixedEdge: "center"
  property var screen: null
  property bool underFullscreen: false
  // What a widget that hosts the tray section (the tray) is given to show
  // inside its drawer. Passed in by the bar, which is what makes the slots.
  property Component traySection: null

  readonly property bool horizontal: !api.vertical
  readonly property string screenName: screen ? String(screen.name || "") : ""
  readonly property string moduleName: {
    if (typeof entry === "string") return entry
    return entry && entry.id !== undefined && entry.id !== null ? String(entry.id) : ""
  }
  readonly property var moduleSettings: {
    var copy = {}
    if (!entry || typeof entry !== "object") return copy
    for (var key in entry) if (key !== "id") copy[key] = entry[key]
    // The power widget has room for the battery's percentage on a top bar,
    // and shows it when told to; the frame asks unless the layout says no.
    if (moduleName === "omarchy.power" && horizontal && copy.showPercentage === undefined) copy.showPercentage = true
    return copy
  }
  readonly property string customType: {
    var type = String(moduleSettings.type || "")
    if (type) return type
    if (moduleSettings.exec) return "command"
    if (moduleSettings.source) return "qml"
    return ""
  }
  readonly property string registryId: Util.canonicalWidgetId(moduleName)
  readonly property var metadata: api.registry ? api.registry.metadataFor(registryId) : null
  readonly property bool firstParty: !!metadata && metadata.firstParty === true
  // Reading `widgets` is what re-runs this when a plugin is enabled, disabled
  // or reloaded.
  readonly property var registryComponent: {
    var widgets = api.registry ? api.registry.widgets : null
    if (customType || !widgets || !widgets[registryId]) return null
    return widgets[registryId].component || null
  }
  // The frame's own widgets, by id.
  readonly property string localSource: {
    if (moduleName === "liminal.vpn") return Qt.resolvedUrl("VpnButton.qml")
    if (moduleName === "liminal.camera") return Qt.resolvedUrl("CameraIndicator.qml")
    if (customType === "command") return Qt.resolvedUrl("CommandWidget.qml")
    if (customType === "qml") {
      var source = String(moduleSettings.source || "")
      var home = String(Quickshell.env("HOME") || "")
      if (source.indexOf("~/") === 0) source = home + source.slice(1)
      if (!source && /^[A-Za-z0-9._-]+$/.test(moduleName)) source = home + "/.config/omarchy/bar/modules/" + moduleName + ".qml"
      return source ? Util.fileUrl(source) : ""
    }
    return ""
  }

  // What the bar's popout says while the pointer is on a widget that has no
  // tooltip of its own: the widget's name, as the shell lists it.
  readonly property string label: {
    if (region === "tray") return ""
    var widget = metadata && metadata.barWidget ? metadata.barWidget : null
    var name = (widget && widget.displayName) || (metadata && (metadata.displayName || metadata.name)) || ""
    if (!name && item && typeof item.popoutLabel === "string") name = item.popoutLabel
    return String(name).slice(0, 80)
  }

  readonly property Item item: registryLoader.item || localLoader.item
  // How much of the bar's length the widget asks for.
  readonly property real itemExtent: !item ? 0 : horizontal ? item.implicitWidth : item.implicitHeight
  readonly property bool shown: !!item && item.visible && itemExtent > 0
  readonly property real liveExtent: itemExtent + (horizontal ? 0 : extras.height)
  // The last extent it had while shown, so it can shrink away from it.
  property real contentExtent: 0
  property real reveal: shown ? 1 : 0

  function measure() {
    if (shown) contentExtent = liveExtent
  }

  onShownChanged: measure()
  onLiveExtentChanged: measure()

  Behavior on reveal {
    Anim { type: "emphasized" }
  }

  implicitWidth: horizontal ? contentExtent * reveal : api.barSize
  implicitHeight: horizontal ? api.barSize : contentExtent * reveal
  width: implicitWidth
  height: implicitHeight
  // Never hidden: a widget inside a hidden slot reads as hidden itself, and
  // could not be seen to come back. Gone, it has no length and is clear.
  opacity: Math.min(1, reveal)
  clip: reveal < 1

  Component.onCompleted: api.registerSlot(slot)
  Component.onDestruction: {
    api.hoverSlot(slot, false)
    api.unregisterSlot(slot)
  }

  HoverHandler {
    enabled: slot.shown
    onHoveredChanged: slot.api.hoverSlot(slot, hovered)
  }

  function injectProps() {
    var target = item
    if (!target) return
    // Ahead of bar: a widget can start laying itself out the moment it has one.
    if ("fixedEdge" in target) target.fixedEdge = fixedEdge
    if ("inTraySection" in target) target.inTraySection = region === "tray"
    if ("entry" in target) target.entry = entry
    if ("bar" in target) target.bar = api
    if ("moduleName" in target) target.moduleName = moduleName
    if ("settings" in target) target.settings = moduleSettings
    if ("underFullscreen" in target && (firstParty || target.acceptsUnderFullscreen === true))
      target.underFullscreen = underFullscreen
  }

  onItemChanged: Qt.callLater(injectProps)
  onModuleSettingsChanged: injectProps()
  onFixedEdgeChanged: injectProps()
  onUnderFullscreenChanged: injectProps()

  Loader {
    id: registryLoader

    active: slot.registryComponent !== null
    sourceComponent: slot.registryComponent
    width: slot.horizontal ? slot.itemExtent : slot.width
    height: slot.horizontal ? slot.height : slot.itemExtent
    onLoaded: {
      slot.injectProps()
      Qt.callLater(slot.injectProps)
    }
  }

  Loader {
    id: localLoader

    active: slot.registryComponent === null && slot.localSource !== ""
    source: active ? slot.localSource : ""
    width: slot.horizontal ? slot.itemExtent : slot.width
    height: slot.horizontal ? slot.height : slot.itemExtent
    onLoaded: {
      slot.injectProps()
      Qt.callLater(slot.injectProps)
    }
  }

  // What the frame adds under a widget on a left bar: the battery percentage,
  // which the power widget only has room for on a horizontal one.
  Loader {
    id: extras

    y: slot.item ? slot.item.implicitHeight : 0
    width: slot.width
    height: item ? item.implicitHeight : 0
    active: slot.moduleName === "omarchy.power" && slot.shown && !slot.horizontal
    source: active ? Qt.resolvedUrl("BatteryLabel.qml") : ""
    onLoaded: item.api = slot.api
  }

  // The tray section's widgets, drawn inside the tray's drawer.
  Loader {
    readonly property Item host: slot.item && slot.region !== "tray" && slot.item.sectionHost ? slot.item.sectionHost : null

    parent: host || slot
    active: !!host && !!slot.traySection
    sourceComponent: slot.traySection
  }
}
