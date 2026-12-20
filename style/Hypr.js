.pragma library
// SPDX-License-Identifier: GPL-3.0-only

// The Hyprland half of glass: Lua for `hyprctl repl`, which turns blur on
// behind the shell's surfaces while a glass style is in use and puts
// Hyprland's blur settings back as they were when it is not.
//
// Nothing is written to Hyprland's config. The rules live in the running
// compositor and go with a config reload, after which Styles.qml sends them
// again; their handles and the saved settings are kept in a Lua global so a
// restarted shell finds them. Hyprland starts its Lua state afresh when it
// reads its config again, so the global goes with a reload too, and what is
// saved next is the fresh config's own.

// The frame's window (drawers/ContentWindow.qml), which covers the screen.
// Only what it paints is blurred: the frame, the bar and the popouts.
var FRAME_NAMESPACES = ["liminal"]

// Cards the shell draws in layers of their own.
var CARD_NAMESPACES = [
  "omarchy-menu", "omarchy-notifications", "omarchy-osd", "omarchy-polkit",
  "omarchy-dock", "omarchy-dock-apps", "omarchy-reminders", "omarchy-clipboard",
  "omarchy-emojis", "omarchy-image-selector", "omarchy-keyboard-panel",
  "omarchy-network-qr", "omarchy-fingerprint"
]

var SAVED_KEYS = ["enabled", "size", "passes", "brightness", "contrast", "noise", "vibrancy", "vibrancy_darkness", "popups", "xray", "new_optimizations"]

function luaNumber(value) {
  var n = Number(value)
  return isFinite(n) ? String(n) : "0"
}

function luaList(items) {
  var out = []
  for (var i = 0; i < items.length; i++) out.push('"' + items[i] + '"')
  return "{ " + out.join(", ") + " }"
}

function namespacePattern(names) {
  return "^(" + names.join("|") + ")$"
}

// The chunk prints "blur" when Hyprland blurs behind the glass, "unblurred"
// when the session renders on the CPU and Omarchy keeps blur off there, and
// "off" when glass was turned off.
//
// blur: Palette.BLUR. ignoreFrame/ignoreCard: alpha below which a pixel is
// left unblurred.
function script(glass, blur, ignoreFrame, ignoreCard) {
  var lines = [
    'local L = rawget(_G, "__liminal")',
    'if type(L) ~= "table" then L = { rules = {} }; rawset(_G, "__liminal", L) end',
    'local on = ' + (glass ? "true" : "false"),
    // Omarchy's own test for a session without a GPU, where its Glassy
    // toggles leave blur alone too.
    'local soft = type(o) == "table" and type(o.software_rendering_defaults) == "function" and o.software_rendering_defaults() == true',
    'if on and not soft then',
    '  if not L.saved then',
    '    L.saved = {}',
    '    for _, key in ipairs(' + luaList(SAVED_KEYS) + ') do',
    '      local ok, value = pcall(hl.get_config, "decoration.blur." .. key)',
    '      if ok and value ~= nil then L.saved[key] = value end',
    '    end',
    '  end',
    '  hl.config({ decoration = { blur = {',
    '    enabled = true, popups = true, xray = false, new_optimizations = true,',
    '    size = ' + luaNumber(blur.size) + ', passes = ' + luaNumber(blur.passes) + ',',
    '    brightness = ' + luaNumber(blur.brightness) + ', contrast = ' + luaNumber(blur.contrast) + ',',
    '    noise = ' + luaNumber(blur.noise) + ', vibrancy = ' + luaNumber(blur.vibrancy) + ',',
    '    vibrancy_darkness = ' + luaNumber(blur.vibrancy_darkness) + ',',
    '  } } })',
    'elseif L.saved then',
    '  hl.config({ decoration = { blur = L.saved } })',
    '  L.saved = nil',
    'end',
    'local specs = {',
    '  frame = { name = "liminal-frame", match = { namespace = "' + namespacePattern(FRAME_NAMESPACES) + '" }, blur = true, blur_popups = true, ignore_alpha = ' + luaNumber(ignoreFrame) + ' },',
    '  cards = { name = "liminal-cards", match = { namespace = "' + namespacePattern(CARD_NAMESPACES) + '" }, blur = true, ignore_alpha = ' + luaNumber(ignoreCard) + ' },',
    '}',
    'local want = on and not soft',
    'for key, spec in pairs(specs) do',
    '  local rule = L.rules[key]',
    '  if rule then',
    '    if not pcall(function() rule:set_enabled(want) end) then L.rules[key] = nil; rule = nil end',
    '  end',
    '  if not rule and want then L.rules[key] = hl.layer_rule(spec) end',
    'end',
    'if not on then return "off" end',
    'return soft and "unblurred" or "blur"'
  ]
  return lines.join("\n")
}

// Windows flush to the frame and to each other: no gaps, borders or rounded
// corners, so the frame is the only edge on the screen. As with glass,
// nothing is written to Hyprland's config: the settings Hyprland had are kept
// in the same Lua global and handed back when `flush` is false.
//
// A floating window lies on top of the others, and with no border has
// nothing to set it apart from the one underneath. So floating windows keep
// the border and corners Hyprland had, through a window rule that is on
// while windows are flush.
var WINDOW_KEYS = ["general.gaps_in", "general.gaps_out", "general.border_size", "decoration.rounding"]

function windowsScript(flush) {
  var lines = [
    'local L = rawget(_G, "__liminal")',
    'if type(L) ~= "table" then L = { rules = {} }; rawset(_G, "__liminal", L) end',
    'if ' + (flush ? "true" : "false") + ' then',
    '  if not L.windows then',
    '    L.windows = {}',
    '    for _, key in ipairs(' + luaList(WINDOW_KEYS) + ') do',
    '      local ok, value = pcall(hl.get_config, key)',
    '      if ok and value ~= nil then L.windows[key] = value end',
    '    end',
    '  end',
    '  hl.config({ general = { gaps_in = 0, gaps_out = 0, border_size = 0 }, decoration = { rounding = 0 } })',
    '  local border = tonumber(L.windows["general.border_size"]) or 0',
    '  local rounding = tonumber(L.windows["decoration.rounding"]) or 0',
    '  local floats = L.rules.floats',
    '  if floats and not pcall(function() floats:set_enabled(true) end) then L.rules.floats = nil; floats = nil end',
    '  if not floats and (border > 0 or rounding > 0) then',
    '    L.rules.floats = hl.window_rule({ name = "liminal-floats", match = { float = true }, border_size = border, rounding = rounding })',
    '  end',
    '  return "flush"',
    'end',
    'if L.rules.floats then',
    '  if not pcall(function() L.rules.floats:set_enabled(false) end) then L.rules.floats = nil end',
    'end',
    'if L.windows then',
    '  local w = L.windows',
    '  L.windows = nil',
    '  hl.config({',
    '    general = { gaps_in = w["general.gaps_in"], gaps_out = w["general.gaps_out"], border_size = w["general.border_size"] },',
    '    decoration = { rounding = w["decoration.rounding"] },',
    '  })',
    'end',
    'return "own"'
  ]
  return lines.join("\n")
}
