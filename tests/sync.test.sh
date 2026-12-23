#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
#
# Runs bundle/sync.sh in a HOME of its own against a stand-in for the Omarchy
# shell, and checks what it leaves behind: which companions are on, which of
# Omarchy's own are switched off, and what is left in the plugins folder and
# in shell.json. The running shell and the real HOME are not touched.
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
[[ ${1:-} == "shell" ]] || exit 1
config="$HOME/.config/omarchy/shell.json"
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
  ping) [[ -e $HOME/shell-is-down ]] && exit 1; echo ok ;;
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

# A stock shell.json with Liminal as the bar and the plugin installed.
fresh() {
  rm -rf "${plugins:?}"/* "$HOME"/*.log "$HOME/shell-is-down" "$HOME/.config/omarchy/hooks"
  cp -r "$plugin" "$plugins/$own"
  rm -rf "${plugins:?}/$own/.git"
  jq -n --arg own "$own" '{bar: {id: $own, layout: {left: [{id: "omarchy.menu"}, {id: "omarchy.workspaces"}], right: [{id: "omarchy.clock"}]}}, plugins: [], disabledPlugins: ["omarchy.idle"]}' >"$config"
}

sync() { bash "$plugins/$own/bundle/sync.sh" "$@" 2>>"$HOME/sync.log"; }
# The same script from the repo, for when the installed copy is gone.
sync_gone() { bash "$plugin/bundle/sync.sh" "$@" 2>>"$HOME/sync.log"; }

# Names of the companions that are on, and of Omarchy's own that are off.
on() { omarchy-shell shell listPlugins | jq -r --arg own "$own" '[.[] | select(.firstParty | not) | select(.enabled) | .id | select(startswith($own + ".")) | ltrimstr($own + ".")] | sort | join(" ")'; }
off() { jq -r '[(.disabledPlugins // [])[] | select(. != "omarchy.idle") | ltrimstr("omarchy.")] | sort | join(" ")' "$config"; }
owed() { jq -r '(.cloneSourceRestores // []) | length' "$config"; }
folders() { find "$plugins" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort | tr '\n' ' ' | sed 's/ $//'; }
menu_button() { jq -r '[.bar.layout | to_entries[] | .value[] | .id | select(endswith("menu"))] | join(" ")' "$config"; }

# ------------------------------------------------------------------- enter

fresh
sync enter "$plugins/$own"
check "$(on)" "$all" "enter: all eight companions on"
check "$(off)" "$all" "enter: Omarchy's own eight switched off"
check "$(owed)" "8" "enter: each noted as owing its built-in"
check "$(menu_button)" "$own.menu" "enter: the menu's bar button is the companion's, in the same place"
check "$(diff -rq "$plugin/companions/osd" "$plugins/$own.osd" && echo same)" "same" "enter: a companion's folder is a copy of the one carried"
check "$(cat "$HOME/notify.log")" "Liminal is now the bar The menu, dock, lock screen and window gaps are Liminal's too. To go back: omarchy bar reset" "enter for the first time: says what it changed and the way back, and nothing else"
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
check "$(grep -cxF "Liminal was made for Omarchy 4.6.1 This is Omarchy 4.7.0. If the menu, dock or lock screen misbehaves: omarchy bar reset" "$HOME/notify.log" 2>/dev/null)" "1" "another Omarchy: said once that Liminal was made for a different one, with the way back"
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
check "$(on)" "$all" "enter after an update: still all on"

fresh
sync enter "$plugins/$own" "$plugins/$own" "osd,menu"
check "$(on)" "menu osd" "companions: only the ones named go on"
check "$(off)" "menu osd" "companions: and only their built-ins go off"
sync enter "$plugins/$own" "$plugins/$own" "on"
check "$(on)" "$all" "companions: on brings the rest"
sync enter "$plugins/$own" "$plugins/$own" "off"
check "$(on)" "" "companions: off switches them all off"
check "$(off)" "" "companions: and Omarchy's own are back"

# A built-in the user switched off themselves stays off, with no stand-in.
fresh
omarchy-shell -q shell setPluginEnabled omarchy.dock false >/dev/null
sync enter "$plugins/$own"
check "$(on)" "clipboard emojis lock menu notifications osd reminders" "a dock switched off by hand: no dock companion"
check "$(off)" "$all" "a dock switched off by hand: stays off"

# Somebody else's stand-in keeps its built-in.
fresh
mkdir -p "$plugins/someone.osd"
jq -n '{id: "someone.osd", kinds: ["overlay"], omarchy: {clonedFrom: "omarchy.osd"}}' >"$plugins/someone.osd/manifest.json"
omarchy-shell -q shell setPluginEnabled someone.osd true >/dev/null
sync enter "$plugins/$own"
check "$(on)" "clipboard dock emojis lock menu notifications reminders" "another plugin's stand-in: Liminal's stays off"
check "$(omarchy-shell shell listPlugins | jq -r '.[] | select(.id == "someone.osd") | .enabled')" "true" "another plugin's stand-in: theirs stays on"

# A record left by folders deleted by hand: on by the record, built-in on too.
fresh
sync enter "$plugins/$own"
jq '.disabledPlugins = ["omarchy.idle"] | del(.cloneSourceRestores)' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
sync enter "$plugins/$own"
check "$(off)" "$all" "stale records: the built-ins are switched off again"

# The menu companion's button gone from the bar while Liminal is the bar.
fresh
sync enter "$plugins/$own"
jq --arg id "$own.menu" '.bar.layout |= with_entries(.value |= map(select(.id != $id)))' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
check "$(on)" "clipboard dock emojis lock notifications osd reminders" "menu button taken off by hand: the companion reads as off"
sync enter "$plugins/$own"
check "$(on)" "$all" "menu button taken off by hand: enter puts it back"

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
check "$(folders | wc -w)" "9" "leave for another bar: the folders stay for next time"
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
sync enter "$plugins/$own" "$plugins/$own" on "$own" on
jq '.bar.liminal = {style: "dark-glass"} | .bar.id = "omarchy.bar"' "$config" >"$work/tmp.json" && cat "$work/tmp.json" >"$config"
rm -rf "${plugins:?}/$own"
printf '%s\n' "$menu_with_rows" >"$menu"
sync_gone leave "$plugins/$own" "$config" "" "$own" "return 2" "$menu" "$menu_script"
check "$(cat "$menu")" "$menu_without" "leave after removal: Liminal's menu rows go too"
check "$(folders)" "" "leave after removal: the companions' folders go too"
check "$([[ -e $hook ]] && echo there || echo gone)" "gone" "leave after removal: the update script goes too"
check "$(others)" "$theirs" "leave after removal: the other hooks are as they were"
check "$([[ -e $HOME/.local/state/liminal ]] && echo kept || echo gone)" "gone" "leave after removal: what Liminal had noted as said goes too"
check "$(off)" "" "leave after removal: Omarchy's own all back"
check "$(owed)" "0" "leave after removal: nothing still owed"
check "$(jq -c '.bar.liminal // "gone"' "$config")" '"gone"' "leave after removal: Liminal's settings taken out of shell.json"
check "$(jq -r '.disabledPlugins | join(" ")' "$config")" "omarchy.idle" "leave after removal: what the user had switched off stays off"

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

if (( failures )); then
  echo "$failures of $checks checks failed" >&2
  [[ -s $HOME/sync.log ]] && { echo "sync.sh said:" >&2; sort -u "$HOME/sync.log" | head -20 >&2; }
  exit 1
fi
echo "ok: $checks checks"
