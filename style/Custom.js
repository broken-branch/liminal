.pragma library
// SPDX-License-Identifier: GPL-3.0-only

// The Custom style's own settings: a frame colour picked by the user in place
// of the theme's, whether it is glass and how see-through, and the looks kept
// as favourites. Pure functions on plain values, with no Qt in them, so
// tests/logic.test.mjs can run the same file under node.
//
// In shell.json, beside the style (style/Settings.js):
//   "custom":    { "color": "#dedacf", "glass": true, "opacity": 0.7 }
//   "favorites": [ { "color": "#dedacf" }, { "color": "#17212b", "glass": true, "opacity": 0.6 } ]

// How see-through custom glass is until the user says otherwise, and the
// range they can ask for. Below the floor the frame's own pixels would fall
// under the opacity Hyprland blurs behind (Palette.IGNORE_ALPHA_FRAME).
var DEFAULT_OPACITY = 0.65
var MIN_OPACITY = 0.35
var MAX_OPACITY = 1
// The opacities the menu offers, in percent.
var OPACITY_CHOICES = [40, 50, 55, 60, 65, 70, 75, 80, 85, 90]
var MAX_FAVORITES = 12

// "#abc", "abc", "AABBCC" or "#aabbcc", spaces around it or not, as
// "#aabbcc"; "" for anything else.
function parseColor(text) {
  if (typeof text !== "string") return ""
  var match = text.trim().match(/^#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/)
  if (!match) return ""
  var digits = match[1].toLowerCase()
  if (digits.length === 3) digits = digits[0] + digits[0] + digits[1] + digits[1] + digits[2] + digits[2]
  return "#" + digits
}

function clampOpacity(value) {
  return Math.round(Math.max(MIN_OPACITY, Math.min(MAX_OPACITY, value)) * 100) / 100
}

// "55", "55%", "0.55" or ".55" as 0.55, within the range; NaN for anything
// else. A number above 1 is a percentage.
function parseOpacity(text) {
  var match = String(text === undefined || text === null ? "" : text).trim().match(/^(\d{1,3}(?:\.\d+)?|\.\d+)\s*(%?)$/)
  if (!match) return NaN
  var value = Number(match[1])
  if (match[2] === "%" || value > 1) value = value / 100
  if (!(value > 0) || value > 1) return NaN
  return clampOpacity(value)
}

function percent(opacity) {
  return Math.round(opacity * 100)
}

// Any value as { color, glass, opacity }. color is "" until one is picked,
// and the frame is then the theme's own bar colour.
function normalize(value) {
  var source = value && typeof value === "object" && !Array.isArray(value) ? value : ({})
  var opacity = typeof source.opacity === "number" && isFinite(source.opacity) ? clampOpacity(source.opacity) : DEFAULT_OPACITY
  return { color: parseColor(source.color), glass: source.glass === true, opacity: opacity }
}

// What is written to shell.json: only what differs from the defaults, and
// null when nothing does.
function stored(custom) {
  var look = normalize(custom)
  var out = ({})
  if (look.color) out.color = look.color
  if (look.glass) out.glass = true
  if (look.opacity !== DEFAULT_OPACITY) out.opacity = look.opacity
  return Object.keys(out).length ? out : null
}

// Two looks are the same when nobody could tell them apart: the opacity of
// one that is not glass does not count.
function sameLook(a, b) {
  var x = normalize(a)
  var y = normalize(b)
  if (x.color !== y.color || x.glass !== y.glass) return false
  return !x.glass || x.opacity === y.opacity
}

// A favourite as stored: the colour, and the glass with its opacity.
function favoriteOf(custom) {
  var look = normalize(custom)
  if (!look.color) return null
  return look.glass ? { color: look.color, glass: true, opacity: look.opacity } : { color: look.color }
}

function favoriteIndex(list, custom) {
  for (var i = 0; i < list.length; i++) if (sameLook(list[i], custom)) return i
  return -1
}

// Any value as a list of favourites: those with a colour, each look once,
// no more than MAX_FAVORITES.
function normalizeFavorites(value) {
  var out = []
  if (!Array.isArray(value)) return out
  for (var i = 0; i < value.length && out.length < MAX_FAVORITES; i++) {
    var favorite = favoriteOf(value[i])
    if (favorite && favoriteIndex(out, favorite) === -1) out.push(favorite)
  }
  return out
}

// The list with `custom` added at the end. The same list when it is already
// there, has no colour, or the list is full.
function addFavorite(list, custom) {
  var current = normalizeFavorites(list)
  var favorite = favoriteOf(custom)
  if (!favorite || favoriteIndex(current, favorite) !== -1 || current.length >= MAX_FAVORITES) return current
  current.push(favorite)
  return current
}

function removeFavorite(list, index) {
  var current = normalizeFavorites(list)
  if (!(index >= 0 && index < current.length) || Math.floor(index) !== index) return current
  current.splice(index, 1)
  return current
}

// An index given as text ("0", "3"), or -1.
function parseIndex(text) {
  var value = String(text === undefined || text === null ? "" : text).trim()
  return /^\d{1,3}$/.test(value) ? Number(value) : -1
}
