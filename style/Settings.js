.pragma library
// SPDX-License-Identifier: GPL-3.0-only

// Where Liminal's settings live: the `liminal` object of shell.json's `bar`
// subtree, beside the frame's own (config/Config.qml). The shell hands that
// subtree to the bar in use and lets it write there, and nowhere else.

var KEY = "liminal"

// For shell.mutateShellConfig: sets one setting, or drops it when it is the
// default, and drops the whole object once it is empty.
function store(config, key, value, fallback) {
  if (!config || typeof config.bar !== "object" || config.bar === null) return
  var own = config.bar[KEY]
  if (typeof own !== "object" || own === null || Array.isArray(own)) own = ({})
  if (value === fallback) delete own[key]
  else own[key] = value
  if (Object.keys(own).length) config.bar[KEY] = own
  else delete config.bar[KEY]
}

// A list in the settings: an array, or what the shell hands over in place of
// one (a list of Qt's is not an Array to Array.isArray).
function isList(value) {
  return Array.isArray(value) || (typeof value === "object" && value !== null && typeof value.length === "number")
}

// The lock screen is the one companion that is not on unless asked for:
// `lockScreen` in the settings, the Lock Screen switch. "on", "off", or
// "unset" when nothing says. `companions` comes first: false hands every
// companion back to Omarchy, and a list is exactly those named, so "lock" in
// it asks for the lock screen and a list without it does not.
function lockSetting(settings) {
  if (typeof settings !== "object" || settings === null) return "unset"
  if (settings.companions === false) return "off"
  if (isList(settings.companions)) {
    for (var i = 0; i < settings.companions.length; i++) {
      if (String(settings.companions[i]) === "lock") return "on"
    }
    return "off"
  }
  if (settings.lockScreen === true) return "on"
  if (settings.lockScreen === false) return "off"
  return "unset"
}

// For shell.mutateShellConfig: the switch turned on or off. Written either
// way, never dropped: "off" has to outlast a Liminal that kept its lock
// screen on from before there was a switch (bundle/sync.sh, lock_kept). A
// list in `companions` is kept in step, since it has the last word.
function storeLock(config, on) {
  if (!config || typeof config.bar !== "object" || config.bar === null) return
  var own = config.bar[KEY]
  if (typeof own !== "object" || own === null || Array.isArray(own)) own = ({})
  own.lockScreen = on === true
  if (Array.isArray(own.companions)) {
    var names = own.companions.filter(function(name) { return name !== "lock" })
    if (on === true) names.push("lock")
    own.companions = names
  }
  config.bar[KEY] = own
}
