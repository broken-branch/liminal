// SPDX-License-Identifier: GPL-3.0-only
//
// A group of shapes drawn as one liquid surface: the screen frame plus up to
// eight BlobRects, blended where they meet. This is caelestia-shell's
// Caelestia.Blobs (BlobGroup, BlobShape, BlobInvertedRect and BlobMaterial, in
// plugin/src/Caelestia/Blobs) without its C++: one ShaderEffect covering the
// group runs the ported fragment shader, and the per-frame work Caelestia does
// in updatePolish (rect data, exclude masks, corner fill, frame geometry) is
// done here in sync().
//
// BlobRects register themselves through their `group` property. Nothing runs
// while nothing moves: the frame ticker starts when a shape or the frame
// changes and stops once every spring is at rest.
import QtQuick

Item {
  id: group

  property color color: "black"
  // Blend radius between shapes, in pixels.
  property real smoothing: 20
  // Square a rect's corner where it meets a neighbour or the frame, so the
  // junction fills instead of leaving a notch.
  property bool cornerFill: true
  // Whether moving rects stretch. Off, they stay rigid.
  property bool physics: true

  // The frame: everything outside a rounded hole. The borders are how far the
  // hole sits in from each edge of this item. frameMargin extends the frame
  // past the item's edges, which smooths the bulge a closed drawer would
  // otherwise leave (Caelestia gives its BlobInvertedRect margins of -50).
  property bool frame: true
  property real frameMargin: 50
  property real frameRadius: 25
  property real borderLeft: 10
  property real borderRight: 10
  property real borderTop: 10
  property real borderBottom: 10

  readonly property int maxRects: 8
  readonly property alias running: ticker.running

  // Plain arrays, not bound to: sync() reads them every tick.
  property var shapes: []
  property bool dirty: false
  property bool resumed: true
  property int idleTicks: 0

  function addShape(shape) {
    if (!shape || shapes.indexOf(shape) !== -1) return
    shapes.push(shape)
    markDirty()
  }

  function removeShape(shape) {
    var index = shapes.indexOf(shape)
    if (index === -1) return
    shapes.splice(index, 1)
    markDirty()
  }

  function markDirty() {
    dirty = true
    idleTicks = 0
    if (!ticker.running) {
      resumed = true
      ticker.start()
    }
  }

  onSmoothingChanged: markDirty()
  onCornerFillChanged: markDirty()
  onFrameChanged: markDirty()
  onFrameMarginChanged: markDirty()
  onFrameRadiusChanged: markDirty()
  onBorderLeftChanged: markDirty()
  onBorderRightChanged: markDirty()
  onBorderTopChanged: markDirty()
  onBorderBottomChanged: markDirty()
  onWidthChanged: markDirty()
  onHeightChanged: markDirty()
  Component.onCompleted: sync()

  FrameAnimation {
    id: ticker
    onTriggered: group.tick(frameTime)
  }

  // One frame: advance every spring, then hand the shader the new geometry.
  // The first tick after a pause passes no time, so a rect takes its position
  // as the starting point instead of reading the pause as one long frame.
  function tick(frameTime) {
    var dt = resumed ? -1 : frameTime
    resumed = false
    var wasDirty = dirty
    dirty = false

    var active = false
    for (var i = 0; i < shapes.length; i++) {
      if (shapes[i].step(dt, group.physics)) active = true
    }
    sync()

    // A rect being animated marks the group dirty once a frame, so a tick or
    // two without that is not yet rest; stopping at the first would restart
    // the ticker every frame and never measure a velocity.
    if (active || wasDirty || dirty) idleTicks = 0
    else if (++idleTicks >= 3) ticker.stop()
  }

  function sdBox(px, py, cx, cy, hw, hh) {
    var dx = Math.abs(px - cx) - hw
    var dy = Math.abs(py - cy) - hh
    var mx = Math.max(dx, 0)
    var my = Math.max(dy, 0)
    return Math.sqrt(mx * mx + my * my) + Math.min(Math.max(dx, dy), 0)
  }

  function smoothstep(edge0, edge1, x) {
    var t = Math.max(0, Math.min(1, (x - edge0) / (edge1 - edge0)))
    return t * t * (3 - 2 * t)
  }

  // 0 within a blend radius of the neighbour's edge, 1 well outside it or
  // buried deep inside it (BlobShape's cornerFillFactor).
  function cornerFillFactor(sd, k) {
    return Math.max(smoothstep(0, k, sd), smoothstep(0, -k, sd))
  }

  function sync() {
    var k = smoothing

    var live = []
    var data = []
    for (var s = 0; s < shapes.length && live.length < maxRects; s++) {
      var shape = shapes[s]
      if (shape.width <= 0 || shape.height <= 0) continue
      live.push(shape)
      data.push(shape.rectData())
    }
    var count = live.length

    // Bit j of rect i's mask: the pair is never blended.
    for (var i = 0; i < count; i++) {
      var mask = 0
      for (var j = 0; j < count; j++) {
        if (j !== i && (live[i].excludes(live[j]) || live[j].excludes(live[i]))) mask |= (1 << j)
      }
      data[i].mask = mask
    }

    var outerCX = width / 2
    var outerCY = height / 2
    var outerHW = width / 2 + frameMargin
    var outerHH = height / 2 + frameMargin
    var left = borderLeft + frameMargin
    var right = borderRight + frameMargin
    var top = borderTop + frameMargin
    var bottom = borderBottom + frameMargin
    var innerCX = outerCX + (left - right) / 2
    var innerCY = outerCY + (top - bottom) / 2
    var innerHW = outerHW - (left + right) / 2
    var innerHH = outerHH - (top + bottom) / 2

    // Effective corner radii: each corner is squared near a neighbour's edge
    // and near the frame's inner edge, and never below 2px.
    for (var a = 0; a < count; a++) {
      var r = data[a]
      var cornerX = [r.cx + r.hw, r.cx + r.hw, r.cx - r.hw, r.cx - r.hw]
      var cornerY = [r.cy - r.hh, r.cy + r.hh, r.cy + r.hh, r.cy - r.hh]
      var factors = [1, 1, 1, 1]
      if (cornerFill) {
        for (var b = 0; b < count; b++) {
          if (b === a || (r.mask & (1 << b))) continue
          if (live[a].excludesCorners(live[b]) || live[b].excludesCorners(live[a])) continue
          var n = data[b]
          for (var c = 0; c < 4; c++) {
            factors[c] = Math.min(factors[c], cornerFillFactor(sdBox(cornerX[c], cornerY[c], n.cx, n.cy, n.hw, n.hh), k))
          }
        }
        if (frame) {
          for (var d = 0; d < 4; d++) {
            var sd = sdBox(cornerX[d], cornerY[d], innerCX, innerCY, innerHW, innerHH)
            factors[d] = Math.min(factors[d], smoothstep(0, k, -sd))
          }
        }
      }
      for (var e = 0; e < 4; e++) r.radius[e] = Math.max(r.radius[e] * factors[e], 2)
    }

    for (var u = 0; u < count; u++) {
      var q = data[u]
      var name = "r" + u
      effect[name + "a"] = Qt.vector4d(q.cx, q.cy, q.hw, q.hh)
      effect[name + "b"] = Qt.vector4d(q.mask, q.offsetX, q.offsetY, q.minEig)
      effect[name + "c"] = Qt.vector4d(q.inv[0], q.inv[1], q.inv[2], q.inv[3])
      effect[name + "d"] = Qt.vector4d(q.screenHalfX, q.screenHalfY, 0, 0)
      effect[name + "e"] = Qt.vector4d(q.radius[0], q.radius[1], q.radius[2], q.radius[3])
    }
    effect.rectCount = count
    effect.hasInverted = frame ? 1 : 0
    effect.invertedRadius = frameRadius
    effect.invertedOuter = Qt.vector4d(outerCX, outerCY, outerHW, outerHH)
    effect.invertedInner = Qt.vector4d(innerCX, innerCY, innerHW, innerHH)
  }

  ShaderEffect {
    id: effect

    anchors.fill: parent
    fragmentShader: Qt.resolvedUrl("blob.frag.qsb")

    // The shader works in this item's pixels: one pass over the whole group.
    property real paddedX: 0
    property real paddedY: 0
    property real paddedW: width
    property real paddedH: height
    property real smoothFactor: group.smoothing
    // Opaque: the shader multiplies by its own coverage, and whoever uses
    // the group applies the colour's alpha as opacity.
    property color blobColor: Qt.rgba(group.color.r, group.color.g, group.color.b, 1)
    property int rectCount: 0
    property int hasInverted: 0
    property real invertedRadius: 0
    property vector4d invertedOuter
    property vector4d invertedInner
    // Five vec4 per rect, as BlobMaterial packs them: centre and half size;
    // exclude mask, offset and smallest eigenvalue; inverse deform matrix;
    // on-screen half extents; corner radii (tr, br, bl, tl).
    property vector4d r0a
    property vector4d r0b
    property vector4d r0c
    property vector4d r0d
    property vector4d r0e
    property vector4d r1a
    property vector4d r1b
    property vector4d r1c
    property vector4d r1d
    property vector4d r1e
    property vector4d r2a
    property vector4d r2b
    property vector4d r2c
    property vector4d r2d
    property vector4d r2e
    property vector4d r3a
    property vector4d r3b
    property vector4d r3c
    property vector4d r3d
    property vector4d r3e
    property vector4d r4a
    property vector4d r4b
    property vector4d r4c
    property vector4d r4d
    property vector4d r4e
    property vector4d r5a
    property vector4d r5b
    property vector4d r5c
    property vector4d r5d
    property vector4d r5e
    property vector4d r6a
    property vector4d r6b
    property vector4d r6c
    property vector4d r6d
    property vector4d r6e
    property vector4d r7a
    property vector4d r7b
    property vector4d r7c
    property vector4d r7d
    property vector4d r7e
  }
}
