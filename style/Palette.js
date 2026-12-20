.pragma library
// SPDX-License-Identifier: GPL-3.0-only

// Liminal's colours: from the active theme's palette to the shell's surface
// tokens, for one of three styles, or for a colour of the user's own. Pure
// functions on "#rrggbb" strings, with no Qt in them, so
// tests/palette.test.mjs can run the same file under node.

// The three that follow the theme, and the one that does not: Custom takes
// its colour, and whether it is glass, from the user (style/Custom.js).
var STYLES = ["solid", "light-glass", "dark-glass"]
var CUSTOM = "custom"
var DEFAULT_STYLE = "solid"

// How see-through each glass is before the readability check, per surface.
// frame: the bar and whatever is drawn as one piece with it. card: menus,
// panels and notifications. prompt: password prompts and tooltips, which hold
// text that must be read at once. lock: the lock screen's field.
var GLASS = {
  "light-glass": { frame: 0.72, card: 0.78, prompt: 0.84, lock: 0.86 },
  "dark-glass": { frame: 0.55, card: 0.62, prompt: 0.72, lock: 0.82 }
}
var SOLID = { frame: 1.0, card: 1.0, prompt: 1.0, lock: 1.0 }
// Custom glass names one opacity, the frame's. The other surfaces are that
// much of the way from it to opaque, and never thinner than the floor: the
// steps the two glasses above take (0.55 gives 0.62, 0.72 and 0.82).
var CUSTOM_STEPS = { card: 0.15, prompt: 0.38, lock: 0.6 }
var CUSTOM_FLOOR = { frame: 0.35, card: 0.6, prompt: 0.72, lock: 0.82 }
// A dropdown's list or a right-click menu opens over the text of the panel
// it belongs to, inside the same window, where nothing is blurred behind it.
// In the popup colour it has to be next to opaque, or that text reads
// through it.
var POPUP_ALPHA = 0.94

// WCAG contrast the text must keep on its surface, and what smaller marks
// (borders in an alert colour, a countdown line) must keep.
var TEXT_CONTRAST = 4.5
var MARK_CONTRAST = 3.0

// Glass is never made more opaque than this to rescue the text; past it the
// tint itself is pushed lighter or darker instead.
var MAX_GLASS_ALPHA = 0.92
// With no blur behind it (software rendering), glass has to carry the text
// against sharp detail, so it starts nearly opaque.
var UNBLURRED_ALPHA = 0.9

// What can show through glass at its worst. Under a light tint with dark text
// that is black. Under a dark tint with light text it is white as the blur
// leaves it: Hyprland's blur multiplies brightness by BLUR.brightness.
var DARKEST_BACKDROP = "#000000"
var BRIGHTEST_BACKDROP = "#bfbfbf"

// A light tint is at least this light and a dark one at most this dark (CIE
// L*), so "light glass" on a dark theme is really light, and the other way.
var LIGHT_MIN_LSTAR = 84
var DARK_MAX_LSTAR = 16
// Text starts as the theme's own colour, no weaker than the first pair. If
// that is not readable it is taken as far as the second pair before the glass
// is touched: slightly crisper text costs less of the look than thicker glass.
var INK_LIGHT_LSTAR = 86
var INK_DARK_LSTAR = 22
var INK_LIGHTEST_LSTAR = 92
var INK_DARKEST_LSTAR = 10

// The Hyprland blur behind the glass: Omarchy's own Glassy values
// (default/hypr/glass.lua), so Liminal's glass matches Glassy windows.
var BLUR = {
  size: 4,
  passes: 2,
  brightness: 0.75,
  contrast: 1.0,
  noise: 0.01,
  vibrancy: 0.35,
  vibrancy_darkness: 0.35
}
// Pixels below this alpha are left unblurred. The frame's see-through middle
// is 0; the cards' dimming scrim is 0.5, so theirs sits just above it.
var IGNORE_ALPHA_FRAME = 0.3
var IGNORE_ALPHA_CARD = 0.55

function isStyle(style) {
  return STYLES.indexOf(String(style)) !== -1 || String(style) === CUSTOM
}

function normalizeStyle(style) {
  return isStyle(style) ? String(style) : DEFAULT_STYLE
}

// The style after this one. Custom is in the round only when asked for:
// before the user has picked a colour it would look the same as solid.
function nextStyle(style, withCustom) {
  var round = withCustom ? STYLES.concat([CUSTOM]) : STYLES
  return round[(round.indexOf(normalizeStyle(style)) + 1) % round.length]
}

