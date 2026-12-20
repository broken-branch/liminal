// SPDX-License-Identifier: GPL-3.0-only
//
// Runs style/Palette.js (the file the shell loads) under node, against every theme
// found on this machine plus a few awkward made-up palettes, and fails if any
// style leaves text short of readable.
//
//   node tests/palette.test.mjs            # check, print one line per theme
//   node tests/palette.test.mjs --table    # also print the colours picked

import { readFileSync, readdirSync, existsSync } from "node:fs"
import { dirname, join } from "node:path"
import { fileURLToPath } from "node:url"
import vm from "node:vm"
import { homedir } from "node:os"

const root = join(dirname(fileURLToPath(import.meta.url)), "..")
const source = readFileSync(join(root, "style", "Palette.js"), "utf8").replace(/^\.pragma library\s*$/m, "")
const Palette = {}
vm.runInNewContext(source + "\nObject.assign(out, { STYLES, CUSTOM, TEXT_CONTRAST, MARK_CONTRAST, MAX_GLASS_ALPHA, compute, contrast, mix, lstar, worstSurface, nextStyle, normalizeStyle, isStyle, customAlpha })", { out: Palette })

const table = process.argv.includes("--table")
let failures = 0
function check(ok, message) {
  if (ok) return
  failures++
  console.error("FAIL " + message)
}

