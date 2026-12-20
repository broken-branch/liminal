// SPDX-License-Identifier: GPL-3.0-only
//
// Caelestia's components/CAnim.qml: the colour fade, on the slow effects token.
import QtQuick
import qs.Commons
import "../config/Motion.js" as Motion

ColorAnimation {
  duration: Style.duration(Motion.durationOf("slowEffects"))
  easing.type: Easing.BezierSpline
  easing.bezierCurve: Motion.curveOf("slowEffects")
}
