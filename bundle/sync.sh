#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
#
# Puts what Liminal carries beside itself, and takes it away again.
#
# Omarchy sends its menu, on-screen display, notifications, dock, lock
# screen, emoji, reminder and clipboard calls to the built-in plugin of that
# name, or to one plugin that stands in for it (`omarchy.clonedFrom` in its
# manifest, one built-in per plugin). So the eight that draw inside the frame
# cannot be part of Liminal's own manifest: they are small plugins in
# companions/, one folder each, which this copies
# into the plugins folder beside Liminal and switches on. Switching one on is
# the shell's doing, and so is putting Omarchy's own back when it goes off.
#
#   sync.sh enter <plugin-dir> [code-dir] [companions] [id] [auto-update]
#       Liminal has become the bar. Copy in and switch on the companions.
#       code-dir is where companions/ and bundle/ are, the plugin's folder
#       unless said. companions is "on", "off" (those that are on go back
#       off) or the ones wanted, by name with commas between: "osd,menu".
#       id is the plugin's id, the name of its folder unless said.
#       auto-update is "on" or "off" (unless said): on puts
#       bundle/update-hook.sh among Omarchy's post-update hooks, off takes
#       it out.
#   sync.sh leave <plugin-dir> <shell.json> [lua] [id] [glass-lua] [menu-file] [menu-script]
#       Liminal's frame was unloaded. If it is still the bar a moment later
#       (the shell restarted, or reloaded it), nothing happens. If another bar
#       took over or the plugin was disabled, the companions go off and
#       Omarchy's own come back, and Hyprland is sent the Lua given, which
#       hands it back its own window gaps, and glass-lua, which takes out the
#       blur rules of the glass styles (both style/Hypr.js). menu-script is
#       run on menu-file to take Liminal's rows out of the user's menu
#       (style/MenuEntry.js), and the post-update hook is taken out. If
#       Liminal's files are gone, the
#       companions' are removed too, any of Omarchy's own left switched off
#       with nothing standing in is switched back on, and Liminal's settings
#       are taken out of shell.json.
#
# Run by bundle/Bundle.qml. Safe to run by hand.

set -u

mode="${1:-}"
plugin="${2:-}"
plugin="${plugin%/}"
[[ -n $mode && -n $plugin ]] || { echo "usage: sync.sh enter|leave <plugin-dir> ..." >&2; exit 2; }

plugins=$(dirname -- "$plugin")
own="${5:-}"
[[ -n $own ]] || own=$(basename -- "$plugin")
# Under `bar` in shell.json: Liminal's settings (style/Settings.js).
settings_key="liminal"
shell_config="$HOME/.config/omarchy/shell.json"

# Where Liminal keeps what it has already told the user, to say it once.
state="${XDG_STATE_HOME:-$HOME/.local/state}/liminal"
# The Omarchy release the companions are copies of.
made_for="4.6.1"

# Update Automatically: one file of Liminal's among Omarchy's post-update
# hooks, known by the line it carries. No other file there is touched, and a
# file of that name without the line is someone else's and is left alone.
hook="$HOME/.config/omarchy/hooks/post-update.d/liminal-update"
hook_mark="# liminal:update-hook"

hook_ours() { [[ -f $hook && ! -L $hook ]] && grep -qF -- "$hook_mark" "$hook" 2>/dev/null; }

