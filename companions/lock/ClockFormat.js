.pragma library
// SPDX-License-Identifier: GPL-3.0-only

// The lock screen's clock and date, in the format of the desktop's clock.
//
// Omarchy's clock (the omarchy.clock bar widget) keeps its format with its
// entry in shell.json's bar.layout: `format`, a Qt date format such as
// "dddd HH:mm", and `formatAlt`, the one it changes to. Right-clicking the
// clock and `omarchy bar set omarchy.clock format ...` both write there. The
// lock screen shows the same format in its own two places: the time part as
// the large clock, the rest as the date line.

// The widget's own defaults (plugins/panels/clock/BarWidget.qml).
var DEFAULT_FORMAT = "dddd HH:mm"
var DEFAULT_ALT = "d MMMM 'W'ww yyyy"
var CLOCK_ID = "omarchy.clock"

// The clock's entry in the bar's layout, from whichever section it is in.
function entry(barConfig) {
  var layout = barConfig && typeof barConfig === "object" ? barConfig.layout : null
  if (!layout || typeof layout !== "object") return null
  for (var section in layout) {
    var entries = layout[section]
    if (!Array.isArray(entries)) continue
    for (var i = 0; i < entries.length; i++)
      if (entries[i] && typeof entries[i] === "object" && entries[i].id === CLOCK_ID) return entries[i]
  }
  return null
}

function text(value, fallback) {
  return typeof value === "string" && value.trim() !== "" ? value : fallback
}

// { format, alt }: what the desktop clock is set to, or its defaults.
function configured(barConfig) {
  var found = entry(barConfig)
  return {
    format: text(found ? found.format : null, DEFAULT_FORMAT),
    alt: text(found ? found.formatAlt : null, DEFAULT_ALT)
  }
}

// A Qt date format in pieces: { kind: "time" | "date" | "text", text }.
// 'ww' is the desktop clock's own ISO week.
function pieces(format) {
  var out = []
  var source = String(format === undefined || format === null ? "" : format)
  var i = 0
  function push(kind, value) {
    var last = out[out.length - 1]
    if (kind === "text" && last && last.kind === "text") last.text += value
    else out.push({ kind: kind, text: value })
  }
  while (i < source.length) {
    var c = source.charAt(i)
    if (c === "'") {
      var end = source.indexOf("'", i + 1)
      if (end === -1) end = source.length
      push("text", source.substring(i, Math.min(end + 1, source.length)))
      i = end + 1
      continue
    }
    if ((c === "A" || c === "a")) {
      var pair = source.substr(i, 2)
      var long = pair === "AP" || pair === "ap" || pair === "Ap" || pair === "aP"
      push("time", long ? pair : c)
      i += long ? 2 : 1
      continue
    }
    if ("dMyhHmszt".indexOf(c) !== -1 || (c === "w" && source.charAt(i + 1) === "w")) {
      var j = i
      while (j < source.length && source.charAt(j) === c) j++
      push("dMyw".indexOf(c) !== -1 ? "date" : "time", source.substring(i, j))
      i = j
      continue
    }
    push("text", /\s/.test(c) ? " " : c)
    i++
  }
  return out
}

// The format with its time fields taken out: the date fields, with what was
// written between them. Empty when the format has no date in it.
function datePart(format) {
  var all = pieces(format)
  var out = ""
  var between = null
  var started = false
  for (var i = 0; i < all.length; i++) {
    var piece = all[i]
    if (piece.kind === "time") continue
    if (piece.kind === "text") {
      var before = all[i - 1], after = all[i + 1]
      // Between two time fields, the colon of "HH:mm": it goes with them.
      if (before && after && before.kind === "time" && after.kind === "time") continue
      if (started && between === null) between = piece.text
      continue
    }
    if (started) out += between === null ? " " : between
    out += piece.text
    started = true
    between = null
  }
  return out
}

// Text from a format as it reads on screen: 'o''clock' is o'clock.
function plain(text) {
  var out = ""
  var quoted = false
  for (var i = 0; i < text.length; i++) {
    var c = text.charAt(i)
    if (c !== "'") { out += c; continue }
    if (text.charAt(i + 1) === "'") { out += "'"; i++ }
    else quoted = !quoted
  }
  return out
}

// The clock's hours, from the format: { hour, period, separator }. `hour` is
// the hour field as written ("h", "hh", "H" or "HH"), `period` the AM/PM
// field ("AP", "ap", "A" or "a") or nothing: Qt counts h to twelve only
// beside one. `separator` is what is written between the hours and the
// minutes, the colon of "h:mm", as it reads on screen; nothing when the
// minutes do not come straight after the hours.
function timePart(format) {
  var all = pieces(format)
  var hour = "", period = "", separator = ""
  for (var i = 0; i < all.length; i++) {
    if (all[i].kind !== "time") continue
    var c = all[i].text.charAt(0)
    if (!hour && (c === "h" || c === "H")) {
      hour = all[i].text.length > 1 ? c + c : c
      var next = all[i + 1], after = all[i + 2]
      if (next && next.kind === "text" && after && after.kind === "time" && after.text.charAt(0) === "m")
        separator = plain(next.text)
    }
    if (!period && (c === "A" || c === "a")) period = all[i].text
  }
  return { hour: hour, period: period, separator: separator }
}

// What the lock screen shows: { hour, period, separator, date }. The
// separator is plain text, the others Qt formats.
// A desktop format with no time in it (a date only) leaves the clock on the
// default's hours; one with no date in it takes the date of the alternate
// format, then of the default alternate.
function lockFormats(barConfig) {
  var set = configured(barConfig)
  var time = timePart(set.format)
  if (!time.hour) time = timePart(DEFAULT_FORMAT)
  var date = datePart(set.format) || datePart(set.alt) || datePart(DEFAULT_ALT)
  return { hour: time.hour, period: time.period, separator: time.separator, date: date }
}

// Two-digit ISO week, as the desktop clock's Model.js works it out.
function isoWeek(year, month, day) {
  var date = new Date(Date.UTC(year, month, day))
  var weekday = date.getUTCDay() || 7
  date.setUTCDate(date.getUTCDate() + 4 - weekday)
  var yearStart = new Date(Date.UTC(date.getUTCFullYear(), 0, 1))
  var week = Math.ceil(((date.getTime() - yearStart.getTime()) / 86400000 + 1) / 7)
  return (week < 10 ? "0" : "") + week
}

// `format` with each ww field replaced by the week. Its digits go in bare,
// as the desktop clock puts them: Qt leaves digits as they are, and a quote
// beside the quoted text before it ('W'ww) would read as a quote mark.
function withWeek(format, week) {
  var all = pieces(format)
  var out = ""
  for (var i = 0; i < all.length; i++)
    out += all[i].kind === "date" && all[i].text.charAt(0) === "w" ? week : all[i].text
  return out
}