function tomlColors(path) {
  const colors = {}
  for (const line of readFileSync(path, "utf8").split("\n")) {
    const match = line.match(/^\s*([A-Za-z0-9_-]+)\s*=\s*["']?(#[0-9A-Fa-f]{6})["']?\s*(#.*)?$/)
    if (match) colors[match[1]] = match[2]
  }
  return colors
}

// A theme's own bar colour, when it ships one in shell.bar.toml.
function themeBar(dir) {
  const file = join(dir, "shell.bar.toml")
  if (!existsSync(file)) return ""
  const match = readFileSync(file, "utf8").match(/^\s*background\s*=\s*["'](#[0-9A-Fa-f]{6})["']/m)
  return match ? match[1] : ""
}

const themes = []
for (const base of ["/usr/share/omarchy/themes", join(homedir(), ".config/omarchy/themes")]) {
  if (!existsSync(base)) continue
  for (const name of readdirSync(base).sort()) {
    const file = join(base, name, "colors.toml")
    if (!existsSync(file)) continue
    const c = tomlColors(file)
    themes.push({
      name,
      background: c.background || c.color0,
      foreground: c.foreground || c.color7,
      accent: c.accent || c.color4,
      urgent: c.red || c.color1,
      bar: themeBar(join(base, name))
    })
  }
}
// Palettes no shipped theme has: mid greys both ways, no contrast at all,
// pure black and white, and values that are not colours.
themes.push(
  { name: "(mid grey)", background: "#777777", foreground: "#888888", accent: "#808080", urgent: "#7f7f7f" },
  { name: "(same colour)", background: "#336699", foreground: "#336699", accent: "#336699", urgent: "#336699" },
  { name: "(black on white)", background: "#ffffff", foreground: "#000000", accent: "#0000ff", urgent: "#ff0000" },
  { name: "(white on black)", background: "#000000", foreground: "#ffffff", accent: "#ffff00", urgent: "#ff0000" },
  { name: "(light bar, dark theme)", background: "#101315", foreground: "#cacccc", accent: "#88aadd", urgent: "#a55555", bar: "#f2efe6" },
  { name: "(garbage)", background: "not a colour", foreground: undefined, accent: 12, urgent: null, bar: "#12" }
)

// Text on every surface, at that surface's own opacity, over the worst
// backdrop for it; and the accent and alert colours on theirs. What every
// style has to keep, the three and Custom alike.
function checkReadable(result, label) {
  const v = result.values
  const light = result.light
  for (const [section, alphaKey] of [["bar", "background-alpha"], ["popups", "background-alpha"], ["tooltip", "background-alpha"],
    ["notifications", "background-alpha"], ["menu", "background-alpha"], ["polkit", "background-alpha"], ["lock", "background-alpha"]]) {
    const surface = Palette.worstSurface(v[section + ".background"], Number(v[section + "." + alphaKey]), light)
    const ratio = Palette.contrast(v[section + ".text"], surface)
    check(ratio >= Palette.TEXT_CONTRAST - 0.01, `${label}: ${section} text ${ratio.toFixed(2)}:1`)
  }
  const frame = Palette.worstSurface(result.tint, result.alpha.frame, light)
  const prompt = Palette.worstSurface(result.tint, result.alpha.prompt, light)
  check(Palette.contrast(v["bar.active"], frame) >= Palette.TEXT_CONTRAST - 0.01, `${label}: bar.active`)
  check(Palette.contrast(v["menu.selected-text"], frame) >= Palette.TEXT_CONTRAST - 0.01, `${label}: menu.selected-text`)
  check(Palette.contrast(v["polkit.text-error"], prompt) >= Palette.TEXT_CONTRAST - 0.01, `${label}: polkit.text-error`)
  check(Palette.contrast(v["polkit.accent"], prompt) >= Palette.TEXT_CONTRAST - 0.01, `${label}: polkit.accent`)
  check(Palette.contrast(v["lock.text-error"], Palette.worstSurface(result.tint, result.alpha.lock, light)) >= Palette.TEXT_CONTRAST - 0.01, `${label}: lock.text-error`)
  check(Palette.contrast(v["notifications.countdown"], frame) >= Palette.MARK_CONTRAST - 0.01, `${label}: notifications.countdown`)
  check(v["lock.text"] === v["bar.text"], `${label}: lock text is the bar's text`)
  check(v["lock.background"] === v["bar.background"], `${label}: lock field is the bar's surface`)
  for (const key in v) check(typeof v[key] === "string" && v[key].length > 0, `${label}: ${key} is a string`)
}

// Looks a user might ask of Custom: pale, dark, loud and mid-grey colours,
// solid and as glass from the thinnest allowed to opaque, and values that
// are not a look at all.
const customLooks = [
  { color: "#dedacf" },
  { color: "#dedacf", glass: true, opacity: 0.7 },
  { color: "#dedacf", glass: true, opacity: 0.35 },
  { color: "#17212b", glass: true, opacity: 0.55 },
  { color: "#17212b", glass: true, opacity: 0.35 },
  { color: "#ff0000" },
  { color: "#ff0000", glass: true, opacity: 0.5 },
  { color: "#777777" },
  { color: "#777777", glass: true, opacity: 0.6 },
  { color: "#00ff66", glass: true, opacity: 0.92 },
  { color: "#000000", glass: true, opacity: 1 },
  { color: "#ffffff", glass: true, opacity: 0.1 },
  { glass: true },
  { color: "not a colour", glass: "yes", opacity: "thick" }
]
let customChecks = 0

for (const theme of themes) {
  for (const look of customLooks) {
    for (const blur of [true, false]) {
      for (const solid of [false, true]) {
        const result = Palette.compute(Palette.CUSTOM, theme, { blur, custom: look, solid })
        const label = `${theme.name} / custom ${JSON.stringify(look)}${blur ? "" : " (no blur)"}${solid ? " (on battery)" : ""}`
        customChecks++
        checkReadable(result, label)
        check(result.style === "custom", `${label}: is the custom style`)

        const valid = typeof look.color === "string" && /^#[0-9a-f]{6}$/.test(look.color)
        const wantsGlass = look.glass === true && !solid && !(typeof look.opacity === "number" && look.opacity >= 1)
        if (!wantsGlass) {
          check(result.alpha.frame === 1 && !result.glass, `${label}: is opaque`)
          // A solid colour is exactly the one asked for: black or white text
          // is always enough on it.
          if (valid) check(result.tint === look.color, `${label}: the colour asked for, got ${result.tint}`)
        } else {
          check(result.alpha.frame < 1 && result.glass, `${label}: is see-through`)
          const asked = typeof look.opacity === "number" ? Math.max(0.35, look.opacity) : 0.35
          check(result.alpha.frame >= asked - 0.005, `${label}: no thinner than asked, ${result.alpha.frame} for ${asked}`)
          check(result.alpha.card >= result.alpha.frame && result.alpha.prompt >= result.alpha.card && result.alpha.lock >= result.alpha.prompt, `${label}: cards, prompts and the lock field are each at least as thick as the last`)
          if (!blur) check(result.alpha.frame >= 0.9, `${label}: unblurred glass is nearly opaque`)
          // The colour is only moved once the text is black or white and the
          // glass as thick as it goes.
          if (valid && result.tint !== look.color)
            check(result.alpha.frame >= Math.min(Palette.MAX_GLASS_ALPHA, 0.92) - 0.005 && (result.ink === "#000000" || result.ink === "#ffffff"), `${label}: colour moved to ${result.tint} before text and glass were`)
        }
        if (!valid && !wantsGlass) check(result.tint === Palette.compute("solid", theme, { blur }).tint, `${label}: without a colour it is the theme's bar colour`)
      }
    }
  }
}
{
  const a = Palette.customAlpha(0.55)
  check(Math.abs(a.card - 0.62) < 0.01 && Math.abs(a.prompt - 0.72) < 0.01 && Math.abs(a.lock - 0.82) < 0.01, "custom glass at 0.55 has dark glass's steps")
  check(Palette.customAlpha(0.01).frame === 0.35 && Palette.customAlpha(7).frame === 1 && Palette.customAlpha("x").frame === 0.35, "custom opacity is held to its range")
}

for (const theme of themes) {
  const cells = []
  for (const style of Palette.STYLES) {
    for (const blur of [true, false]) {
      const result = Palette.compute(style, theme, { blur })
      const label = `${theme.name} / ${style}${blur ? "" : " (no blur)"}`
      const v = result.values
      const light = result.light

      // Text on every surface, at that surface's own opacity, over the worst
      // backdrop for it.
      for (const [section, alphaKey] of [["bar", "background-alpha"], ["popups", "background-alpha"], ["tooltip", "background-alpha"],
        ["notifications", "background-alpha"], ["menu", "background-alpha"], ["polkit", "background-alpha"], ["lock", "background-alpha"]]) {
        const surface = Palette.worstSurface(v[section + ".background"], Number(v[section + "." + alphaKey]), light)
        const ratio = Palette.contrast(v[section + ".text"], surface)
        check(ratio >= Palette.TEXT_CONTRAST - 0.01, `${label}: ${section} text ${ratio.toFixed(2)}:1`)
      }
      const frame = Palette.worstSurface(result.tint, result.alpha.frame, light)
      const prompt = Palette.worstSurface(result.tint, result.alpha.prompt, light)
      check(Palette.contrast(v["bar.active"], frame) >= Palette.TEXT_CONTRAST - 0.01, `${label}: bar.active`)
      check(Palette.contrast(v["menu.selected-text"], frame) >= Palette.TEXT_CONTRAST - 0.01, `${label}: menu.selected-text`)
      check(Palette.contrast(v["polkit.text-error"], prompt) >= Palette.TEXT_CONTRAST - 0.01, `${label}: polkit.text-error`)
      check(Palette.contrast(v["polkit.accent"], prompt) >= Palette.TEXT_CONTRAST - 0.01, `${label}: polkit.accent`)
      check(Palette.contrast(v["lock.text-error"], Palette.worstSurface(result.tint, result.alpha.lock, light)) >= Palette.TEXT_CONTRAST - 0.01, `${label}: lock.text-error`)
      check(Palette.contrast(v["notifications.countdown"], frame) >= Palette.MARK_CONTRAST - 0.01, `${label}: notifications.countdown`)

      // The lock screen follows the bar.
      check(v["lock.text"] === v["bar.text"], `${label}: lock text is the bar's text`)
      check(v["lock.background"] === v["bar.background"], `${label}: lock field is the bar's surface`)

      // Each style is what its name says.
      if (style === "solid") check(result.alpha.frame === 1 && !result.glass, `${label}: solid is opaque`)
      else check(result.alpha.frame < 1 && result.glass, `${label}: glass is see-through`)
      if (style === "light-glass") check(light, `${label}: light glass is light`)
      if (style === "dark-glass") check(!light, `${label}: dark glass is dark`)
      if (!blur && style !== "solid") check(result.alpha.frame >= 0.9, `${label}: unblurred glass is nearly opaque`)

      for (const key in v) check(typeof v[key] === "string" && v[key].length > 0, `${label}: ${key} is a string`)
      if (blur) cells.push(`${result.tint}@${result.alpha.frame.toFixed(2)} ${result.ink} ${result.contrast.toFixed(1)}:1${result.adjusted.length ? "*" : " "}`)
    }
  }
  if (table) console.log(theme.name.padEnd(26) + cells.join("   "))
}

check(Palette.normalizeStyle("nonsense") === "solid", "unknown style falls back to solid")
let walk = "solid"
const seen = []
for (let i = 0; i < 3; i++) { seen.push(walk); walk = Palette.nextStyle(walk) }
check(walk === "solid" && new Set(seen).size === 3, "cycling visits all three styles and comes back")
check(Palette.isStyle("custom") && Palette.normalizeStyle("custom") === "custom", "custom is a style")
check(Palette.nextStyle("dark-glass", true) === "custom" && Palette.nextStyle("custom", true) === "solid", "with a custom colour, cycling takes in custom")
check(Palette.nextStyle("custom") === "solid" && Palette.nextStyle("dark-glass") === "solid", "without one, it leaves custom for solid and never lands on it")

if (table) console.log("\ncolumns: solid, light glass, dark glass as tint@opacity text contrast (* = adjusted for readability)")
console.log(failures === 0 ? `ok: ${themes.length} palettes x 3 styles, blurred and not; ${customChecks} custom looks` : `${failures} failure(s)`)
process.exit(failures === 0 ? 0 : 1)