// The opacity of each surface for custom glass whose frame is `opacity`.
function customAlpha(opacity) {
  var frame = typeof opacity === "number" && isFinite(opacity) ? opacity : CUSTOM_FLOOR.frame
  frame = Math.max(CUSTOM_FLOOR.frame, Math.min(1, frame))
  var out = { frame: frame }
  for (var surface in CUSTOM_STEPS)
    out[surface] = Math.max(CUSTOM_FLOOR[surface], frame + (1 - frame) * CUSTOM_STEPS[surface])
  return out
}

function isHex(value) {
  return typeof value === "string" && /^#[0-9a-fA-F]{6}$/.test(value)
}

function clamp01(value) {
  return Math.max(0, Math.min(1, value))
}

function rgb(hex) {
  return [
    parseInt(hex.substr(1, 2), 16) / 255,
    parseInt(hex.substr(3, 2), 16) / 255,
    parseInt(hex.substr(5, 2), 16) / 255
  ]
}

function hex(channels) {
  var out = "#"
  for (var i = 0; i < 3; i++) {
    var byte = Math.round(clamp01(channels[i]) * 255).toString(16)
    out += byte.length < 2 ? "0" + byte : byte
  }
  return out
}

// b laid over a by `amount`, channel by channel in sRGB: how the compositor
// blends a see-through surface over what is behind it.
function mix(a, b, amount) {
  var ca = rgb(a)
  var cb = rgb(b)
  var t = clamp01(amount)
  return hex([ca[0] + (cb[0] - ca[0]) * t, ca[1] + (cb[1] - ca[1]) * t, ca[2] + (cb[2] - ca[2]) * t])
}

function luminance(color) {
  var c = rgb(color)
  var linear = []
  for (var i = 0; i < 3; i++)
    linear.push(c[i] <= 0.04045 ? c[i] / 12.92 : Math.pow((c[i] + 0.055) / 1.055, 2.4))
  return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
}

// CIE L*, 0 (black) to 100 (white): how light a colour looks.
function lstar(color) {
  var y = luminance(color)
  return y <= 216 / 24389 ? y * 24389 / 27 : 116 * Math.pow(y, 1 / 3) - 16
}

function contrast(a, b) {
  var la = luminance(a)
  var lb = luminance(b)
  return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05)
}

function round2(value) {
  return Math.round(value * 100) / 100
}

function alphaText(value) {
  return String(round2(value))
}

// `color` moved toward white until it is at least `floor` light.
function lightened(color, floor) {
  var out = color
  for (var step = 1; step <= 50 && lstar(out) < floor; step++) out = mix(color, "#ffffff", step / 50)
  return out
}

// `color` moved toward black until it is at most `ceiling` light.
function darkened(color, ceiling) {
  var out = color
  for (var step = 1; step <= 50 && lstar(out) > ceiling; step++) out = mix(color, "#000000", step / 50)
  return out
}

// The contrast `color` keeps on every one of `surfaces`.
function worstContrast(color, surfaces) {
  var worst = Infinity
  for (var i = 0; i < surfaces.length; i++) worst = Math.min(worst, contrast(color, surfaces[i]))
  return worst
}

// `color` moved toward black or white (away from the surfaces, whichever way
// their text runs) until it keeps `minimum` contrast on all of them. Used for
// the theme's accent and alert colours, which keep their hue.
function readable(color, surfaces, minimum, towardWhite) {
  var pole = towardWhite ? "#ffffff" : "#000000"
  var out = color
  for (var step = 1; step <= 50 && worstContrast(out, surfaces) < minimum; step++) out = mix(color, pole, step / 50)
  return out
}

// The surface as it can look at its worst behind `ink`: itself when solid,
// otherwise laid over the backdrop that is hardest on that ink.
function worstSurface(tint, alpha, lightSurface) {
  if (alpha >= 1) return tint
  return mix(lightSurface ? DARKEST_BACKDROP : BRIGHTEST_BACKDROP, tint, alpha)
}

function validColor(value, fallback) {
  return isHex(value) ? value.toLowerCase() : fallback
}

