// SPDX-License-Identifier: GPL-3.0-only
//
// The frame's settings, with Caelestia's defaults (BorderConfig, the bar's
// innerWidth, RoundingTokens.extraLarge, AppearanceConfig.deformScale). Each
// can be overridden from the `liminal` object of shell.json's `bar` subtree,
// which the shell hands the active bar as barConfig:
//
//   "bar": { "id": "io.github.broken-branch.liminal", "liminal": { "thickness": 12 } }
import QtQuick

QtObject {
  id: root

  // barConfig.liminal, or nothing.
  property var source: ({})

  // A number, or a string holding one. Anything else (null, true, "") would
  // turn into 0 or 1 if asked to, so it is the default instead.
  function number(key, fallback, min, max) {
    var raw = source ? source[key] : undefined
    if (typeof raw !== "number" && !(typeof raw === "string" && raw.trim() !== "")) return fallback
    var value = Number(raw)
    if (!isFinite(value)) return fallback
    return Math.max(min, Math.min(max, value))
  }

  function flag(key, fallback) {
    var value = source ? source[key] : undefined
    return typeof value === "boolean" ? value : fallback
  }

  function string(key, fallback) {
    var value = source ? source[key] : undefined
    return typeof value === "string" ? value.slice(0, 2000) : fallback
  }

  // The edge the bar is on: "top" or "left".
  readonly property string edge: string("edge", "top") === "left" ? "left" : "top"
  readonly property bool horizontal: edge !== "left"
  // Width of the frame on the edges the bar is not on.
  readonly property real thickness: number("thickness", 10, 1, 64)
  // Radius of the frame's inner corners.
  readonly property real rounding: number("rounding", 25, 0, 200)
  // Blend radius where shapes meet: the fillet between a popout and the frame.
  readonly property real smoothing: number("smoothing", 20, 1, 100)
  // Width of a left bar's content column; the bar is this plus padding each
  // side.
  readonly property real barInnerWidth: number("barInnerWidth", 40, 16, 200)
  // Height of a top bar's content row; the bar is this plus 2 px above and
  // below: 26 px, the height of Omarchy's own bar.
  readonly property real barInnerHeight: number("barInnerHeight", 22, 16, 200)
  // Corner radius of a popout.
  readonly property real popoutRounding: number("popoutRounding", 28, 0, 200)
  // Multiplier on how far a moving popout stretches. 0 turns the stretch off.
  readonly property real deformScale: number("deformScale", 1, 0, 10)
  // Soft shadow under the frame and popouts.
  readonly property bool shadow: flag("shadow", true)
  // The frame's own camera-in-use mark on the bar.
  readonly property bool camera: flag("camera", true)
  // The frame's own VPN button on the bar.
  readonly property bool vpn: flag("vpn", true)
  // What a click on it runs. Empty: NordVPN, Tailscale or NetworkManager.
  readonly property string vpnToggle: string("vpnToggle", "")

  // Padding at the bar's two ends, and between its content and its long edges.
  readonly property real barPadding: Math.max(8, thickness)
  readonly property real barCrossPadding: horizontal ? 2 : barPadding
  // The bar across its short side: what its widgets fill, and the whole bar.
  readonly property real barInner: horizontal ? barInnerHeight : barInnerWidth
  readonly property real barSize: barInner + barCrossPadding * 2

  // Omarchy's hide-the-bar toggle (`omarchy toggle bar`, Super + Shift +
  // Space), which Frame.qml reads. A frame has no edge to take away, so the
  // bar's edge thins to the width of the other three and its widgets go.
  property bool barHidden: false
  // How far the bar's edge of the frame reaches in from the screen.
  readonly property real barExtent: barHidden ? thickness : barSize
}
