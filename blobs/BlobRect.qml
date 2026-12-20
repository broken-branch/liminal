// SPDX-License-Identifier: GPL-3.0-only
//
// A rounded rect in a BlobGroup that stretches along its motion and springs
// back: caelestia-shell's BlobRect (plugin/src/Caelestia/Blobs/blobrect.cpp),
// its physics ported line for line to JavaScript. The rect itself draws
// nothing; the group's shader draws every shape.
//
// Give the thing drawn on top of it the same deformation, so content moves
// with its background:
//
//   transform: Matrix4x4 { matrix: background.deformMatrix }
import QtQuick

Item {
  id: root

  // The BlobGroup that draws this rect. Position the rect in the group's
  // coordinates or anywhere under the same window; it is mapped to the group.
  property Item group: null
  property real radius: 0
  // Per-corner radii; negative means `radius`.
  property real topLeftRadius: -1
  property real topRightRadius: -1
  property real bottomLeftRadius: -1
  property real bottomRightRadius: -1

  // Spring constants and how much stretch a pixel per second of speed buys.
  property real stiffness: 200
  property real damping: 16
  property real deformScale: 0.0005

  // Rects this one never blends with, and rects it does not square its
  // corners against.
  property var exclude: []
  property var excludeCorners: []

  // The deformation about the rect's own centre, and about the origin.
  property matrix4x4 deformMatrix
  property matrix4x4 rawDeformMatrix

  // Symmetric 2x2 deformation (identity at rest) and its spring velocities.
  property real dm00: 1
  property real dm01: 0
  property real dm11: 1
  property real vel00: 0
  property real vel01: 0
  property real vel11: 0
  property bool physicsActive: false
  property bool hasPrev: false
  property real prevX: 0
  property real prevY: 0

  property Item registeredGroup: null

  function register() {
    if (registeredGroup === group) return
    if (registeredGroup) registeredGroup.removeShape(root)
    registeredGroup = group
    if (registeredGroup) registeredGroup.addShape(root)
  }

  function touch() {
    if (registeredGroup) registeredGroup.markDirty()
  }

  onGroupChanged: register()
  Component.onCompleted: register()
  Component.onDestruction: if (registeredGroup) registeredGroup.removeShape(root)

  onXChanged: touch()
  onYChanged: touch()
  onWidthChanged: { publish(); touch() }
  onHeightChanged: { publish(); touch() }
  onRadiusChanged: touch()
  onTopLeftRadiusChanged: touch()
  onTopRightRadiusChanged: touch()
  onBottomLeftRadiusChanged: touch()
  onBottomRightRadiusChanged: touch()
  onExcludeChanged: touch()
  onExcludeCornersChanged: touch()

  function excludes(other) {
    return exclude.indexOf(other) !== -1
  }

  function excludesCorners(other) {
    return excludeCorners.indexOf(other) !== -1
  }

  function centre() {
    return registeredGroup ? mapToItem(registeredGroup, width / 2, height / 2) : Qt.point(x + width / 2, y + height / 2)
  }

  function rest() {
    dm00 = 1
    dm01 = 0
    dm11 = 1
    vel00 = 0
    vel01 = 0
    vel11 = 0
    physicsActive = false
    publish()
  }

  function publish() {
    var cx = width / 2
    var cy = height / 2
    rawDeformMatrix = Qt.matrix4x4(dm00, dm01, 0, 0, dm01, dm11, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
    // translate(c) * M * translate(-c)
    deformMatrix = Qt.matrix4x4(
      dm00, dm01, 0, cx - (dm00 * cx + dm01 * cy),
      dm01, dm11, 0, cy - (dm01 * cx + dm11 * cy),
      0, 0, 1, 0,
      0, 0, 0, 1)
  }

  function checkAtRest(speed) {
    var epsilon = 0.002
    if (Math.abs(dm00 - 1) < epsilon && Math.abs(dm01) < epsilon && Math.abs(dm11 - 1) < epsilon
        && Math.abs(vel00) < epsilon && Math.abs(vel01) < epsilon && Math.abs(vel11) < epsilon && speed < 5)
      rest()
  }

  // Advance the spring by dt seconds; called by the group once a frame.
  // Returns whether the rect is still deforming.
  function step(dt, enabled) {
    if (!enabled || deformScale <= 0) {
      if (physicsActive || dm00 !== 1 || dm01 !== 0 || dm11 !== 1) rest()
      hasPrev = false
      return false
    }

    var position = centre()
    if (!hasPrev) {
      prevX = position.x
      prevY = position.y
      hasPrev = true
      return physicsActive
    }

    // A frame too long or too short to take a velocity from.
    if (dt > 0.1 || dt < 0.001) {
      prevX = position.x
      prevY = position.y
      if (physicsActive) checkAtRest(0)
      return physicsActive
    }

    var velX = (position.x - prevX) / dt
    var velY = (position.y - prevY) / dt
    prevX = position.x
    prevY = position.y
    var speed = Math.sqrt(velX * velX + velY * velY)

    if (!physicsActive) {
      if (speed < 5) return false
      physicsActive = true
    }

    // Target deformation from the velocity: R(a) * diag(stretch, 1/stretch) * R(a)^T
    var maxStretch = 0.35
    var target00 = 1
    var target01 = 0
    var target11 = 1
    if (speed > 5) {
      var stretch = 1 + Math.min(speed * deformScale, maxStretch)
      var compress = 1 / stretch
      var cosA = velX / speed
      var sinA = velY / speed
      target00 = stretch * cosA * cosA + compress * sinA * sinA
      target01 = (stretch - compress) * cosA * sinA
      target11 = stretch * sinA * sinA + compress * cosA * cosA
    }

    // Underdamped spring on each component, with the damping integrated
    // implicitly so a slow frame cannot inject energy.
    var invDamp = 1 / (1 + damping * dt)
    vel00 = (vel00 - stiffness * (dm00 - target00) * dt) * invDamp
    dm00 += vel00 * dt
    vel01 = (vel01 - stiffness * (dm01 - target01) * dt) * invDamp
    dm01 += vel01 * dt
    vel11 = (vel11 - stiffness * (dm11 - target11) * dt) * invDamp
    dm11 += vel11 * dt
    publish()

    checkAtRest(speed)

    // Snap once the deformation is too small to see (BlobRect::updatePolish).
    if (physicsActive) {
      var delta = Math.abs(dm00 - 1) + Math.abs(dm01) + Math.abs(dm11 - 1)
      var velocity = Math.abs(vel00) + Math.abs(vel01) + Math.abs(vel11)
      if (delta < 0.004 && velocity < 0.05) rest()
    }
    return physicsActive
  }

  // What the shader needs for this rect (BlobShape::writeRectData), in the
  // group's coordinates. Radii are in the order tr, br, bl, tl.
  function rectData() {
    var position = centre()
    var hw = width / 2
    var hh = height / 2
    var maxRadius = Math.min(width, height) / 2
    var base = Math.min(radius, maxRadius)

    var det = dm00 * dm11 - dm01 * dm01
    var invDet = Math.abs(det) > 1e-6 ? 1 / det : 1
    var halfTrace = 0.5 * (dm00 + dm11)
    var halfDiff = 0.5 * (dm00 - dm11)

    return {
      cx: position.x,
      cy: position.y,
      hw: hw,
      hh: hh,
      radius: [
        Math.min(topRightRadius >= 0 ? topRightRadius : base, maxRadius),
        Math.min(bottomRightRadius >= 0 ? bottomRightRadius : base, maxRadius),
        Math.min(bottomLeftRadius >= 0 ? bottomLeftRadius : base, maxRadius),
        Math.min(topLeftRadius >= 0 ? topLeftRadius : base, maxRadius)
      ],
      mask: 0,
      offsetX: 0,
      offsetY: 0,
      inv: [dm11 * invDet, -dm01 * invDet, -dm01 * invDet, dm00 * invDet],
      minEig: halfTrace - Math.sqrt(halfDiff * halfDiff + dm01 * dm01),
      screenHalfX: Math.abs(dm00) * hw + Math.abs(dm01) * hh,
      screenHalfY: Math.abs(dm01) * hw + Math.abs(dm11) * hh
    }
  }
}