// The style's surface colour before any readability check. Solid is the
// theme's own bar colour. The glasses take the lightest or darkest of the
// theme's bar, background and text colours, pushed further where a theme has
// nothing light or dark enough.
function baseTint(style, theme) {
  if (style === "solid") return theme.bar
  var pool = [theme.bar, theme.background, theme.foreground]
  var pick = pool[0]
  for (var i = 1; i < pool.length; i++) {
    if (style === "light-glass" ? lstar(pool[i]) > lstar(pick) : lstar(pool[i]) < lstar(pick)) pick = pool[i]
  }
  return style === "light-glass" ? lightened(pick, LIGHT_MIN_LSTAR) : darkened(pick, DARK_MAX_LSTAR)
}

// The text colour for a surface: dark text where black would read better on
// it than white, light text otherwise, in the theme's own dark or light colour.
function inkFor(tint, theme) {
  var light = contrast(tint, "#000000") >= contrast(tint, "#ffffff")
  var pool = [theme.foreground, theme.background]
  var ink = pool[0]
  if (light ? lstar(pool[1]) < lstar(ink) : lstar(pool[1]) > lstar(ink)) ink = pool[1]
  // A theme's text colour is often a mid grey: fine on its own background,
  // weak on a tint from the other end of the palette.
  return { light: light, ink: light ? darkened(ink, INK_DARK_LSTAR) : lightened(ink, INK_LIGHT_LSTAR) }
}

// The lowest contrast `ink` keeps across a style's surfaces, each at its own
// opacity over the backdrop that is hardest on it.
function inkContrast(ink, tint, alpha, light) {
  var worst = Infinity
  for (var surface in alpha) worst = Math.min(worst, contrast(ink, worstSurface(tint, alpha[surface], light)))
  return worst
}