# hook_in <code-dir>: written from bundle/update-hook.sh, with the plugin's id.
hook_in() {
  local template="$1/bundle/update-hook.sh" text tmp
  [[ -f $template && $own =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || return 0
  if [[ -e $hook || -L $hook ]] && ! hook_ours; then
    echo "liminal: $hook is not Liminal's; it was left as it is, so Liminal will not update itself" >&2
    return 0
  fi
  text=$(<"$template") || return 0
  text="${text//@ID@/$own}"
  [[ -f $hook && $(<"$hook") == "$text" && -x $hook ]] && return 0
  mkdir -p -- "${hook%/*}" || return 0
  tmp=$(mktemp "$hook.XXXXXX") || return 0
  if printf '%s\n' "$text" >"$tmp" && chmod 755 "$tmp"; then
    mv -f -- "$tmp" "$hook"
  else
    rm -f -- "$tmp"
  fi
}

hook_out() {
  hook_ours && rm -f -- "$hook"
  return 0
}

# said <name> [value]: true when this was said before (for this value). When
# it was not, it is recorded as said now; if that cannot be recorded it counts
# as said, so that nothing is repeated at every start.
said() {
  local file="$state/$1" value="${2:-yes}"
  [[ -f $file && $(<"$file") == "$value" ]] && return 0
  { mkdir -p -- "$state" && printf '%s\n' "$value" >"$file"; } 2>/dev/null || return 0
  return 1
}

# tell <headline> <text>. A notification shows two lines of its text, about
# a hundred characters: what matters has to be inside that.
tell() { omarchy-notification-send "$1" "$2" >/dev/null 2>&1; }

# switched_off <id>: the shell's own record that a plugin is switched off.
# (What it lists as "enabled" means "on the bar" for one with a bar button.)
switched_off() {
  jq -e --arg id "$1" '(.disabledPlugins // []) | index($id) != null' "$shell_config" >/dev/null 2>&1
}

# owed <id>: the shell's record that a stand-in holds its built-in off, and
# owes it its place back. It outlasts the stand-in reading as off: one with a
# bar button (the menu) reads as off once the button is gone from the bar,
# which `omarchy bar defaults` does to it.
owed() {
  jq -e --arg id "$1" '(.cloneSourceRestores // []) | index($id) != null' "$shell_config" >/dev/null 2>&1
}

listed() { omarchy-shell shell listPlugins 2>/dev/null; }

# Ids of the companions installed beside Liminal.
installed_companions() {
  local dir
  for dir in "$plugins/$own".*/; do
    [[ -f ${dir}manifest.json ]] || continue
    basename -- "$dir"
  done
}

switch() { omarchy-shell -q shell setPluginEnabled "$1" "$2" >/dev/null 2>&1; }

# is_enabled <list> <id>
is_enabled() { [[ $(jq -r --arg id "$2" '.[] | select(.id == $id) | .enabled' <<<"$1" 2>/dev/null) == "true" ]]; }

# stand_in <list> <built-in> [not-this-id]: another enabled plugin standing in for it.
stand_in() {
  jq -r --arg source "$2" --arg not "${3:-}" \
    '[.[] | select(.clonedFrom == $source and .id != $not and .enabled)][0].id // ""' <<<"$1" 2>/dev/null
}

companions_off() {
  local list id
  list=$(listed) || return 0
  for id in $(installed_companions); do
    { is_enabled "$list" "$id" || owed "$id"; } && switch "$id" false
  done
}

enter() {
  local code="${1:-$plugin}" want="${2:-on}" auto="${3:-off}"
  local src id name dest changed=0 updated=0 list source other try missing
  code="${code%/}"

  if [[ $auto == "on" ]]; then hook_in "$code"; else hook_out; fi

  wanted() {
    [[ $want == "on" ]] && return 0
    [[ $want == "off" ]] && return 1
    [[ ",$want," == *",$1,"* ]]
  }

  for src in "$code"/companions/*/; do
    [[ -f ${src}manifest.json ]] || continue
    id=$(jq -r '.id // ""' "${src}manifest.json")
    [[ $id == "$own".* && $id != */* ]] || continue
    wanted "${id#"$own".}" || continue
    dest="$plugins/$id"
    if ! diff -rq "$src" "$dest" >/dev/null 2>&1; then
      [[ -d $dest ]] && updated=1
      rm -rf -- "$dest"
      cp -r -- "$src" "$dest" && changed=1
    fi
  done

  if (( changed )); then
    omarchy-shell -q shell rescanPlugins >/dev/null 2>&1
    # The scan is not instant: wait until the shell lists what was copied.
    for try in {1..40}; do
      list=$(listed)
      missing=0
      for id in $(installed_companions); do
        jq -e --arg id "$id" 'any(.[]; .id == $id)' <<<"$list" >/dev/null 2>&1 || missing=1
      done
      (( missing )) || break
      sleep 0.25
    done
  fi

  list=$(listed) || return 0
  for id in $(installed_companions); do
    name="${id#"$own".}"
    if ! wanted "$name"; then
      { is_enabled "$list" "$id" || owed "$id"; } && switch "$id" false
      continue
    fi
    # From its own manifest: the shell's list may not have it yet.
    source=$(jq -r '.omarchy.clonedFrom // ""' "$plugins/$id/manifest.json" 2>/dev/null)
    [[ -n $source ]] || continue
    if is_enabled "$list" "$id"; then
      # On by the shell's record, with its built-in on as well: the record
      # is left from a Liminal whose folders were deleted by hand. Said
      # again, the shell switches the built-in off.
      [[ -n $source ]] && ! switched_off "$source" && switch "$id" true
      continue
    fi
    # Another plugin already stands in for this built-in: it stays in
    # charge. Two stand-ins for one built-in would both run.
    other=$(stand_in "$list" "$source" "$id")
    if [[ -n $other ]]; then
      echo "liminal: $source is already replaced by $other; leaving $id off" >&2
      continue
    fi
    # The built-in is switched off and nothing stands in for it: that was
    # someone's choice (no dock, say), and it stays. Unless it is off on this
    # companion's account, whose bar button went missing: back it goes.
    if [[ -n $source ]] && switched_off "$source" && ! owed "$id"; then
      echo "liminal: $source is switched off; leaving $id off" >&2
      continue
    fi
    switch "$id" true
  done

  # A shell that is running keeps the code it has loaded from a folder, and
  # will not load a file added to that folder since. A companion replaced by
  # a newer one is only whole after the shell restarts.
  if (( updated )); then
    tell "Liminal" "Liminal was updated. To finish, run: omarchy restart shell"
  fi

  # Said once: what becoming the bar changed, and the way back.
  if ! said welcome; then
    tell "Liminal is now the bar" "The menu, dock, lock screen and window gaps are Liminal's too. To go back: omarchy bar reset"
  fi

  # Said once for each Omarchy release other than the one the companions are
  # copies of: they stand in for Omarchy's own, which may have moved on.
  local running
  running=$(omarchy-version 2>/dev/null)
  running="${running%%-*}"
  if [[ $want != "off" && $running =~ ^[0-9]+(\.[0-9]+)+$ && $running != "$made_for" ]] && ! said omarchy "$running"; then
    tell "Liminal was made for Omarchy $made_for" "This is Omarchy $running. If the menu, dock or lock screen misbehaves: omarchy bar reset"
  fi
}

