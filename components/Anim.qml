// SPDX-License-Identifier: GPL-3.0-only
//
// Caelestia's components/Anim.qml on Omarchy: a NumberAnimation that takes its
// duration and curve from a named motion token (config/Motion.js). The
// duration goes through Style.duration(), so it is 0 while the user has
// animations turned off.
import QtQuick
import qs.Commons
import "../config/Motion.js" as Motion

NumberAnimation {
  // A key of Motion.types: defaultSpatial, fastEffects, emphasized, ...
  property string type: "defaultSpatial"

  duration: Style.duration(Motion.durationOf(type))
  easing.type: Easing.BezierSpline
  easing.bezierCurve: Motion.curveOf(type)
}
