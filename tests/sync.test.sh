#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
#
# Runs bundle/sync.sh in a HOME of its own against a stand-in for the Omarchy
# shell, and checks what it leaves behind: which companions are on, which of
# Omarchy's own are switched off, and what is left in the plugins folder and
# in shell.json. The running shell and the real HOME are not touched, and
# nothing is ever asked to lock a screen: the stand-in notes any such call,
# and the last check is that there was none.
#
# The stand-in keeps the shell's own rules for switching a plugin on and off
# (services/PluginRegistry.qml, setEnabled and restoreCloneSource, as of
# Omarchy 4.6): a stand-in for a built-in switches the built-in off and is
# noted as owing it its place back, one with a bar button counts as on only
# while the button is on the bar.
#
#   tests/sync.test.sh
set -uo pipefail

plugin=$(realpath "$(dirname "$0")/..")
own=$(jq -r .id "$plugin/manifest.json")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

export HOME="$work/home"
unset XDG_STATE_HOME
plugins="$HOME/.config/omarchy/plugins"
config="$HOME/.config/omarchy/shell.json"
mkdir -p "$plugins" "$work/bin"

# ---------------------------------------------------------------- stand-ins

cat >"$work/bin/omarchy-shell" <<'STUB'
#!/bin/bash
# A stand-in for omarchy-shell: `shell ping|rescanPlugins|listPlugins|setPluginEnabled`.
[[ ${1:-} == "-q" ]] && shift
config="$HOME/.config/omarchy/shell.json"
[[ -e $HOME/shell-is-down ]] && exit 1
# `lock isLocked`, the one thing asked of a lock screen here: answered by
# whichever is switched on, if one is and it loaded. Anything else asked of
# it is noted and refused.
if [[ ${1:-} == "lock" ]]; then
  [[ ${2:-} == "isLocked" ]] || { echo "$*" >>"$HOME/asked-to-lock.log"; exit 1; }
  [[ -e $HOME/session-locked ]] && { echo true; exit 0; }
  mine=$(jq -r '[(.plugins // [])[] | select(.id | endswith(".lock"))] | length' "$config")
  own_off=$(jq -r '((.disabledPlugins // []) | index("omarchy.lock")) != null' "$config")
  if (( mine )) && [[ -e $HOME/lock-is-broken ]]; then echo "Target not found: lock"; exit 0; fi
  if (( ! mine )) && [[ $own_off == "true" ]]; then echo "Target not found: lock"; exit 0; fi
  echo false; exit 0
fi
[[ ${1:-} == "shell" ]] || exit 1
plugins="$HOME/.config/omarchy/plugins"
builtins='["omarchy.osd","omarchy.notifications","omarchy.menu","omarchy.dock","omarchy.lock","omarchy.emojis","omarchy.reminders","omarchy.clipboard"]'

