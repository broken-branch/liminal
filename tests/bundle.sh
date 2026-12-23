#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
#
# Drives bundle/Bundle.qml for real, without installing it: in a quickshell
# of its own with no window, a HOME and a runtime folder of its own, and no
# way to the desktop's Wayland, Hyprland or session bus. A copy of Liminal is
# put in that HOME's plugins folder, and the stand-in for the Omarchy shell
# from tests/sync.test.sh answers bundle/sync.sh, so what is checked is the
# frame's side of it: that the script is run with the settings, and that
# what the script asks back (keep the lock screen setting on) is written.
# The running shell, the real HOME and the real lock screen are not touched,
# and nothing is asked to lock: the stand-in notes any such call.
#
#   tests/bundle.sh
#
# About a minute.
set -uo pipefail

plugin=$(realpath "$(dirname "$0")/..")
own=$(jq -r .id "$plugin/manifest.json")
work=$(mktemp -d)
pid=""
cleanup() {
  # Killed outright, so that it does not run what a frame runs as it is
  # unloaded.
  [[ -n $pid ]] && kill -9 "$pid" 2>/dev/null
  sleep 0.5
  rm -rf "$work"
}
trap cleanup EXIT

home="$work/home"
plugins="$home/.config/omarchy/plugins"
config="$home/.config/omarchy/shell.json"
state="$home/.local/state/liminal"
mkdir -p "$plugins" "$work/bin" "$work/run" "$work/shell"
chmod 700 "$work/run"

