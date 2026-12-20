// SPDX-License-Identifier: GPL-3.0-only
//
// The bar: Omarchy's bar widgets, laid out from shell.json's bar.layout and
// set out the way Caelestia sets out its bar, in groups along the frame's top
// edge or down its left one. The groups have no background of their own: the
// widgets sit on the frame's surface, with a gap between one group and the
// next.
//
//                                     top bar    left bar
//   left                              left       top
//   centerBegin, center, centerEnd    middle     middle
//   right                             right      bottom
//   tray                              inside the tray's drawer
//
// The widgets are the shell's own components (WidgetSlot loads them from its
// registry), so their clicks, panels and settings are Omarchy's. The frame
// adds a VPN button and a camera-in-use mark, and shows each widget's tooltip
// as a popout that slides out of the bar beside it.
import QtQuick
import Quickshell
import qs.Commons
import "../components"

Item {
  id: root

  required property var config
  // The popouts Wrapper this bar shows tooltips in.
  required property Item popouts
  // The plugin's BarApi; without one (tests/look.sh) the bar is empty.
  property var api: null
  property var screen: null
  property bool fullscreen: false

  // Widgets that stand alone in a group of their own, as Caelestia's logo,
  // workspaces, clock and power button do.
  readonly property var soloIds: ["omarchy.menu", "io.github.broken-branch.liminal.menu", "omarchy.workspaces", "omarchy.clock", "omarchy.power"]
  readonly property var layout: buildLayout(api ? api.layoutConfig : null, config.vpn, config.camera)
  readonly property bool horizontal: config.horizontal
  // Room at a group's two ends, and between one group and the next. Tighter
  // on a top bar.
  readonly property real groupPadding: Style.space(horizontal ? 4 : 5)
  readonly property real groupSpacing: Style.space(horizontal ? 6 : 8)

  function entryId(entry) {
    if (typeof entry === "string") return entry
    return entry && typeof entry === "object" && entry.id ? String(entry.id) : ""
  }

  // Each region as its groups, each group as widget keys, and the entry behind
  // every key. A key is the widget's id (numbered when an id repeats), so a
  // widget keeps its slot, and what it has loaded, when shell.json is saved.
  function buildLayout(source, withVpn, withCamera) {
    var regions = ["left", "centerBegin", "center", "centerEnd", "right", "tray"]
    var result = { entries: {}, groups: {}, keys: {} }
    var seen = {}
    var placed = {}
    var lists = {}
    for (var r = 0; r < regions.length; r++) {
      var list = source && Array.isArray(source[regions[r]]) ? source[regions[r]].slice(0, 64) : []
      lists[regions[r]] = list.filter(function(entry) { return root.entryId(entry) !== "" })
      for (var i = 0; i < lists[regions[r]].length; i++) placed[root.entryId(lists[regions[r]][i])] = true
    }
    // The frame's own widgets go into the last group unless the layout
    // places them itself: `id` before the first of `before` that is there, or
    // after the last of `after`, or else at the end.
    function add(id, before, after) {
      var right = lists.right
      var at = right.length
      for (var j = right.length - 1; j >= 0; j--) {
        var other = root.entryId(right[j])
        if (before.indexOf(other) !== -1) at = j
      }
      for (j = 0; j < right.length; j++)
        if (after.indexOf(root.entryId(right[j])) !== -1) at = j + 1
      right.splice(at, 0, { id: id })
    }
    if (withCamera && !placed["liminal.camera"]) add("liminal.camera", ["omarchy.keyboard-layout", "omarchy.agents", "omarchy.bluetooth", "omarchy.audio", "omarchy.network", "omarchy.power"], ["omarchy.camera"])
    // Tailscale's widget is a VPN button already.
    if (withVpn && !placed["liminal.vpn"] && !placed["omarchy.tailscale"]) add("liminal.vpn", ["omarchy.network", "omarchy.monitor", "omarchy.power"], [])
    for (r = 0; r < regions.length; r++) {
      var region = regions[r]
      var groups = []
      var keys = []
      var open = null
      for (i = 0; i < lists[region].length; i++) {
        var entry = lists[region][i]
        var entryIdValue = root.entryId(entry)
        seen[entryIdValue] = (seen[entryIdValue] || 0) + 1
        var key = seen[entryIdValue] > 1 ? entryIdValue + "#" + seen[entryIdValue] : entryIdValue
        result.entries[key] = entry
        keys.push(key)
        if (root.soloIds.indexOf(entryIdValue) !== -1) {
          groups.push({ name: region + ":" + key, keys: [key] })
          open = null
        } else {
          if (!open) {
            open = { name: region + ":" + key, keys: [] }
            groups.push(open)
          }
          open.keys.push(key)
        }
      }
      result.groups[region] = groups
      result.keys[region] = keys
    }
    return result
  }

  function groupNames(region) {
    return layout.groups[region].map(function(group) { return group.name })
  }

  function groupKeys(region, name) {
    var groups = layout.groups[region]
    for (var i = 0; i < groups.length; i++) if (groups[i].name === name) return groups[i].keys
    return []
  }

  // --- tooltips as popouts ------------------------------------------------

  readonly property var tipTarget: api && api.tooltipShown && !fullscreen && api.isInside(api.tooltipTarget, root) ? api.tooltipTarget : null
  readonly property string tipText: tipTarget ? api.tooltipText : ""

  function syncTip() {
    if (!tipTarget) {
      popouts.hasCurrent = false
      return
    }
    var centre = tipTarget.mapToItem(root, tipTarget.width / 2, tipTarget.height / 2)
    showPopout(tipText, horizontal ? centre.x : centre.y)
  }

  // `along` is where on the bar the popout centres: an x on a top bar, a y on
  // a left one.
  function showPopout(text, along) {
    popouts.text = text
    popouts.currentCenter = along
    popouts.hasCurrent = true
  }

  onTipTargetChanged: syncTip()
  onTipTextChanged: syncTip()

  // --- the widgets ---------------------------------------------------------

  // Lays its children along the bar: a row on a top bar, a column on a left
  // one.
  component Run: Grid {
    // One binding, not columns and rows both: set one after the other, a
    // switch of edge passes through one column of one row, which Grid warns
    // about. More columns than there are items is a single row.
    columns: root.horizontal ? 1000 : 1
    verticalItemAlignment: Grid.AlignVCenter
    horizontalItemAlignment: Grid.AlignHCenter
  }

  Component {
    id: traySectionComponent

    Run {
      Repeater {
        model: ScriptModel { values: root.layout.keys.tray }

        WidgetSlot {
          required property string modelData
          required property int index

          api: root.api
          entry: root.layout.entries[modelData]
          region: "tray"
          order: index
          fixedEdge: "end"
          screen: root.screen
          underFullscreen: root.fullscreen
        }
      }
    }
  }

  // The groups of one region, one after the other. A group with nothing to
  // show has no length, and is not hidden, for the reason a slot is not
  // (WidgetSlot); so each carries half the gap between groups on either side
  // rather than the run spacing them, and an empty one leaves no gap.
  component Section: Run {
    id: section

    property string region: ""
    property string fixedEdge: "center"

    Repeater {
      model: ScriptModel { values: root.api ? root.groupNames(section.region) : [] }

      Item {
        id: group

        required property string modelData
        readonly property var keys: root.groupKeys(section.region, modelData)
        readonly property real extent: root.horizontal ? slots.width : slots.height
        readonly property bool filled: extent > 0.5
        readonly property real length: filled ? extent + root.groupPadding * 2 + root.groupSpacing : 0

        width: root.horizontal ? length : root.config.barInner
        height: root.horizontal ? root.config.barInner : length

        Run {
          id: slots

          x: root.horizontal ? root.groupSpacing / 2 + root.groupPadding : 0
          y: root.horizontal ? 0 : root.groupSpacing / 2 + root.groupPadding

          Repeater {
            model: ScriptModel { values: group.keys }

            WidgetSlot {
              required property string modelData

              api: root.api
              entry: root.layout.entries[modelData]
              region: section.region
              order: root.layout.keys[section.region].indexOf(modelData)
              fixedEdge: section.fixedEdge
              screen: root.screen
              underFullscreen: root.fullscreen
              traySection: traySectionComponent
            }
          }
        }
      }
    }
  }

  // The bar's length, a section's, and where a section sits: `along` the bar
  // from its start, centred across it.
  readonly property real length: horizontal ? width : height
  readonly property real endInset: config.barPadding - groupSpacing / 2

  function lengthOf(item) { return horizontal ? item.width : item.height }
  function place(item, along) {
    item.x = Qt.binding(function() { return root.horizontal ? along() : (root.width - item.width) / 2 })
    item.y = Qt.binding(function() { return root.horizontal ? (root.height - item.height) / 2 : along() })
  }

  Section {
    id: first

    region: "left"
    fixedEdge: "start"
    Component.onCompleted: root.place(first, function() { return root.endInset })
  }

  // The center section sits on the bar's middle, so a clock alone in it is
  // centred whatever is beside it; centerBegin grows away from it towards the
  // start and centerEnd towards the end, as on Omarchy's bar. The three move
  // off the middle only to stay clear of the groups before and after them.
  Section {
    id: centre

    region: "center"
    Component.onCompleted: root.place(centre, function() {
      var centred = (root.length - root.lengthOf(centre)) / 2
      var floor = root.endInset + root.lengthOf(first) + root.lengthOf(before)
      var ceiling = root.length - root.endInset - root.lengthOf(last) - root.lengthOf(after) - root.lengthOf(centre)
      return Math.max(floor, Math.min(centred, ceiling))
    })
  }

  Section {
    id: before

    region: "centerBegin"
    fixedEdge: "end"
    Component.onCompleted: root.place(before, function() {
      return (root.horizontal ? centre.x : centre.y) - root.lengthOf(before)
    })
  }

  Section {
    id: after

    region: "centerEnd"
    fixedEdge: "start"
    Component.onCompleted: root.place(after, function() {
      return (root.horizontal ? centre.x : centre.y) + root.lengthOf(centre)
    })
  }

  Section {
    id: last

    region: "right"
    fixedEdge: "end"
    Component.onCompleted: root.place(last, function() { return root.length - root.endInset - root.lengthOf(last) })
  }
}