// Everything the shell needs for one style on one theme.
//
// theme: { background, foreground, accent, urgent, bar } as "#rrggbb"; bar is
// the theme's own bar colour and falls back to background.
// options: { blur: false } when Hyprland cannot blur behind the glass.
//   { custom: { color, glass, opacity } } is the Custom style's look; without
//   a colour it is the theme's bar colour. { solid: true } draws whatever the
//   style is as opaque (on battery).
//
// Returns { style, tint, ink, light, glass, alpha: {frame, card, prompt, lock,
// tooltip, popup}, contrast, adjusted, values } where values is the flat
// "section.key" → string dictionary the shell's theme layer takes.
function compute(style, theme, options) {
  style = normalizeStyle(style)
  var custom = style === CUSTOM
  var look = custom && options && options.custom && typeof options.custom === "object" ? options.custom : ({})
  var palette = {
    background: validColor(theme && theme.background, "#101315"),
    foreground: validColor(theme && theme.foreground, "#cacccc"),
    accent: validColor(theme && theme.accent, "#cacccc"),
    urgent: validColor(theme && theme.urgent, "#a55555")
  }
  palette.bar = validColor(theme && theme.bar, palette.background)
  var blur = !(options && options.blur === false)

  var tint = custom ? validColor(look.color, palette.bar) : baseTint(style, palette)
  var picked = inkFor(tint, palette)
  var ink = picked.ink
  var light = picked.light

  var base = style === "solid" ? SOLID : GLASS[style]
  if (custom) {
    base = look.glass === true ? customAlpha(look.opacity) : SOLID
    // Glass asked for at full opacity is solid.
    if (base.frame >= 1) base = SOLID
  }
  if (options && options.solid === true) base = SOLID
  var glass = base !== SOLID

  var alpha = {}
  for (var surface in base) alpha[surface] = base[surface]
  // A solid tooltip keeps the shell's customary hint of see-through.
  alpha.tooltip = glass ? alpha.prompt : 0.97
  alpha.popup = glass ? Math.max(alpha.card, POPUP_ALPHA) : 1.0
  var adjusted = []

  function short() {
    return inkContrast(ink, tint, alpha, light) < TEXT_CONTRAST
  }

  if (glass && !blur) {
    for (var s in alpha) alpha[s] = Math.max(alpha[s], UNBLURRED_ALPHA)
    adjusted.push("no blur available: glass made nearly opaque")
  }

  // 1. Crisper text, within what still looks like the theme's colour.
  if (short()) {
    var crisp = ink
    for (var c = 1; c <= 50 && short(); c++) {
      ink = mix(crisp, light ? "#000000" : "#ffffff", c / 50)
      if (light ? lstar(ink) <= INK_DARKEST_LSTAR : lstar(ink) >= INK_LIGHTEST_LSTAR) break
    }
    adjusted.push("text made " + (light ? "darker" : "lighter"))
  }

  // A colour and an opacity the user picked are theirs: the text goes all
  // the way to black or white before either is touched.
  if (custom && glass && short()) {
    ink = light ? "#000000" : "#ffffff"
    adjusted.push("text made " + (light ? "black" : "white"))
  }

  if (glass) {
    // 2. Thicker glass.
    var raised = 0
    while (short() && alpha.frame < MAX_GLASS_ALPHA) {
      raised += 0.01
      for (var r in alpha) alpha[r] = Math.min(Math.max(base[r] || alpha[r], MAX_GLASS_ALPHA), alpha[r] + 0.01)
    }
    if (raised > 0) adjusted.push("glass thickened by " + alphaText(raised))
    // 3. The tint itself, away from the text.
    var moved = false
    for (var step = 0; step < 50 && short(); step++) {
      tint = mix(tint, light ? "#ffffff" : "#000000", 0.04)
      moved = true
    }
    if (moved) adjusted.push("tint moved " + (light ? "lighter" : "darker"))
  } else if (short()) {
    alpha.tooltip = 1.0
  }

  // 4. Whatever is left: the text goes all the way to black or white.
  for (var push = 0; push < 25 && short(); push++) ink = mix(ink, light ? "#000000" : "#ffffff", 0.2)

  var frameWorst = worstSurface(tint, alpha.frame, light)
  var surfaces = [frameWorst, worstSurface(tint, alpha.card, light), worstSurface(tint, alpha.prompt, light), tint]
  var accentText = readable(palette.accent, surfaces, TEXT_CONTRAST, !light)
  var urgentText = readable(palette.urgent, surfaces, TEXT_CONTRAST, !light)
  var accentMark = readable(palette.accent, surfaces, MARK_CONTRAST, !light)
  var urgentMark = readable(palette.urgent, surfaces, MARK_CONTRAST, !light)
  var edge = mix(tint, ink, light ? 0.18 : 0.24)

  var values = {}
  function put(section, pairs) {
    for (var key in pairs) values[section + "." + key] = String(pairs[key])
  }

  put("bar", {
    "background": tint, "background-alpha": alphaText(alpha.frame),
    "text": ink, "active": urgentText
  })
  put("popups", {
    "background": tint, "background-alpha": alphaText(alpha.popup),
    "text": ink, "border": edge, "border-alpha": "1.0"
  })
  put("tooltip", {
    "background": tint, "background-alpha": alphaText(alpha.tooltip),
    "text": ink, "border": edge, "border-alpha": "1.0"
  })
  put("notifications", {
    "background": tint, "background-alpha": alphaText(alpha.card),
    "text": ink, "countdown": accentMark
  })
  put("menu", {
    "background": tint, "background-alpha": alphaText(alpha.card),
    "text": ink, "border": edge, "border-alpha": "1.0",
    "selected-background": ink, "selected-background-alpha": light ? "0.08" : "0.10",
    "selected-text": accentText
  })
  put("polkit", {
    "background": tint, "background-alpha": alphaText(alpha.prompt),
    "text": ink, "text-error": urgentText,
    "border": edge, "border-error": urgentMark, "border-alpha": "1.0",
    "accent": accentText
  })
  // The lock screen's field is the frame's surface and its text the bar's, so
  // a light frame gets dark text there too.
  put("lock", {
    "background": tint, "background-alpha": alphaText(alpha.lock),
    "text": ink, "placeholder": mix(ink, tint, 0.34), "text-error": urgentText,
    "border-active": accentMark, "border-error": urgentMark,
    "selection": palette.accent, "selection-alpha": "0.45"
  })
  // Buttons, sliders and switches sit on these surfaces and draw in the text
  // colour.
  put("controls", {
    "normal-color": ink, "normal-border": ink, "normal-fill-alpha": light ? "0.04" : "0.06",
    "hover-cursor-color": ink, "hover-cursor-border": ink,
    "focus-color": ink, "focus-border": ink,
    "selected-color": ink, "selected-border": ink
  })

  return {
    style: style,
    tint: tint,
    ink: ink,
    light: light,
    glass: glass,
    alpha: { frame: round2(alpha.frame), card: round2(alpha.card), prompt: round2(alpha.prompt), lock: round2(alpha.lock), tooltip: round2(alpha.tooltip), popup: round2(alpha.popup) },
    contrast: round2(inkContrast(ink, tint, alpha, light)),
    accent: accentText,
    urgent: urgentText,
    adjusted: adjusted,
    values: values
  }
}