installed() {
  local file
  for file in "$plugins"/*/manifest.json; do
    [[ -f $file ]] && jq -c '{id, kinds: (.kinds // []), clonedFrom: (.omarchy.clonedFrom // "")}' "$file"
  done | jq -sc .
}

# Shared jq: where a plugin is recorded, and whether it counts as on.
lib='
def onbar($id): [(.bar.layout // {}) | to_entries[] | .value[] | select(.id == $id)] | length > 0;
def listed($id): [(.plugins // [])[] | select(.id == $id)] | length > 0;
def off($id): ((.disabledPlugins // []) | index($id)) != null;
def on($p): if ($p.kinds | index("bar")) != null then (.bar.id // "omarchy.bar") == $p.id
  elif ($p.kinds | index("bar-widget")) != null then onbar($p.id)
  else listed($p.id) end;
def tidy: if (.disabledPlugins // []) == [] then del(.disabledPlugins) else . end
  | if (.cloneSourceRestores // []) == [] then del(.cloneSourceRestores) else . end;
def restore($p): (if onbar($p.id) then .bar.layout |= with_entries(.value |= (map(select(.id != $p.clonedFrom)) | map(if .id == $p.id then .id = $p.clonedFrom else . end))) else . end)
  | .plugins = [(.plugins // [])[] | select(.id != $p.id)]
  | (if ((.cloneSourceRestores // []) | index($p.id)) != null then .disabledPlugins = ((.disabledPlugins // []) - [$p.clonedFrom]) else . end)
  | .cloneSourceRestores = ((.cloneSourceRestores // []) - [$p.id]);
'

write() { local tmp; tmp=$(mktemp); jq --argjson installed "$(installed)" --argjson builtins "$builtins" "$@" "$config" >"$tmp" && cat "$tmp" >"$config"; rm -f "$tmp"; }

case "${2:-}" in
  ping) echo ok ;;
  rescanPlugins) echo ok ;;
  listPlugins)
    jq -c --argjson installed "$(installed)" --argjson builtins "$builtins" "$lib"'
      . as $c
      | [$builtins[] | . as $id | {id: $id, firstParty: true, clonedFrom: "",
          enabled: ($c | if $id == "omarchy.menu" then onbar($id) else (off($id) | not) end)}]
        + [$installed[] | . as $p | {id: $p.id, firstParty: false, clonedFrom: $p.clonedFrom, enabled: ($c | on($p))}]' "$config"
    ;;
  setPluginEnabled)
    id="${3:-}" value="${4:-}"
    [[ -e $HOME/lock-wont-enable && $id == *.liminal.lock && $value == "true" ]] && { echo failed; exit 0; }
    if jq -e --arg id "$id" 'index($id) != null' <<<"$builtins" >/dev/null; then
      if [[ $value == "true" ]]; then
        write --arg id "$id" "$lib"'
          . as $c | ([$installed[] | select(.clonedFrom == $id) | select(. as $p | $c | on($p))][0]) as $clone
          | (if $clone then restore($clone) else . end)
          | .disabledPlugins = ((.disabledPlugins // []) - [$id])
          | (if $id == "omarchy.menu" and (onbar($id) | not) then .bar.layout.left = [{id: $id}] + (.bar.layout.left // []) else . end)
          | tidy'
      else
        write --arg id "$id" "$lib"'
          if $id == "omarchy.menu" then .bar.layout |= with_entries(.value |= map(select(.id != $id)))
          else .disabledPlugins = ((.disabledPlugins // []) + [$id] | unique) end | tidy'
      fi
      echo ok; exit 0
    fi
    known=$(jq -c --arg id "$id" '.[] | select(.id == $id)' <<<"$(installed)")
    if [[ -z $known ]]; then
      [[ $value == "true" ]] && { echo unknown; exit 0; }
      # Switching off one whose folder is gone only drops its records.
      write --arg id "$id" "$lib"'.plugins = [(.plugins // [])[] | select(.id != $id)] | .bar.layout |= with_entries(.value |= map(select(.id != $id))) | tidy'
      echo ok; exit 0
    fi
    if [[ $value == "true" ]]; then
      write --argjson p "$known" "$lib"'
        .disabledPlugins = ((.disabledPlugins // []) - [$p.id])
        | (if ($p.kinds | index("bar-widget")) != null then
             (if onbar($p.id) then .
              elif $p.clonedFrom != "" and onbar($p.clonedFrom) then .bar.layout |= with_entries(.value |= map(if .id == $p.clonedFrom then .id = $p.id else . end))
              else .bar.layout.left = [{id: $p.id}] + (.bar.layout.left // []) end)
           elif (listed($p.id) | not) then .plugins = (.plugins // []) + [{id: $p.id}]
           else . end)
        | (if $p.clonedFrom != "" and ($p.kinds - ["bar-widget"] | length) > 0 and (off($p.clonedFrom) | not)
           then .disabledPlugins = (.disabledPlugins // []) + [$p.clonedFrom] | .cloneSourceRestores = ((.cloneSourceRestores // []) - [$p.id]) + [$p.id]
           else . end)
        | tidy'
    else
      write --argjson p "$known" "$lib"'
        (if $p.clonedFrom != "" then restore($p)
         else .plugins = [(.plugins // [])[] | select(.id != $p.id)] | .bar.layout |= with_entries(.value |= map(select(.id != $p.id))) end)
        | tidy'
    fi
    echo ok
    ;;
  *) exit 1 ;;
esac
STUB
printf '#!/bin/bash\necho "$*" >>"$HOME/hyprctl.log"\n' >"$work/bin/hyprctl"
printf '#!/bin/bash\necho "$*" >>"$HOME/notify.log"\n' >"$work/bin/omarchy-notification-send"
# The Omarchy release the stand-in machine runs: the companions' own, unless a test says otherwise.
printf '#!/bin/bash\ncat "$HOME/omarchy-version" 2>/dev/null || echo "4.6.1-1"\n' >"$work/bin/omarchy-version"
# cp and mv that can be made to fail, to see what a copy that goes wrong
# leaves behind. Unless told to, they are the real ones.
real_cp=$(command -v cp)
real_mv=$(command -v mv)
cat >"$work/bin/cp" <<STUB
#!/bin/bash
[[ -e \$HOME/cp-fails ]] && exit 1
if [[ -e \$HOME/cp-fails-for ]]; then
  for arg in "\$@"; do [[ \$arg == *"\$(<"\$HOME/cp-fails-for")"* ]] && exit 1; done
fi
"$real_cp" "\$@" || exit
if [[ -e \$HOME/cp-drops-a-file ]]; then
  rm -f -- "\$(find "\${@: -1}" -type f | sort | head -n 1)"
fi
exit 0
STUB
cat >"$work/bin/mv" <<STUB
#!/bin/bash
for arg in "\$@"; do
  if [[ \$arg == "--exchange" && -e \$HOME/mv-no-exchange ]]; then echo "mv: unrecognized option '--exchange'" >&2; exit 1; fi
done
if [[ -e \$HOME/mv-fails-in && " \$* " != *" --exchange "* ]]; then
  for arg in "\$@"; do [[ \$arg == *.liminal-new.* ]] && exit 1; done
fi
exec "$real_mv" "\$@"
STUB
chmod +x "$work"/bin/*
export PATH="$work/bin:$PATH"

# ------------------------------------------------------------------ helpers

failures=0
checks=0
check() {
  checks=$((checks + 1))
  if [[ $1 == "$2" ]]; then return; fi
  failures=$((failures + 1))
  printf 'FAIL %s\n  got      %s\n  expected %s\n' "$3" "$1" "$2" >&2
}

all="clipboard dock emojis lock menu notifications osd reminders"
# What comes with the frame unless more is asked for: all but the lock screen.
seven="clipboard dock emojis menu notifications osd reminders"
state="$HOME/.local/state/liminal"

# A stock shell.json with Liminal as the bar and the plugin installed, on a
# machine that has not had Liminal before.
fresh() {
  rm -rf "${plugins:?}"/* "${plugins:?}"/.[!.]* "$HOME"/*.log "$HOME/sync.out" "$HOME/.config/omarchy/hooks" "$state"
  rm -f "$HOME/shell-is-down" "$HOME/omarchy-version" "$HOME/session-locked" "$HOME/lock-is-broken" "$HOME/lock-wont-enable" \
    "$HOME/cp-fails" "$HOME/cp-fails-for" "$HOME/cp-drops-a-file" "$HOME/mv-no-exchange" "$HOME/mv-fails-in"
  "$real_cp" -r "$plugin" "$plugins/$own"
  rm -rf "${plugins:?}/$own/.git"
  jq -n --arg own "$own" '{bar: {id: $own, layout: {left: [{id: "omarchy.menu"}, {id: "omarchy.workspaces"}], right: [{id: "omarchy.clock"}]}}, plugins: [], disabledPlugins: ["omarchy.idle"]}' >"$config"
}

# What the script asks of the frame (its stdout) goes to sync.out.
sync() { bash "$plugins/$own/bundle/sync.sh" "$@" 2>>"$HOME/sync.log" >>"$HOME/sync.out"; }
# The same script from the repo, for when the installed copy is gone.
sync_gone() { bash "$plugin/bundle/sync.sh" "$@" 2>>"$HOME/sync.log" >>"$HOME/sync.out"; }
# enter [lock] [companions]: the frame loading, with the Lock Screen switch
# "on", "off" or not set either way.
enter() { sync enter "$plugins/$own" "$plugins/$own" "${2:-on}" "$own" off "${1:-}"; }

# Names of the companions that are on, and of Omarchy's own that are off.
on() { omarchy-shell shell listPlugins | jq -r --arg own "$own" '[.[] | select(.firstParty | not) | select(.enabled) | .id | select(startswith($own + ".")) | ltrimstr($own + ".")] | sort | join(" ")'; }
off() { jq -r '[(.disabledPlugins // [])[] | select(. != "omarchy.idle") | ltrimstr("omarchy.")] | sort | join(" ")' "$config"; }
owed() { jq -r '(.cloneSourceRestores // []) | length' "$config"; }
folders() { find "$plugins" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort | tr '\n' ' ' | sed 's/ $//'; }
# The folders: a checksum, the one on record, what a run left lying beside
# them, and one file of a companion (in the plugins folder, or as carried).
sum() { bash "$plugin/bundle/sync.sh" sum "$1"; }
rec() { cat "$state/copies/$own.$1" 2>/dev/null; }
leftovers() { find "$plugins" -mindepth 1 -maxdepth 1 -name '.*' | wc -l; }
a_file() { find "$1" -name '*.qml' | sort | head -n 1; }
recorded_all() { local name; for name in "$@"; do [[ -n $(rec "$name") && $(rec "$name") == "$(sum "$plugins/$own.$name")" ]] || { echo "$name is not"; return; }; done; echo yes; }
told() { local n; n=$(grep -c -- "$1" "$HOME/notify.log" 2>/dev/null); echo "${n:-0}"; }
asked() { local n; n=$(grep -cxF -- "$1" "$HOME/sync.out" 2>/dev/null); echo "${n:-0}"; }
omarchys_lock() { jq -r 'if ((.disabledPlugins // []) | index("omarchy.lock")) != null then "off" else "on" end' "$config"; }
menu_button() { jq -r '[.bar.layout | to_entries[] | .value[] | .id | select(endswith("menu"))] | join(" ")' "$config"; }

# ------------------------------------------------------------------- enter

fresh
sync enter "$plugins/$own"
check "$(on)" "$seven" "enter: seven companions on, the lock screen not among them"
check "$(off)" "$seven" "enter: Omarchy's own seven switched off, its lock screen still on"
check "$(owed)" "7" "enter: each noted as owing its built-in"
check "$([[ -e $plugins/$own.lock ]] && echo there || echo none)" "none" "enter: the lock companion is not even copied in"
check "$(cat "$state/lock")" "new" "enter: noted as a machine that did not have Liminal's lock screen"
check "$(asked liminal:keep-lock)" "0" "enter: the frame is not asked to turn the lock screen setting on"
check "$(recorded_all $seven)" "yes" "enter: each copy made is on record, with its checksum"
check "$(leftovers)" "0" "enter: nothing left lying beside the folders"
check "$(menu_button)" "$own.menu" "enter: the menu's bar button is the companion's, in the same place"
check "$(diff -rq "$plugin/companions/osd" "$plugins/$own.osd" && echo same)" "same" "enter: a companion's folder is a copy of the one carried"
check "$(cat "$HOME/notify.log")" "Liminal is now the bar The menu, dock and window gaps are Liminal's too, the lock screen is not. Undo: omarchy bar reset" "enter for the first time: says what it changed, that the lock screen is not part of it, and the way back, and nothing else"
check "$(( $(wc -c <"$HOME/notify.log") < 125 ))" "1" "enter for the first time: short enough to be shown whole"

before=$(cat "$config")
rm -f "$HOME/notify.log"
sync enter "$plugins/$own"
check "$(cat "$config")" "$before" "enter again: nothing changes"
check "$([[ -e $HOME/notify.log ]] && echo told || echo quiet)" "quiet" "enter again: nothing is said twice, and no restart notice"

# An Omarchy other than the one the companions are copies of: said once for
# each release, and not at all with the companions off.
echo "4.7.0-2" >"$HOME/omarchy-version"
sync enter "$plugins/$own" "$plugins/$own" off
check "$([[ -e $HOME/notify.log ]] && echo told || echo quiet)" "quiet" "another Omarchy, companions off: nothing to say"
sync enter "$plugins/$own"
sync enter "$plugins/$own"
check "$(grep -cxF "Liminal was made for Omarchy 4.6.1 This is Omarchy 4.7.0. If the menu, dock or a picker misbehaves: omarchy bar reset" "$HOME/notify.log" 2>/dev/null)" "1" "another Omarchy: said once that Liminal was made for a different one, with the way back"
echo "4.7.1-1" >"$HOME/omarchy-version"
sync enter "$plugins/$own"
check "$(grep -c "This is Omarchy 4.7" "$HOME/notify.log" 2>/dev/null)" "2" "an Omarchy newer still: said once more"
echo "dev (abc1234)" >"$HOME/omarchy-version"
sync enter "$plugins/$own"
check "$(grep -c "This is Omarchy" "$HOME/notify.log" 2>/dev/null)" "2" "a development checkout: no release to compare, nothing said"
rm -f "$HOME/omarchy-version" "$HOME/notify.log"

echo "// changed" >>"$plugins/$own/companions/osd/Osd.qml"
sync enter "$plugins/$own"
check "$(diff -rq "$plugins/$own/companions/osd" "$plugins/$own.osd" && echo same)" "same" "enter after an update: the companion is replaced"
check "$(grep -c "restart shell" "$HOME/notify.log" 2>/dev/null)" "1" "enter after an update: says the shell needs a restart"
check "$(on)" "$seven" "enter after an update: still all on"
check "$(recorded_all $seven)" "yes" "enter after an update: the record has the new copy's checksum"
check "$(leftovers)" "0" "enter after an update: nothing left lying beside the folders"

fresh
sync enter "$plugins/$own" "$plugins/$own" "osd,menu"
check "$(on)" "menu osd" "companions: only the ones named go on"
check "$(off)" "menu osd" "companions: and only their built-ins go off"
sync enter "$plugins/$own" "$plugins/$own" "on"
check "$(on)" "$seven" "companions: on brings the rest, but for the lock screen"
sync enter "$plugins/$own" "$plugins/$own" "off"
check "$(on)" "" "companions: off switches them all off"
check "$(off)" "" "companions: and Omarchy's own are back"

# A built-in the user switched off themselves stays off, with no stand-in.
fresh
omarchy-shell -q shell setPluginEnabled omarchy.dock false >/dev/null
sync enter "$plugins/$own"
check "$(on)" "clipboard emojis menu notifications osd reminders" "a dock switched off by hand: no dock companion"
check "$(off)" "$seven" "a dock switched off by hand: stays off"

# Somebody else's stand-in keeps its built-in.
fresh
mkdir -p "$plugins/someone.osd"
jq -n '{id: "someone.osd", kinds: ["overlay"], omarchy: {clonedFrom: "omarchy.osd"}}' >"$plugins/someone.osd/manifest.json"
omarchy-shell -q shell setPluginEnabled someone.osd true >/dev/null
sync enter "$plugins/$own"
check "$(on)" "clipboard dock emojis menu notifications reminders" "another plugin's stand-in: Liminal's stays off"
check "$(omarchy-shell shell listPlugins | jq -r '.[] | select(.id == "someone.osd") | .enabled')" "true" "another plugin's stand-in: theirs stays on"

# A record left by folders deleted by hand: on by the record, built-in on too.
fresh
sync enter "$plugins/$own"
jq '.disabledPlugins = ["omarchy.idle"] | del(.cloneSourceRestores)' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
sync enter "$plugins/$own"
check "$(off)" "$seven" "stale records: the built-ins are switched off again"

# The menu companion's button gone from the bar while Liminal is the bar.
fresh
sync enter "$plugins/$own"
jq --arg id "$own.menu" '.bar.layout |= with_entries(.value |= map(select(.id != $id)))' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
check "$(on)" "clipboard dock emojis notifications osd reminders" "menu button taken off by hand: the companion reads as off"
sync enter "$plugins/$own"
check "$(on)" "$seven" "menu button taken off by hand: enter puts it back"

# ------------------------------------------------------------- the folders
# A companion's folder is replaced or removed only when Liminal made it and
# nobody has changed it since.

# Every copy this version carries is in the list of those Liminal has shipped
# (tests/shipped.sh writes it).
missing=""
for src in "$plugin"/companions/*/; do
  name=$(basename "$src")
  grep -qxF "$name $(sum "$src")" "$plugin/bundle/shipped.sums" || missing+="$name "
done
check "$missing" "" "the list of shipped copies has every companion as it is now (run tests/shipped.sh)"

# One the user edited.
fresh
enter
echo "// mine" >>"$(a_file "$plugins/$own.dock")"
mine=$(sum "$plugins/$own.dock")
echo "// newer" >>"$(a_file "$plugins/$own/companions/dock")"
rm -f "$HOME/notify.log"
enter
enter
check "$(sum "$plugins/$own.dock")" "$mine" "an edited folder: left exactly as it is, though a newer copy is carried"
check "$(told "Liminal left a folder as it is $own.dock was changed or is not Liminal's copy, so it is not updated.")" "1" "an edited folder: said, once"
check "$(told "restart shell")" "0" "an edited folder: nothing was updated, so no restart is asked for"
check "$(on)" "$seven" "an edited folder: still switched on"
check "$(leftovers)" "0" "an edited folder: nothing left lying beside it"
# Put back the way Liminal carries it, it is Liminal's to update again.
rm -rf "${plugins:?}/$own.dock"
"$real_cp" -r "$plugin/companions/dock" "$plugins/$own.dock"
enter
check "$(diff -rq "$plugins/$own/companions/dock" "$plugins/$own.dock" >/dev/null && echo same)" "same" "an edited folder put back as shipped: updated again"

# One Liminal did not make: a plugin of that name installed by someone else.
fresh
mkdir -p "$plugins/$own.osd"
jq -n --arg id "$own.osd" '{id: $id, name: "Their own", kinds: ["panel"], omarchy: {clonedFrom: "omarchy.osd"}}' >"$plugins/$own.osd/manifest.json"
echo "theirs" >"$plugins/$own.osd/Theirs.qml"
theirs=$(sum "$plugins/$own.osd")
enter
enter
check "$(sum "$plugins/$own.osd")" "$theirs" "a folder Liminal did not make: left exactly as it is"
check "$([[ -e $state/copies/$own.osd ]] && echo recorded || echo none)" "none" "a folder Liminal did not make: not taken into the record"
check "$(told "left a folder as it is")" "1" "a folder Liminal did not make: said, once"
check "$(recorded_all clipboard dock emojis menu notifications reminders)" "yes" "a folder Liminal did not make: the others are copied in and recorded as usual"

# A link to a folder elsewhere (a companion being worked on).
fresh
ln -s "$plugin/companions/osd" "$plugins/$own.osd"
enter
check "$([[ -L $plugins/$own.osd ]] && readlink "$plugins/$own.osd")" "$plugin/companions/osd" "a linked folder: still the link it was"

# Copies made before there was a record (0.11.1 and earlier). One that is,
# byte for byte, a copy Liminal shipped is taken on and updated.
fresh
enter
rm -rf "$state/copies"
enter
check "$(recorded_all $seven)" "yes" "no record, the folders as this version carries them: taken into the record"
fresh
"$real_cp" -r "$plugin/companions/osd" "$plugins/$own.osd"
echo "// as it was in an earlier release" >>"$(a_file "$plugins/$own.osd")"
echo "osd $(sum "$plugins/$own.osd")" >>"$plugins/$own/bundle/shipped.sums"
enter
check "$(diff -rq "$plugin/companions/osd" "$plugins/$own.osd" >/dev/null && echo same)" "same" "no record, a folder that is a copy an earlier release shipped: taken on and updated"
check "$(told "left a folder as it is")" "0" "no record, a shipped copy: nothing to say"

# The real thing, where the history is at hand: the folders 0.10.0 and
# 0.11.1 installed, all eight switched on and Liminal's lock screen in use,
# as it was then. This version takes them on, updates them and keeps the
# lock screen.
for release in 0.10.0:80adedc9faed50614d1550b2dd8498768ff5dc00 0.11.1:80ceea29987740ba14a082e6ad2919befdfffd60; do
  commit="${release#*:}"
  release="${release%%:*}"
  if ! git -C "$plugin" cat-file -e "$commit^{commit}" 2>/dev/null; then
    echo "skipped: an upgrade from $release's own folders (the history is not at hand)" >&2
    continue
  fi
  fresh
  rm -rf "$work/old" && mkdir "$work/old"
  git -C "$plugin" archive "$commit" companions | tar -x -C "$work/old"
  for name in $all; do
    "$real_cp" -r "$work/old/companions/$name" "$plugins/$own.$name"
    omarchy-shell -q shell setPluginEnabled "$own.$name" true >/dev/null
  done
  mkdir -p "$state" && echo yes >"$state/welcome"
  check "$(on)" "$all" "from $release: all eight on beforehand, as $release had them"
  enter
  check "$(on)" "$all" "from $release: all eight stay on, Liminal's lock screen with them"
  check "$(omarchys_lock)" "off" "from $release: Liminal's lock screen is still the one in use"
  same=""
  for name in $all; do diff -rq "$plugin/companions/$name" "$plugins/$own.$name" >/dev/null || same+="$name "; done
  check "$same" "" "from $release: each folder is taken on and replaced by this version's"
  check "$(recorded_all $all)" "yes" "from $release: and each is on record"
  check "$(told "restart shell")" "1" "from $release: says the shell needs a restart"
  check "$(told "left a folder as it is")" "0" "from $release: nothing is called changed"
  check "$(cat "$state/lock") $(asked liminal:keep-lock)" "keep 1" "from $release: noted as keeping its lock screen, and the frame asked to turn the setting on"
  check "$(leftovers)" "0" "from $release: nothing left lying beside the folders"
done

# A copy that fails leaves the old one working.
fresh
enter
echo "// newer" >>"$(a_file "$plugins/$own/companions/osd")"
before=$(sum "$plugins/$own.osd")
was=$(rec osd)
rm -f "$HOME/notify.log"
touch "$HOME/cp-fails"
enter
rm -f "$HOME/cp-fails"
check "$(sum "$plugins/$own.osd") $(rec osd)" "$before $was" "a copy that fails: the folder and its record are as they were"
check "$(leftovers) $(told "restart shell")" "0 0" "a copy that fails: nothing half-made left behind, no restart asked for"
check "$(on)" "$seven" "a copy that fails: the old one is still switched on"
touch "$HOME/cp-drops-a-file"
enter
rm -f "$HOME/cp-drops-a-file"
check "$(sum "$plugins/$own.osd") $(rec osd) $(leftovers)" "$before $was 0" "a copy that comes out a file short: not moved in, the old one stays"
# Where two folders cannot be exchanged in one step: the old one is moved
# aside, and back again if the new one will not go in.
touch "$HOME/mv-no-exchange" "$HOME/mv-fails-in"
enter
check "$(sum "$plugins/$own.osd") $(rec osd) $(leftovers)" "$before $was 0" "a new copy that will not move in: the old one is put back"
rm -f "$HOME/mv-fails-in"
enter
rm -f "$HOME/mv-no-exchange"
check "$(diff -rq "$plugins/$own/companions/osd" "$plugins/$own.osd" >/dev/null && echo same) $(leftovers)" "same 0" "moved aside and replaced, without the one-step exchange: the new copy is in"
check "$(recorded_all osd)" "yes" "and on record"
# In one step, where the system can.
echo "// newer still" >>"$(a_file "$plugins/$own/companions/osd")"
enter
check "$(diff -rq "$plugins/$own/companions/osd" "$plugins/$own.osd" >/dev/null && echo same) $(leftovers) $(recorded_all osd)" "same 0 yes" "replaced again: the new copy is in, and on record"

# A run cut short: a copy not yet moved in, and a folder moved aside.
mkdir "$plugins/.$own.osd.liminal-new.abc123"
"$real_mv" "$plugins/$own.dock" "$plugins/.$own.dock.liminal-old.abc123"
enter
check "$(leftovers)" "0" "a run cut short: what it left beside the folders is cleared"
check "$(diff -rq "$plugins/$own/companions/dock" "$plugins/$own.dock" >/dev/null && echo same)" "same" "a run cut short: the folder moved aside is back in its place"

# A first copy that fails: nothing half-made, and Omarchy's own stay.
fresh
touch "$HOME/cp-fails"
enter on
rm -f "$HOME/cp-fails"
check "$(folders)" "$own" "a first copy that fails: no companion folder is left half-made"
check "$(leftovers)" "0" "a first copy that fails: nothing beside it either"
check "$(on)/$(off)" "/" "a first copy that fails: Omarchy's own all stay, its lock screen too"
enter
check "$(on)" "$seven" "a first copy that fails: the next run copies them in"

# ---------------------------------------------------------- the lock screen
# Omarchy's own unless Liminal's is asked for, this Omarchy is one it is
# known to work with, its folder is the copy Liminal carries, and it answers.

fresh
enter on
check "$(on)" "$all" "the lock screen switched on: all eight on"
check "$(omarchys_lock)" "off" "the lock screen switched on: Liminal's stands in for Omarchy's"
check "$(recorded_all lock)" "yes" "the lock screen switched on: its copy is on record"
check "$(cat "$HOME/notify.log")" "Liminal is now the bar The menu, dock, lock screen and window gaps are Liminal's too. To go back: omarchy bar reset" "the lock screen switched on from the start: the first notification says so"
enter off
check "$(on)" "$seven" "the lock screen switched off again: Liminal's goes off"
check "$(omarchys_lock)" "on" "the lock screen switched off again: Omarchy's own is back"
check "$([[ -d $plugins/$own.lock ]] && echo kept)" "kept" "the lock screen switched off again: the folder stays for next time"
enter on
check "$(on) $(omarchys_lock)" "$all off" "the lock screen switched on once more: Liminal's again"

# `companions` has the last word: a list that names lock asks for it, and a
# list that does not leaves it out whatever the switch says.
fresh
enter "" "osd,lock"
check "$(on)" "lock osd" "lock named in companions: on, with no switch"
fresh
enter on "osd,menu"
check "$(on) $(omarchys_lock)" "menu osd on" "a list of companions without lock: Omarchy's lock screen stays, whatever the switch says"
fresh
enter on off
check "$(on) $(omarchys_lock)" " on" "companions off: Omarchy's lock screen stays, whatever the switch says"

# An Omarchy it is not known to work with: Omarchy's own stays, and a
# notification says why, once.
fresh
echo "4.7.0-1" >"$HOME/omarchy-version"
enter on
enter on
check "$(on)" "$seven" "an unknown Omarchy: Liminal's lock screen is not switched on"
check "$(omarchys_lock)" "on" "an unknown Omarchy: Omarchy's own lock screen stays"
check "$([[ -e $plugins/$own.lock ]] && echo there || echo none)" "none" "an unknown Omarchy: the lock companion is not copied in"
check "$(grep -cxF "Liminal's lock screen is off It is known to work with Omarchy 4.6.1, not 4.7.0. Omarchy's own lock screen is in use." "$HOME/notify.log")" "1" "an unknown Omarchy: says why, once"
check "$(( $(grep -F "lock screen is off" "$HOME/notify.log" | wc -c) < 125 ))" "1" "an unknown Omarchy: short enough to be shown whole"
echo "dev (abc1234)" >"$HOME/omarchy-version"
enter on
check "$(on) $(omarchys_lock)" "$seven on" "a development checkout of Omarchy: not a known release, Omarchy's lock screen stays"

# Omarchy moves on while Liminal's lock screen is in use: Omarchy's own
# comes back, and Liminal's returns on a release it knows.
fresh
enter on
echo "4.6.2-1" >"$HOME/omarchy-version"
enter on
check "$(on)" "$seven" "Omarchy updated under it: Liminal's lock screen goes off"
check "$(omarchys_lock)" "on" "Omarchy updated under it: Omarchy's own comes back"
check "$(told "lock screen is off It is known to work with Omarchy 4.6.1, not 4.6.2.")" "1" "Omarchy updated under it: says why"
rm -f "$HOME/omarchy-version"
enter on
check "$(on) $(omarchys_lock)" "$all off" "on a known release again: Liminal's lock screen is back"

# Its files cannot be copied.
fresh
echo "companions/lock" >"$HOME/cp-fails-for"
enter on
enter on
check "$(on) $(omarchys_lock)" "$seven on" "the lock companion cannot be copied: Omarchy's lock screen stays"
check "$(told "Liminal's lock screen is off Its files could not be copied. Omarchy's own lock screen is in use.")" "1" "the lock companion cannot be copied: says why, once"
check "$(folders | wc -w) $(leftovers)" "8 0" "the lock companion cannot be copied: no folder half-made"
rm -f "$HOME/cp-fails-for"
enter on
check "$(on) $(omarchys_lock)" "$all off" "the lock companion can be copied after all: Liminal's lock screen is on"
# An update to it that cannot be copied, while it is in use: not left running
# as an older copy than the frame's, Omarchy's own comes back.
echo "// newer" >>"$(a_file "$plugins/$own/companions/lock")"
before=$(sum "$plugins/$own.lock")
echo "companions/lock" >"$HOME/cp-fails-for"
enter on
check "$(on) $(omarchys_lock)" "$seven on" "an update to the lock companion cannot be copied: Omarchy's lock screen comes back"
check "$(sum "$plugins/$own.lock")" "$before" "an update to the lock companion cannot be copied: the old copy is as it was"
rm -f "$HOME/cp-fails-for"
enter on
check "$(on) $(omarchys_lock)" "$all off" "the update can be copied after all: Liminal's lock screen is on again"

# It will not switch on.
fresh
touch "$HOME/lock-wont-enable"
enter on
check "$(on) $(omarchys_lock)" "$seven on" "the lock companion will not switch on: Omarchy's lock screen stays"
check "$(told "Liminal's lock screen is off It could not be switched on. Omarchy's own lock screen is in use.")" "1" "the lock companion will not switch on: says why"

# It switches on by the shell's record, but no lock screen answers.
fresh
touch "$HOME/lock-is-broken"
echo "one run waits half a minute for a lock screen that never answers" >&2
enter on
check "$(on) $(omarchys_lock)" "$seven on" "the lock companion switched on but not answering: switched off again, Omarchy's lock screen back"
check "$(told "lock screen is off It could not be switched on.")" "1" "the lock companion switched on but not answering: says why"
rm -f "$HOME/lock-is-broken"
check "$(omarchy-shell lock isLocked)" "false" "the lock companion switched on but not answering: a lock screen answers afterwards"

# Its folder was edited: not Liminal's copy any more, so not used.
fresh
enter on
echo "// mine" >>"$(a_file "$plugins/$own.lock")"
mine=$(sum "$plugins/$own.lock")
enter on
enter on
check "$(on) $(omarchys_lock)" "$seven on" "an edited lock folder: not used, Omarchy's lock screen comes back"
check "$(sum "$plugins/$own.lock")" "$mine" "an edited lock folder: left exactly as it is"
check "$(told "Liminal's lock screen is off Its folder was changed or is not Liminal's copy. Omarchy's own lock screen is in use.")" "1" "an edited lock folder: says why, once"

# The session is locked: whichever lock screen is in use stays, for now.
fresh
enter on
touch "$HOME/session-locked"
before=$(cat "$config")
enter off
check "$(cat "$config")" "$before" "switched off while the session is locked: Liminal's lock screen is left in place"
check "$(asked liminal:retry)" "1" "switched off while the session is locked: the frame is asked to try again later"
rm -f "$HOME/session-locked"
enter off
check "$(on) $(omarchys_lock)" "$seven on" "unlocked: now it goes off, and Omarchy's own is back"
fresh
enter
touch "$HOME/session-locked"
before=$(cat "$config")
enter on
check "$(cat "$config")" "$before" "switched on while the session is locked: Omarchy's lock screen is left in place"
check "$([[ -e $plugins/$own.lock ]] && echo there || echo none)" "none" "switched on while the session is locked: nothing copied in yet"
rm -f "$HOME/session-locked"

# Omarchy's lock screen switched off by hand, Liminal's never on: not
# Liminal's to switch back on.
fresh
omarchy-shell -q shell setPluginEnabled omarchy.lock false >/dev/null
enter
check "$(omarchys_lock)" "off" "Omarchy's lock screen switched off by hand: stays off"

# Kept from before there was a switch (0.11.1 and earlier), decided once.
# In use at the time: kept on until the setting is written, then the
# setting's to decide.
fresh
enter on
rm -rf "$state/lock" "$state/copies" "$HOME/sync.out"
enter
check "$(on) $(omarchys_lock)" "$all off" "the lock screen in use before the switch: stays on with nothing set"
check "$(cat "$state/lock") $(asked liminal:keep-lock)" "keep 1" "the lock screen in use before the switch: noted, and the frame asked to turn the setting on"
enter
check "$(on) $(asked liminal:keep-lock)" "$all 2" "the setting not written yet: still on, and asked again"
enter on
check "$(on) $(cat "$state/lock")" "$all kept" "the setting written: on by the setting from here on"
enter
check "$(on) $(omarchys_lock)" "$seven on" "the setting taken out afterwards: off, as on any machine"
# Switched off before the setting was written: off it is.
fresh
enter on
rm -rf "$state/lock"
enter off
check "$(on) $(omarchys_lock) $(cat "$state/lock")" "$seven on kept" "kept from before, then switched off: off, and it stays off"
enter
check "$(on)" "$seven" "kept from before, then switched off: nothing set later does not bring it back"
# Liminal was not the bar while it was updated: its lock screen was the one
# in use before, so it is again.
fresh
enter on
enter on off
rm -rf "$state/lock" "$state/copies"
check "$(on) $([[ -f $state/welcome ]] && echo welcomed)" " welcomed" "Liminal disabled while updated: everything off beforehand"
enter
check "$(on) $(cat "$state/lock")" "$all keep" "Liminal disabled while updated: its lock screen is kept when it is the bar again"
# With the shell not answering, nothing is decided yet.
fresh
touch "$HOME/shell-is-down"
enter
check "$([[ -e $state/lock ]] && echo decided || echo open)" "open" "the shell not answering on the first run: whether to keep the lock screen is not decided yet"
rm -f "$HOME/shell-is-down"

# Leaving for another bar with Liminal's lock screen on: Omarchy's is back.
fresh
enter on
jq '.bar.id = "omarchy.bar"' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
sync leave "$plugins/$own" "$config" ""
check "$(on)/$(off)" "/" "leave for another bar with the lock screen on: every companion off, Omarchy's lock screen and the rest back"

# ------------------------------------------------- update automatically

hooks="$HOME/.config/omarchy/hooks/post-update.d"
hook="$hooks/liminal-update"
others() { find "$hooks" -mindepth 1 ! -name liminal-update -printf '%f=' -exec cat {} \; 2>/dev/null | sort; }

fresh
sync enter "$plugins/$own"
check "$([[ -e $hooks ]] && echo there || echo none)" "none" "update automatically, never turned on: nothing is put among the hooks"
sync enter "$plugins/$own" "$plugins/$own" on "$own" off
check "$([[ -e $hooks ]] && echo there || echo none)" "none" "update automatically off: nothing is put among the hooks"

mkdir -p "$hooks"
printf '#!/bin/bash\necho mine\n' >"$hooks/mine"
printf '# a sample\n' >"$hooks/post-update.sample"
theirs=$(others)
sync enter "$plugins/$own" "$plugins/$own" on "$own" on
check "$([[ -f $hook && -x $hook ]] && echo there)" "there" "update automatically on: the script is among the post-update hooks, and can be run"
check "$(grep -c '^id="'"$own"'"$' "$hook")" "1" "update automatically on: the script names this plugin"
check "$(grep -c '@ID@' "$hook")" "0" "update automatically on: nothing left to fill in"
check "$(bash -n "$hook" && echo parses)" "parses" "update automatically on: the script is sound bash"
check "$(others)" "$theirs" "update automatically on: the other hooks are as they were"
stamp=$(stat -c %Y.%i "$hook")
sync enter "$plugins/$own" "$plugins/$own" on "$own" on
check "$(stat -c %Y.%i "$hook")" "$stamp" "update automatically on, again: the script is not written twice"
printf '# older\n# liminal:update-hook\n' >"$hook"
sync enter "$plugins/$own" "$plugins/$own" on "$own" on
check "$(grep -c '^id="'"$own"'"$' "$hook")" "1" "update automatically on, an older script there: replaced by this one"
sync enter "$plugins/$own" "$plugins/$own" on "$own" off
check "$([[ -e $hook ]] && echo there || echo gone)" "gone" "update automatically turned off: the script goes"
check "$(others)" "$theirs" "update automatically turned off: the other hooks are as they were"

# A file of that name that is not Liminal's.
printf '#!/bin/bash\necho not liminal\n' >"$hook"
sync enter "$plugins/$own" "$plugins/$own" on "$own" on
check "$(cat "$hook")" $'#!/bin/bash\necho not liminal' "someone else's file of that name: not written over"
sync enter "$plugins/$own" "$plugins/$own" on "$own" off
check "$(cat "$hook")" $'#!/bin/bash\necho not liminal' "someone else's file of that name: not removed"
rm -f "$hook"

# ------------------------------------------------------------------- leave

echo "leave runs take a few seconds each" >&2

# What the frame hands over as it unloads, for the styles: the Lua that takes
# the glass blur out of Hyprland, the user's menu file, and the script that
# takes Liminal's rows out of it (style/MenuEntry.js).
menu_script=$(node -e 'const source = require("fs").readFileSync(process.argv[1], "utf8").replace(/^\.pragma library\s*$/m, ""); process.stdout.write(new Function(source + "\nreturn SCRIPT")())' "$plugin/style/MenuEntry.js")
menu="$work/omarchy-menu.jsonc"
menu_with_rows=$'{\n  // liminal:begin\n  "appearance.liminal": { "label": "Liminal" },\n  // liminal:end\n  "tools.mine": { "label": "Mine" },\n}'
menu_without=$'{\n  "tools.mine": { "label": "Mine" },\n}'

# Still the bar (the shell restarted, or reloaded the frame): nothing changes.
fresh
mkdir -p "$hooks"
printf '#!/bin/bash\necho mine\n' >"$hooks/mine"
theirs=$(others)
sync enter "$plugins/$own" "$plugins/$own" on "$own" on
before=$(cat "$config")
printf '%s\n' "$menu_with_rows" >"$menu"
sync leave "$plugins/$own" "$config" "return 1" "" "return 2" "$menu" "$menu_script"
check "$(cat "$config")" "$before" "leave while still the bar: nothing changes"
check "$([[ -e $HOME/hyprctl.log ]] && echo sent || echo quiet)" "quiet" "leave while still the bar: Hyprland is left alone, its blur rules too"
check "$(cat "$menu")" "$menu_with_rows" "leave while still the bar: Liminal's menu rows stay"
check "$([[ -f $hook ]] && echo there)" "there" "leave while still the bar: the update script stays"

# Another bar took over.
jq '.bar.id = "omarchy.bar"' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
sync leave "$plugins/$own" "$config" "return 1" "" "return 2" "$menu" "$menu_script"
check "$(on)" "" "leave for another bar: companions off"
check "$(off)" "" "leave for another bar: Omarchy's own back"
check "$(menu_button)" "omarchy.menu" "leave for another bar: Omarchy's menu button back in its place"
check "$(cat "$HOME/hyprctl.log")" $'repl return 1\nrepl return 2' "leave for another bar: Hyprland handed its window settings, and the glass blur taken out"
check "$(cat "$menu")" "$menu_without" "leave for another bar: Liminal's menu rows go, the user's stay"
check "$(folders | wc -w)" "8" "leave for another bar: the folders stay for next time"
check "$([[ -e $hook ]] && echo there || echo gone)" "gone" "leave for another bar: the update script goes"
check "$(others)" "$theirs" "leave for another bar: the other hooks are as they were"
jq '.bar.id = $own | .bar.liminal = {autoUpdate: true}' --arg own "$own" "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
sync enter "$plugins/$own" "$plugins/$own" on "$own" on
check "$([[ -x $hook ]] && echo there)" "there" "the bar again with the setting kept: the update script is back"

# `omarchy bar defaults`: the bar's whole subtree replaced, so the menu
# companion's button is gone and it reads as off, with Omarchy's menu still
# switched off on its account.
fresh
sync enter "$plugins/$own"
jq '.bar = {layout: {left: [{id: "omarchy.menu"}, {id: "omarchy.workspaces"}]}}' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
sync leave "$plugins/$own" "$config" ""
check "$(off)" "" "leave after bar defaults: nothing of Omarchy's left switched off, the menu included"
check "$(owed)" "0" "leave after bar defaults: nothing still owed"

# The shell is not answering: nothing is done, and nothing breaks.
fresh
sync enter "$plugins/$own"
jq '.bar.id = "omarchy.bar"' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
touch "$HOME/shell-is-down"
before=$(cat "$config")
sync leave "$plugins/$own" "$config" ""
check "$(cat "$config")" "$before" "leave with no shell answering: nothing changes"
rm -f "$HOME/shell-is-down"

# Removed: Liminal's folder is gone.
fresh
mkdir -p "$hooks"
printf '#!/bin/bash\necho mine\n' >"$hooks/mine"
theirs=$(others)
sync enter "$plugins/$own" "$plugins/$own" on "$own" on on
check "$(folders | wc -w)" "9" "before removal: Liminal and its eight companions, the lock screen's too"
jq '.bar.liminal = {style: "dark-glass"} | .bar.id = "omarchy.bar"' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
rm -rf "${plugins:?}/$own"
printf '%s\n' "$menu_with_rows" >"$menu"
sync_gone leave "$plugins/$own" "$config" "" "$own" "return 2" "$menu" "$menu_script"
check "$(cat "$menu")" "$menu_without" "leave after removal: Liminal's menu rows go too"
check "$(folders)" "" "leave after removal: the companions' folders go too, each a copy Liminal made and nobody changed"
check "$(told "Liminal was removed")" "0" "leave after removal: nothing was kept, so nothing is said"
check "$([[ -e $hook ]] && echo there || echo gone)" "gone" "leave after removal: the update script goes too"
check "$(others)" "$theirs" "leave after removal: the other hooks are as they were"
check "$([[ -e $HOME/.local/state/liminal ]] && echo kept || echo gone)" "gone" "leave after removal: what Liminal had noted as said goes too"
check "$(off)" "" "leave after removal: Omarchy's own all back"
check "$(owed)" "0" "leave after removal: nothing still owed"
check "$(jq -c '.bar.liminal // "gone"' "$config")" '"gone"' "leave after removal: Liminal's settings taken out of shell.json"
check "$(jq -r '.disabledPlugins | join(" ")' "$config")" "omarchy.idle" "leave after removal: what the user had switched off stays off"

# Removed, with one companion's folder edited and another replaced by a
# plugin of the same name that is not Liminal's: those two stay.
fresh
enter on
echo "// mine" >>"$(a_file "$plugins/$own.dock")"
mine=$(sum "$plugins/$own.dock")
rm -rf "${plugins:?}/$own.osd" && mkdir "$plugins/$own.osd"
jq -n --arg id "$own.osd" '{id: $id, name: "Their own", kinds: ["panel"], omarchy: {clonedFrom: "omarchy.osd"}}' >"$plugins/$own.osd/manifest.json"
theirs=$(sum "$plugins/$own.osd")
jq '.bar.id = "omarchy.bar"' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
rm -rf "${plugins:?}/$own" "$HOME/notify.log"
sync_gone leave "$plugins/$own" "$config" "" "$own"
check "$(folders)" "$own.dock $own.osd" "removal: an edited folder and one Liminal did not make stay, the other six go"
check "$(sum "$plugins/$own.dock") $(sum "$plugins/$own.osd")" "$mine $theirs" "removal: and they are exactly as they were"
check "$(on)/$(off)" "/" "removal: both are switched off, and Omarchy's own are all back"
check "$(told "Liminal was removed 2 plugin folder(s) named $own.\* were changed or not Liminal's copies, and were kept.")" "1" "removal: says that two were kept"

# Removed with no record at all (the state folder deleted by hand): nothing
# says which folders Liminal made, so all stay.
fresh
enter
jq '.bar.id = "omarchy.bar"' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
rm -rf "${plugins:?}/$own" "$state"
sync_gone leave "$plugins/$own" "$config" "" "$own"
check "$(folders | wc -w)" "7" "removal with no record: no folder is removed on its name alone"
check "$(on)/$(off)" "/" "removal with no record: they are switched off all the same, and Omarchy's own are back"

# Removed with the companions' folders already gone as well (deleted by hand).
fresh
sync enter "$plugins/$own"
jq '.bar.id = "omarchy.bar"' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
rm -rf "${plugins:?}"/*
sync_gone leave "$plugins/$own" "$config" "" "$own"
check "$(off)" "" "leave after everything was deleted by hand: Omarchy's own switched back on"

# A symlinked shell.json stays a symlink.
fresh
sync enter "$plugins/$own"
mv "$config" "$work/real-shell.json"
ln -s "$work/real-shell.json" "$config"
jq '.bar.liminal = {style: "light-glass"} | .bar.id = "omarchy.bar"' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
rm -rf "${plugins:?}/$own"
sync_gone leave "$plugins/$own" "$config" "" "$own"
check "$([[ -L $config ]] && echo link)" "link" "a symlinked shell.json is still a symlink"
check "$(jq -c '.bar.liminal // "gone"' "$work/real-shell.json")" '"gone"' "and was cleaned through the link"
rm -f "$config"

check "$(cat "$HOME/asked-to-lock.log" 2>/dev/null)" "" "nothing was ever asked to lock the screen"

if (( failures )); then
  echo "$failures of $checks checks failed" >&2
  [[ -s $HOME/sync.log ]] && { echo "sync.sh said:" >&2; sort -u "$HOME/sync.log" | head -20 >&2; }
  exit 1
fi
echo "ok: $checks checks"