# The stand-in shell, as tests/sync.test.sh has it.
sed -n "/^cat >\"\$work\/bin\/omarchy-shell\" <<'STUB'\$/,/^STUB\$/p" "$plugin/tests/sync.test.sh" | sed '1d;$d' >"$work/bin/omarchy-shell"
grep -q "isLocked" "$work/bin/omarchy-shell" || { echo "could not take the stand-in shell from tests/sync.test.sh"; exit 1; }
printf '#!/bin/bash\necho "$*" >>"$HOME/hyprctl.log"\n' >"$work/bin/hyprctl"
printf '#!/bin/bash\necho "$*" >>"$HOME/notify.log"\n' >"$work/bin/omarchy-notification-send"
printf '#!/bin/bash\ncat "$HOME/omarchy-version" 2>/dev/null || echo "4.6.1-1"\n' >"$work/bin/omarchy-version"
chmod +x "$work"/bin/*

# Everything below runs with this: nothing of the desktop's is within reach.
inside() {
  env -u WAYLAND_DISPLAY -u DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DBUS_SESSION_BUS_ADDRESS -u XDG_STATE_HOME \
    HOME="$home" XDG_RUNTIME_DIR="$work/run" PATH="$work/bin:$PATH" QT_QPA_PLATFORM=offscreen "$@"
}

url() { jq -Rn --arg p "file://$1" '$p'; }

cat >"$work/shell/shell.qml" <<EOF
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
  id: root

  // What the shell keeps of the bar's settings, and lets the bar write.
  // LIMINAL_TEST_SETTINGS: what is under bar.liminal when the shell starts.
  property var stored: ({ bar: { id: $(jq -Rn --arg p "$own" '$p'), liminal: JSON.parse(Quickshell.env("LIMINAL_TEST_SETTINGS") || "{}") } })
  property var bundle: null

  function mutateShellConfig(mutate) {
    var copy = JSON.parse(JSON.stringify(root.stored))
    mutate(copy)
    root.stored = copy
    if (root.bundle) root.bundle.source = copy.bar.liminal || ({})
  }

  IpcHandler {
    target: "harness"

    function settings(): string { return JSON.stringify(root.stored.bar.liminal || ({})) }
    // The settings as if the user had written them.
    function set(json: string): string {
      root.mutateShellConfig(function(config) { config.bar.liminal = JSON.parse(json) })
      return "ok"
    }
  }

  Component.onCompleted: {
    var component = Qt.createComponent($(url "$plugins/$own/bundle/Bundle.qml"))
    if (component.status !== Component.Ready) {
      console.log("BUNDLE_ERROR " + component.errorString())
      return
    }
    root.bundle = component.createObject(root, { pluginId: $(jq -Rn --arg p "$own" '$p'), source: ({}), shell: root })
    // Handed over the way the shell does it, a moment after the frame is
    // made and as the JavaScript object it is.
    if (root.bundle) root.bundle.source = root.stored.bar.liminal
    console.log(root.bundle ? "BUNDLE_READY" : "BUNDLE_ERROR " + component.errorString())
  }
}
EOF

failures=0
checks=0
check() {
  checks=$((checks + 1))
  [[ $2 == "$3" ]] && return
  failures=$((failures + 1))
  printf 'FAIL %s\n  got      %s\n  expected %s\n' "$1" "$2" "$3"
}

all="clipboard dock emojis lock menu notifications osd reminders"
seven="clipboard dock emojis menu notifications osd reminders"
on() { inside omarchy-shell shell listPlugins | jq -r --arg own "$own" '[.[] | select(.firstParty | not) | select(.enabled) | .id | select(startswith($own + ".")) | ltrimstr($own + ".")] | sort | join(" ")'; }
omarchys_lock() { jq -r 'if ((.disabledPlugins // []) | index("omarchy.lock")) != null then "off" else "on" end' "$config"; }
call() { inside quickshell ipc --pid "$pid" call "$@" 2>&1; }
settings() { call harness settings | jq -cS .; }

# A machine with Liminal installed and the bar, and nothing else of it.
fresh() {
  stop
  rm -rf "${home:?}"
  mkdir -p "$plugins"
  cp -r "$plugin" "$plugins/$own"
  rm -rf "${plugins:?}/$own/.git"
  jq -n --arg own "$own" '{bar: {id: $own, layout: {left: [{id: "omarchy.menu"}, {id: "omarchy.workspaces"}], right: [{id: "omarchy.clock"}]}}, plugins: [], disabledPlugins: ["omarchy.idle"]}' >"$config"
}

# start [settings]
start() {
  : >"$work/log"
  # exec, so that the process started is the quickshell itself and can be
  # called and killed by its id.
  ( exec env -u WAYLAND_DISPLAY -u DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DBUS_SESSION_BUS_ADDRESS -u XDG_STATE_HOME \
    HOME="$home" XDG_RUNTIME_DIR="$work/run" PATH="$work/bin:$PATH" QT_QPA_PLATFORM=offscreen LIMINAL_TEST_SETTINGS="${1:-}" \
    quickshell -p "$work/shell" --no-color >"$work/log" 2>&1 ) &
  pid=$!
  for _ in {1..80}; do
    grep -qE "BUNDLE_READY|BUNDLE_ERROR" "$work/log" 2>/dev/null && break
    sleep 0.25
  done
  if ! grep -q "BUNDLE_READY" "$work/log"; then
    echo "did not start; log:"
    tail -20 "$work/log"
    exit 1
  fi
}

stop() {
  [[ -n $pid ]] && kill -9 "$pid" 2>/dev/null && wait "$pid" 2>/dev/null
  pid=""
}

# until <seconds> <command...>: waits for the command to succeed.
until_true() {
  local tries=$(( $1 * 4 )); shift
  for (( ; tries > 0; tries-- )); do "$@" && return 0; sleep 0.25; done
  return 1
}
is_on() { [[ $(on) == "$1" ]]; }
noted() { [[ $(cat "$state/lock" 2>/dev/null) == "$1" ]]; }

# A new install: the frame runs the script, seven companions come up, the
# lock screen stays Omarchy's and no setting is written.
fresh
start
until_true 30 is_on "$seven"
check "a new install: the frame brings up seven companions" "$(on)" "$seven"
check "a new install: Omarchy's lock screen stays" "$(omarchys_lock)" "on"
check "a new install: no setting is written" "$(settings)" "{}"
check "a new install: noted as one" "$(cat "$state/lock" 2>/dev/null)" "new"

# The switch, as style/Styles.qml writes it.
call harness set '{"lockScreen":true}' >/dev/null
until_true 30 is_on "$all"
check "the setting turned on: the frame runs the script again, and Liminal's lock screen comes up" "$(on) $(omarchys_lock)" "$all off"
call harness set '{"lockScreen":false}' >/dev/null
until_true 30 is_on "$seven"
check "the setting turned off: Omarchy's lock screen is back" "$(on) $(omarchys_lock)" "$seven on"
call harness set '{"companions":["osd","lock"]}' >/dev/null
until_true 30 is_on "lock osd"
check "lock named in companions: on" "$(on) $(omarchys_lock)" "lock osd off"

# An upgrade from 0.11.1 or earlier: all eight on, nothing set, no note of
# the lock screen. The frame keeps it on and writes the setting.
fresh
inside bash "$plugins/$own/bundle/sync.sh" enter "$plugins/$own" "$plugins/$own" on "$own" off on >/dev/null 2>&1
rm -rf "$state/lock" "$state/copies"
check "before the upgrade: all eight on, as 0.11.1 had them" "$(on) $(omarchys_lock)" "$all off"
start
until_true 30 noted kept
check "an upgrade: Liminal's lock screen stays on" "$(on) $(omarchys_lock)" "$all off"
check "an upgrade: the frame writes the setting, so the switch shows it" "$(settings)" '{"lockScreen":true}'
check "an upgrade: and the script has seen it written" "$(cat "$state/lock" 2>/dev/null)" "kept"
call harness set '{"lockScreen":false}' >/dev/null
until_true 30 is_on "$seven"
check "an upgrade, then switched off: Omarchy's lock screen is back" "$(on) $(omarchys_lock)" "$seven on"
sleep 3
check "an upgrade, then switched off: and it stays off" "$(on) $(settings)" "$seven {\"lockScreen\":false}"

# An upgrade where `companions` is a list: the list is left as it is.
fresh
inside bash "$plugins/$own/bundle/sync.sh" enter "$plugins/$own" "$plugins/$own" on "$own" off on >/dev/null 2>&1
rm -rf "$state/lock" "$state/copies"
start '{"companions":["osd","menu"]}'
until_true 30 is_on "menu osd"
check "an upgrade with a list of companions that leaves lock out: the list has the last word" "$(on) $(omarchys_lock)" "menu osd on"
check "an upgrade with a list of companions: the settings are as they were" "$(settings)" '{"companions":["osd","menu"]}'

problems=$(grep -aE "WARN|ERROR" "$work/log" | grep -F -e "$plugins/$own" | grep -v -e "liminal: " -e "not placed in the graphics scene" | sed -E 's/^ *(WARN|ERROR)[^:]*: //' | sort -u | head -20)
stop
check "nothing was asked to lock the screen" "$(cat "$home/asked-to-lock.log" 2>/dev/null)" ""
check "the quickshell of the test is gone" "$(pgrep -f -- "quickshell -p $work/shell" | wc -l)" "0"
if [[ -n $problems ]]; then
  echo "problems:"
  echo "$problems"
  failures=$((failures + 1))
fi
if (( failures == 0 )); then echo "ok: $checks checks"; else echo "$failures failure(s) of $checks checks"; fi
exit $(( failures == 0 ? 0 : 1 ))