# Hyprland's own window gaps, borders and rounding back.
windows_own() {
  [[ -n $1 ]] && hyprctl repl "$1" >/dev/null 2>&1
  return 0
}

# What the styles put outside the shell, taken away: the blur rules of the
# glass styles in Hyprland, and Liminal's rows in the user's menu file.
style_out() {
  [[ -n $1 ]] && hyprctl repl "$1" >/dev/null 2>&1
  [[ -n $2 && -n $3 ]] && bash -c "$3" liminal "$2" >/dev/null 2>&1
  return 0
}

# A built-in whose stand-in was one of Liminal's companions, left switched
# off with nothing standing in for it (the companion's folder went before it
# could be switched off): switched back on. The shell keeps the list of
# stand-ins that owe their built-in this, in shell.json.
heal() {
  local config="$1" list id source
  [[ -f $config ]] || return 0
  list=$(listed) || return 0
  for id in $(jq -r --arg own "$own" '(.cloneSourceRestores // [])[] | select(startswith($own + "."))' "$config" 2>/dev/null); do
    is_enabled "$list" "$id" && continue
    source="omarchy.${id#"$own".}"
    switched_off "$source" || continue
    [[ -n $(stand_in "$list" "$source") ]] && continue
    switch "$source" true
  done
}

# Liminal's settings out of shell.json, written the way Omarchy's own
# commands write it (omarchy-shell-config): to a file beside it that then
# takes its place, so the shell never reads half of one, and where a symlink
# points, so a symlinked one stays a symlink.
forget() {
  local config="$1" target tmp
  [[ -f $config ]] || return 0
  jq -e --arg key "$settings_key" '(.bar | type) == "object" and (.bar | has($key))' "$config" >/dev/null 2>&1 || return 0
  target=$(readlink -f -- "$config" 2>/dev/null) || target=""
  [[ -n $target && -w ${target%/*} ]] || target="$config"
  tmp=$(mktemp "$target.XXXXXX") || return 0
  if jq --arg key "$settings_key" 'del(.bar[$key])' "$config" >"$tmp" && [[ -s $tmp ]]; then
    chmod --reference="$target" "$tmp" 2>/dev/null
    mv -f -- "$tmp" "$target"
  else
    rm -f -- "$tmp"
  fi
}

leave() {
  local config="${1:-}" lua="${2:-}" glass="${3:-}" menu="${4:-}" menu_script="${5:-}" try alive=0 id list

  sleep 3
  # A shell that is restarting needs a moment before it answers.
  for try in {1..20}; do
    omarchy-shell shell ping >/dev/null 2>&1 && { alive=1; break; }
    sleep 0.5
  done
  (( alive )) || exit 0

  if [[ -f $plugin/manifest.json ]]; then
    # Still installed. Still the bar: the shell restarted, or reloaded it.
    [[ -f $config && $(jq -r '.bar.id // ""' "$config" 2>/dev/null) == "$own" ]] && exit 0
    windows_own "$lua"
    style_out "$glass" "$menu" "$menu_script"
    hook_out
    companions_off
    exit 0
  fi

  # Removed: the companions go with it, each once it is switched off.
  windows_own "$lua"
  style_out "$glass" "$menu" "$menu_script"
  hook_out
  companions_off
  if list=$(listed); then
    for id in $(installed_companions); do
      is_enabled "$list" "$id" || rm -rf -- "${plugins:?}/${id:?}"
    done
    omarchy-shell -q shell rescanPlugins >/dev/null 2>&1
    sleep 1
  fi
  heal "$config"
  rm -rf -- "${state:?}"
  # The settings too, unless a Liminal is the bar again already.
  [[ -f $config && $(jq -r '.bar.id // ""' "$config" 2>/dev/null) == "$own" ]] || forget "$config"
}

case "$mode" in
  enter) enter "${3:-$plugin}" "${4:-on}" "${6:-off}" ;;
  leave) leave "${3:-}" "${4:-}" "${6:-}" "${7:-}" "${8:-}" ;;
  *) echo "sync.sh: unknown mode $mode" >&2; exit 2 ;;
esac
