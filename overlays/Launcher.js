.pragma library
// SPDX-License-Identifier: GPL-3.0-only

// Who has the frame's bottom panel. One panel, several that use it: the menu,
// the pickers and the dock's app grid. The one that came out last has it. One
// it was taken from is asked to close; it goes on reporting where its card is
// while it slides away, and is not listened to until it reports that it has
// gone (a height of 0). Kept apart from Overlays.qml so that it can be run
// outside the shell: tests/logic.test.mjs.

function fresh() {
  return { owner: "", screen: "", x: 0, y: 0, width: 0, height: 0, passed: {} }
}

function clamp(value, low, high) {
  return Math.max(low, Math.min(value, high))
}

// One report from `who`: where its card is on `screen`, or that it has gone.
// `held` is whether the frame is showing on that screen. Changes `state` and
// returns { ok, ask }: ok is false when the frame cannot take the card, and
// ask names an owner to be told to close.
function report(state, held, who, screen, x, y, width, height) {
  var values = [Number(x), Number(y), Number(width), Number(height)]
  for (var i = 0; i < values.length; i++) if (!isFinite(values[i])) return { ok: false, ask: "" }
  if (values[3] <= 0 || values[2] <= 0) {
    if (state.passed[who] === true) {
      delete state.passed[who]
      return { ok: true, ask: "" }
    }
    if (screen === state.screen && (who === state.owner || state.owner === "")) {
      state.height = 0
      state.owner = ""
    }
    return { ok: true, ask: "" }
  }
  if (state.passed[who] === true) return { ok: true, ask: "" }
  if (!held) return { ok: false, ask: "" }
  var ask = ""
  if (state.owner !== "" && state.owner !== who && state.height > 0) {
    state.passed[state.owner] = true
    ask = state.owner
  }
  state.owner = who
  state.screen = screen
  state.x = clamp(values[0], -8000, 8000)
  state.y = clamp(values[1], -8000, 8000)
  state.width = Math.min(values[2], 8000)
  state.height = Math.min(values[3], 8000)
  return { ok: true, ask: ask }
}

// An owner that was asked to close and is not there to hear it (its plugin
// was switched off): it will never report that it has gone.
function unheard(state, who) {
  delete state.passed[who]
}

// The frame on `screen` folded away or was taken down.
function fold(state, screen) {
  if (state.screen !== screen) return
  state.height = 0
  state.owner = ""
}
