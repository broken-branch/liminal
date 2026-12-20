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
