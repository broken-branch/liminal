// SPDX-License-Identifier: GPL-3.0-only
//
// Caelestia's motion tokens: the defaults of AnimDurationTokens and AnimCurves
// in caelestia-shell's plugin/src/Caelestia/Config/tokens.hpp. Durations are in
// milliseconds; curves are the control points Qt's Easing.BezierSpline takes.
// Nothing reads a duration from here directly: components/Anim.qml passes each
// through Omarchy's Style.duration() so `omarchy toggle animations` turns them
// off.

.pragma library

var durations = {
  small: 200,
  normal: 400,
  large: 600,
  extraLarge: 1000,
  fastSpatial: 350,
  defaultSpatial: 500,
  slowSpatial: 650,
  fastEffects: 150,
  defaultEffects: 200,
  slowEffects: 300
}

var curves = {
  standard: [0.2, 0, 0, 1, 1, 1],
  standardAccel: [0.3, 0, 1, 1, 1, 1],
  standardDecel: [0, 0, 0, 1, 1, 1],
  emphasized: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1],
  emphasizedAccel: [0.3, 0, 0.8, 0.15, 1, 1],
  emphasizedDecel: [0.05, 0.7, 0.1, 1, 1, 1],
  fastSpatial: [0.42, 1.67, 0.21, 0.9, 1, 1],
  defaultSpatial: [0.38, 1.21, 0.22, 1, 1, 1],
  slowSpatial: [0.39, 1.29, 0.35, 0.98, 1, 1],
  fastEffects: [0.31, 0.94, 0.34, 1, 1, 1],
  defaultEffects: [0.34, 0.8, 0.34, 1, 1, 1],
  slowEffects: [0.34, 0.88, 0.34, 1, 1, 1]
}

// Anim.qml's `type` names, each mapped to its duration and curve, as
// Caelestia's components/Anim.qml pairs them.
var types = {
  standardSmall: ["small", "standard"],
  standard: ["normal", "standard"],
  standardLarge: ["large", "standard"],
  standardExtraLarge: ["extraLarge", "standard"],
  emphasizedSmall: ["small", "emphasized"],
  emphasized: ["normal", "emphasized"],
  emphasizedLarge: ["large", "emphasized"],
  emphasizedExtraLarge: ["extraLarge", "emphasized"],
  fastSpatial: ["fastSpatial", "fastSpatial"],
  defaultSpatial: ["defaultSpatial", "defaultSpatial"],
  slowSpatial: ["slowSpatial", "slowSpatial"],
  fastEffects: ["fastEffects", "fastEffects"],
  defaultEffects: ["defaultEffects", "defaultEffects"],
  slowEffects: ["slowEffects", "slowEffects"]
}

function durationOf(type) {
  var entry = types[type] || types.defaultSpatial
  return durations[entry[0]]
}

function curveOf(type) {
  var entry = types[type] || types.defaultSpatial
  return curves[entry[1]]
}
