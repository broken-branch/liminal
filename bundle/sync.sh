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
#   sync.sh enter <plugin-dir> [code-dir] [companions] [id] [auto-update] [lock]
#       Liminal has become the bar. Copy in and switch on the companions.
#       code-dir is where companions/ and bundle/ are, the plugin's folder
#       unless said. companions is "on", "off" (those that are on go back
#       off) or the ones wanted, by name with commas between: "osd,menu".
#       id is the plugin's id, the name of its folder unless said.
#       auto-update is "on" or "off" (unless said): on puts
#       bundle/update-hook.sh among Omarchy's post-update hooks, off takes
#       it out. lock is "on" or "off", the Lock Screen switch: the lock
#       companion is the one companion that "on" for the rest does not
#       bring. Not said, it is off, except on a machine that used Liminal's
#       lock screen before there was a switch (see lock_kept below). A list
#       of companions that names "lock" asks for it by itself.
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
#       companions' are removed too (those Liminal copied in and nobody has
#       changed since), any of Omarchy's own left switched off
#       with nothing standing in is switched back on, and Liminal's settings
#       are taken out of shell.json. Liminal's lock screen goes last, once
#       it says the session is not locked; until then this keeps running and
#       asks again (lock_waits below), one such run at a time.
#   sync.sh sum <folder>
#       Prints the checksum of a folder, as kept in Liminal's record.
#
# The folders. A companion's folder is only ever replaced or removed when
# Liminal made it and nobody has changed it since. Liminal keeps a record in
# its state folder, copies/<id>, of each copy it made: a checksum of the
# folder's contents. A folder whose checksum is the one recorded is Liminal's
# and unchanged. One with no record is taken on only when it is, byte for
# byte, a copy Liminal has shipped (bundle/shipped.sums, every release's):
# that is how the copies made before there was a record are known. Anything
# else, an edited copy or a plugin of that name someone installed themselves,
# is left exactly as it is, and that is said once. A new copy is made beside
# the old one, checked, and then moved into its place, so a copy that fails
# leaves the old one where it was.
#
# The lock screen. Omarchy's own stays unless Liminal's is asked for (the
# Lock Screen switch, or "lock" named in companions), this Omarchy is a
# release Liminal's is known to work with, its folder is the copy this
# Liminal carries, and it answers once switched on. Otherwise Omarchy's own
# stays, or is put back, and a notification says why.
#
# Which lock screen is in charge, and the folder it is loaded from, is only
# changed right after a lock screen has answered, literally, "false" to
# whether the session is locked. "true", no answer, an error, a shell that is
# still starting or anything else leaves the lock screen as it is, and it is
# tried again a minute later (the frame is asked to, on stdout). There is one
# exception, for when nothing is left that could answer: Omarchy's own lock
# screen is put back, never Liminal's put in, when for half a minute on end
# the running shell said that no lock screen is loaded, and the compositor,
# asked last, says that the session is not locked (lock_settles below).
#
# Run by bundle/Bundle.qml. Safe to run by hand.

set -u

mode="${1:-}"
plugin="${2:-}"
plugin="${plugin%/}"
[[ -n $mode && -n $plugin ]] || { echo "usage: sync.sh enter|leave <plugin-dir> ... | sum <folder>" >&2; exit 2; }

plugins=$(dirname -- "$plugin")
own="${5:-}"
[[ -n $own ]] || own=$(basename -- "$plugin")
# Under `bar` in shell.json: Liminal's settings (style/Settings.js).
settings_key="liminal"
shell_config="$HOME/.config/omarchy/shell.json"

# Where Liminal keeps what it has already told the user, to say it once.
state="${XDG_STATE_HOME:-$HOME/.local/state}/liminal"
# The Omarchy release the companions are copies of.
made_for="4.6.3"
# The Omarchy releases Liminal has been tested on, its lock screen included.
# On any other, Omarchy's own lock screen stays, and it is said once that the
# companions were made for a different one.
lock_known=("4.6.1" "4.6.2" "4.6.3")
lock_id="$own.lock"
lock_source="omarchy.lock"
# The record of the copies Liminal made: one file for each, named by the
# companion's id, holding the checksum of its folder.
copies="$state/copies"

# Update Automatically: one file of Liminal's among Omarchy's post-update
# hooks, known by the line it carries. No other file there is touched, and a
# file of that name without the line is someone else's and is left alone.
hook="$HOME/.config/omarchy/hooks/post-update.d/liminal-update"
hook_mark="# liminal:update-hook"

# known <version>: one of those releases.
known() { [[ " ${lock_known[*]} " == *" $1 "* ]]; }

# running_still <process id>: there is such a process.
running_still() { [[ $1 =~ ^[0-9]+$ ]] && kill -0 "$1" 2>/dev/null; }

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

# sum_of <folder>: a checksum of everything in it: each file's name and
# contents, and the names of its folders and links. Nothing for what is not
# a folder, or is a link to one.
sum_of() {
  [[ -d $1 && ! -L $1 ]] || return 1
  (
    cd -- "$1" 2>/dev/null || exit 1
    {
      find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum --
      find . -mindepth 1 ! -type f \( -type l -printf 'l %p -> %l\n' -o -type d -printf 'd %p\n' -o -printf 'o %p\n' \) | LC_ALL=C sort
    } 2>&1 | sha256sum | cut -d' ' -f1
  )
}

recorded() { [[ -f $copies/$1 ]] && cat -- "$copies/$1" 2>/dev/null; }

record() {
  { mkdir -p -- "$copies" && printf '%s\n' "$2" >"$copies/$1.new" && mv -f -- "$copies/$1.new" "$copies/$1"; } 2>/dev/null
}

# ours <id> [code-dir]: the folder of that name is a copy Liminal made, as
# it was made. One with no record (or whose record was not written before a
# run was cut short) is taken on when it is a copy Liminal has shipped.
ours() {
  local id="$1" code="${2:-}" sum name
  sum=$(sum_of "$plugins/$id") || return 1
  [[ -n $sum ]] || return 1
  [[ $(recorded "$id") == "$sum" ]] && return 0
  [[ -n $code ]] || return 1
  name="${id#"$own".}"
  if [[ $(sum_of "$code/companions/$name") == "$sum" ]] || grep -qxF -- "$name $sum" "$code/bundle/shipped.sums" 2>/dev/null; then
    record "$id" "$sum" && return 0
  fi
  return 1
}

# put <source-folder> <id> <checksum>: a copy of the source in the plugins
# folder under that id. It is made beside where it goes, under a hidden name
# the shell does not scan, checked against the checksum, and only then moved
# into place: in one step where the system can exchange two folders, else by
# moving the old one aside and back again if the new one will not go in.
put() {
  local src="${1%/}" id="$2" sum="$3" dest="$plugins/$2" new old
  new=$(mktemp -d "$plugins/.$id.liminal-new.XXXXXX") || return 1
  if ! cp -r -- "$src/." "$new/" || [[ $(sum_of "$new") != "$sum" ]]; then
    rm -rf -- "$new"
    return 1
  fi
  chmod --reference="$src" "$new" 2>/dev/null
  if [[ ! -e $dest && ! -L $dest ]]; then
    mv -T -- "$new" "$dest" || { rm -rf -- "$new"; return 1; }
  elif mv --exchange -T -- "$new" "$dest" 2>/dev/null; then
    rm -rf -- "$new"
  else
    old="$plugins/.$id.liminal-old.${new##*.}"
    mv -T -- "$dest" "$old" || { rm -rf -- "$new"; return 1; }
    if ! mv -T -- "$new" "$dest"; then
      mv -T -- "$old" "$dest"
      rm -rf -- "$new"
      return 1
    fi
    rm -rf -- "$old"
  fi
  record "$id" "$sum"
  return 0
}

# What a run that was cut short left beside the folders: a copy not yet
# moved in goes, and a folder moved aside whose place is still empty goes
# back.
tidy() {
  local left id
  for left in "$plugins/.$own".*.liminal-old.*/; do
    [[ -d $left ]] || continue
    left="${left%/}"
    id="${left##*/.}"
    id="${id%.liminal-old.*}"
    # The lock screen's folder back in its place could have it loaded.
    [[ $id == "$lock_id" ]] && ! lock_free && continue
    if [[ ! -e $plugins/$id && ! -L $plugins/$id ]]; then mv -T -- "$left" "$plugins/$id"; else rm -rf -- "$left"; fi
  done
  for left in "$plugins/.$own".*.liminal-new.*/; do
    [[ -d $left ]] && rm -rf -- "${left%/}"
  done
  return 0
}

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

# All but the lock screen, which lock_back sees to.
companions_off() {
  local list id
  list=$(listed) || return 0
  for id in $(installed_companions); do
    [[ $id == "$lock_id" ]] && continue
    { is_enabled "$list" "$id" || owed "$id"; } && switch "$id" false
  done
}

# Before the Lock Screen switch (0.11.1 and earlier) Liminal's lock screen
# came with the rest. A machine that used it then keeps it: decided once,
# the first time this runs, and noted in the state folder as "keep" or
# "new". "keep" stands for the switch being on until the setting itself is
# written (the frame is asked to, on stdout), and is "kept" from then on, so
# that the switch can turn it off.
#
# lock_kept <companions> <lock>
lock_kept() {
  local want="$1" lock="$2" note="$state/lock" was="" list
  [[ -f $note ]] && was=$(<"$note")
  if [[ -z $was ]]; then
    was="new"
    # Not decided while the shell is not answering: it knows what was on.
    list=$(listed) || return 1
    if is_enabled "$list" "$lock_id" || owed "$lock_id"; then
      was="keep"
    elif [[ $want == "on" && -f $state/welcome && -f $plugins/$lock_id/manifest.json ]]; then
      # Liminal was the bar here before, with every companion: off just now
      # (disabled while it was updated), but its lock screen was the one.
      was="keep"
    fi
    { mkdir -p -- "$state" && printf '%s\n' "$was" >"$note"; } 2>/dev/null
  fi
  [[ $was == "keep" ]] || return 1
  if [[ $lock == "on" || $lock == "off" ]]; then
    printf 'kept\n' >"$note" 2>/dev/null
    return 1
  fi
  return 0
}

# lock_says: asks the lock screen, once, whether the session is locked, which
# locks nothing. Prints
#   true, false  its answer, when it is literally that
#   none         the shell is running and says that no lock screen is loaded
#   unknown      anything else: no answer, an error, a shell that is still
#                starting or is not there, an answer that is neither
lock_says() {
  local answer
  if answer=$(omarchy-shell lock isLocked 2>/dev/null); then
    [[ $answer == "true" || $answer == "false" ]] || answer="unknown"
  elif [[ $(omarchy-shell lock isLocked 2>&1 >/dev/null | tail -n 1) == "Target not found." ]]; then
    answer="none"
  else
    answer="unknown"
  fi
  printf '%s\n' "$answer"
}

# lock_free: the lock screen says, now, that the session is not locked. Asked
# right before each change to which lock screen is in charge.
lock_free() { [[ $(lock_says) == "false" ]]; }

# lock_settles: as lock_says, but waits for a true or a false. A shell that
# has just started loads its lock screen after it answers anything else, so
# this waits as long as Omarchy's own restart does for one: half a minute
# (longer, up to a minute, where each question goes unanswered).
#
# "none" is printed only when that was the answer every single time, the
# shell still answers, and the compositor itself says that the session is not
# locked (exit status 1; it has another for "cannot tell"). So there is no
# lock that a change could strand, and nothing that will ever say "false".
lock_settles() {
  local try says none=1 until=$((SECONDS + 60))
  for try in {1..120}; do
    says=$(lock_says)
    [[ $says == "true" || $says == "false" ]] && { printf '%s\n' "$says"; return 0; }
    [[ $says == "none" ]] || none=0
    (( SECONDS < until )) || break
    sleep 0.25
  done
  if (( none )) && omarchy-shell shell ping >/dev/null 2>&1; then
    omarchy-hyprland-session-locked >/dev/null 2>&1
    (( $? == 1 )) && { echo none; return 0; }
  fi
  echo unknown
}

# lock_ours <list>: Liminal's lock screen has the place of Omarchy's.
lock_ours() { is_enabled "$1" "$lock_id" || owed "$lock_id"; }

# lock_back [answer]: Omarchy's own lock screen back, if Liminal's has its
# place: Liminal's is switched off, which has the shell switch Omarchy's back
# on, and if that left Omarchy's off with nothing standing in for it, it is
# switched on. One the user switched off themselves, with Liminal's never on,
# is not touched. answer is what lock_settles has just said, if it was asked.
# False when it could not be done now, and is to be tried again.
lock_back() {
  local says="${1:-}" list
  list=$(listed) || return 1
  lock_ours "$list" || return 0
  [[ -n $says ]] || says=$(lock_settles)
  [[ $says == "false" || $says == "none" ]] || return 1
  switch "$lock_id" false
  list=$(listed) || return 1
  if switched_off "$lock_source" && [[ -z $(stand_in "$list" "$lock_source") ]]; then
    switch "$lock_source" true
  fi
  ! is_enabled "$list" "$lock_id"
}

# lock_passed_over: Liminal's lock screen would be left off all the same:
# another plugin stands in for Omarchy's, or the user switched Omarchy's off.
lock_passed_over() {
  local list
  list=$(listed) || return 1
  lock_ours "$list" && return 1
  [[ -n $(stand_in "$list" "$lock_source" "$lock_id") ]] || switched_off "$lock_source"
}

enter() {
  local code="${1:-$plugin}" want="${2:-on}" auto="${3:-off}" lock="${4:-}"
  local src id name dest sum have changed=0 updated=0 noted list source other try missing
  local running lock_use=0 lock_wait=0 lock_why="" lock_tried=0 says
  local -A outcome=()
  code="${code%/}"

  # A run of leave that still waits for the lock screen has nothing to do now.
  rm -f -- "$state/leaving" 2>/dev/null
  if [[ $auto == "on" ]]; then hook_in "$code"; else hook_out; fi
  tidy

  running=$(omarchy-version 2>/dev/null)
  running="${running%%-*}"

  # The lock screen: asked for, and may it be used here.
  if [[ $want == "on" ]]; then
    if lock_kept "$want" "$lock"; then
      lock="on"
      # For bundle/Bundle.qml: write the setting, so the switch shows it.
      echo "liminal:keep-lock"
    fi
  else
    lock_kept "$want" "$lock"
    lock="off"
    [[ ",$want," == *",lock,"* ]] && lock="on"
  fi
  if [[ $lock == "on" ]]; then
    if known "$running"; then
      lock_use=1
    else
      lock_why="version"
    fi
  fi

  wanted() {
    [[ $1 == "lock" ]] && { (( lock_use )); return; }
    [[ $want == "on" ]] && return 0
    [[ $want == "off" ]] && return 1
    [[ ",$want," == *",$1,"* ]]
  }

  for src in "$code"/companions/*/; do
    [[ -f ${src}manifest.json ]] || continue
    id=$(jq -r '.id // ""' "${src}manifest.json")
    [[ $id == "$own".* && $id != */* ]] || continue
    name="${id#"$own".}"
    dest="$plugins/$id"
    have=0
    [[ -e $dest || -L $dest ]] && have=1
    # Asked of every folder there is, wanted or not: one made before there
    # was a record is taken into it here, so that removal knows it too.
    if (( have )) && ! ours "$id" "$code"; then
      outcome[$name]="kept"
      wanted "$name" || continue
      echo "liminal: $dest is not a copy Liminal made, or was changed; it is left as it is" >&2
      if ! said "kept-$name"; then
        tell "Liminal left a folder as it is" "$id was changed or is not Liminal's copy, so it is not updated."
      fi
      continue
    fi
    rm -f -- "$state/kept-$name" 2>/dev/null
    wanted "$name" || continue
    sum=$(sum_of "$src")
    if (( have )) && [[ $(recorded "$id") == "$sum" ]]; then
      outcome[$name]="current"
    elif [[ $name == "lock" ]] && lock_passed_over; then
      outcome[$name]="off"
      echo "liminal: $lock_source is switched off or already replaced; leaving $id off" >&2
    elif [[ $name == "lock" ]] && ! lock_free; then
      # Locked, or nobody knows: the lock screen in use is left as it is,
      # whichever it is, and so is its folder.
      outcome[$name]="wait"
      lock_wait=1
    elif [[ -n $sum ]] && put "$src" "$id" "$sum"; then
      outcome[$name]="current"
      changed=1
      if (( have )); then
        updated=1
        { mkdir -p -- "$state" && printf '%s\n' "$PPID" >"$state/updated"; } 2>/dev/null
      fi
    else
      outcome[$name]="failed"
      echo "liminal: $dest could not be copied from $src; what was there is as it was" >&2
    fi
  done

  # Liminal's lock screen only as the copy this Liminal carries.
  if (( lock_use && ! lock_wait )) && [[ ${outcome[lock]:-failed} != "current" ]]; then
    lock_use=0
    [[ ${outcome[lock]:-failed} == "off" ]] || lock_why="${outcome[lock]:-failed}"
  fi

  # For bundle/update-hook.sh: the copies are those of this version.
  { mkdir -p -- "$state" && jq -r '.version // ""' "$code/manifest.json" >"$state/synced"; } 2>/dev/null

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

  # For bundle/Bundle.qml: run this again in a while.
  list=$(listed) || { echo "liminal:retry"; return 0; }
  for id in $(installed_companions); do
    name="${id#"$own".}"
    # The lock screen: left alone while it is not known to be unlocked, and
    # seen to below when it is not to be Liminal's.
    if [[ $name == "lock" ]] && { (( lock_wait )) || ! (( lock_use )); }; then continue; fi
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
      if [[ -n $source ]] && ! switched_off "$source"; then
        if [[ $name == "lock" ]] && ! lock_free; then lock_wait=1; continue; fi
        switch "$id" true
      fi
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
    if [[ $name == "lock" ]]; then
      lock_free || { lock_wait=1; continue; }
      lock_tried=1
    fi
    switch "$id" true
  done

  # The lock screen. Not to be Liminal's: Omarchy's own back, if Liminal's
  # had its place. Liminal's: it has to be on by the shell's record and
  # answering, or Omarchy's own comes back.
  if (( lock_use && ! lock_wait )); then
    if ! list=$(listed); then
      lock_wait=1
    elif is_enabled "$list" "$lock_id"; then
      says=$(lock_settles)
      case "$says" in
        none) lock_why="enable" ;;
        unknown) lock_wait=1 ;;
      esac
    elif (( lock_tried )); then
      lock_why="enable"
    fi
    [[ -n $lock_why ]] && lock_use=0
  elif (( lock_wait )) && lock_ours "$list"; then
    # Liminal's is in charge and did not say that a newer copy may go in. If
    # that is because no lock screen is loaded at all, Omarchy's own comes
    # back now, and answers when this is run again.
    says=$(lock_settles)
    [[ $says == "none" ]] && lock_back "$says"
  fi
  if ! (( lock_use || lock_wait )); then
    lock_back "${says:-}" || lock_wait=1
  fi
  if (( lock_wait )); then
    # Said in the shell's log once, not every minute.
    said lock-wait || echo "liminal: the session is locked, or the lock screen does not say; it is left as it is and tried again every minute" >&2
    echo "liminal:retry"
  else
    rm -f -- "$state/lock-wait" 2>/dev/null
    if [[ -n $lock_why ]]; then
      if ! said lock-off "$lock_why $running"; then
        local because rest="Omarchy's own lock screen is in use."
        switched_off "$lock_source" && rest="Omarchy's own lock screen is switched off."
        case "$lock_why" in
          version) because="It has not been tested on ${running:+Omarchy }${running:-this Omarchy}." ;;
          kept) because="Its folder was changed or is not Liminal's copy." ;;
          failed) because="Its files could not be copied." ;;
          *) because="It could not be switched on." ;;
        esac
        tell "Liminal's lock screen is off" "$because $rest"
      fi
      echo "liminal: the lock screen stays Omarchy's ($lock_why)" >&2
    else
      rm -f -- "$state/lock-off" 2>/dev/null
    fi
  fi

  # A shell that is running keeps the code it has loaded from a folder, and
  # will not load a file added to that folder since. A companion replaced by
  # a newer one is only whole after the shell restarts.
  # It is noted when it is copied, too: an update has the shell load the
  # frame twice, which ends the first run before it gets here. The note is the
  # process id of what ran this, the shell: only a run of that same shell's
  # says it for another, and one that is gone took the old code with it.
  # Not said while bundle/update-hook.sh is about to restart the shell itself.
  noted=$(cat -- "$state/updated" 2>/dev/null)
  if ! running_still "$(cat -- "$state/updating" 2>/dev/null)"; then
    (( updated )) || [[ $noted == "$PPID" ]] && tell "Liminal" "Liminal was updated. To finish, run: omarchy restart shell"
    [[ $noted == "$PPID" ]] || ! running_still "$noted" && rm -f -- "$state/updated" 2>/dev/null
  fi

  # Said once: what becoming the bar changed, and the way back.
  if ! said welcome; then
    if (( lock_use && ! lock_wait )); then
      tell "Liminal is now the bar" "The menu, dock, lock screen and window gaps are Liminal's too. To go back: omarchy bar reset"
    else
      tell "Liminal is now the bar" "The menu, dock and window gaps are Liminal's too, the lock screen is not. Undo: omarchy bar reset"
    fi
  fi

  # Said once for each Omarchy release Liminal has not been tested on: the
  # companions stand in for Omarchy's own, which may have moved on.
  if [[ $want != "off" && $running =~ ^[0-9]+(\.[0-9]+)+$ ]] && ! known "$running" && ! said omarchy "$running"; then
    tell "Liminal was made for Omarchy $made_for" "This is Omarchy $running. If the menu, dock or a picker misbehaves: omarchy bar reset"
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
    # lock_back does this for the lock screen, once it may.
    [[ $id == "$lock_id" ]] && continue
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

installed() { [[ -f $plugin/manifest.json ]]; }

# is_bar <shell.json>: Liminal is the bar.
is_bar() { [[ -f $1 && $(jq -r '.bar.id // ""' "$1" 2>/dev/null) == "$own" ]]; }

# clear_out <shell.json> [lock]: the companions' folders, each once it is
# switched off, if it is a copy Liminal made and nobody has changed. Any other
# folder of that name stays, switched off, and is counted in `kept`. The lock
# screen's only when told to. And Liminal's settings, unless a Liminal is the
# bar again already.
clear_out() {
  local config="$1" list id
  kept=0
  tidy
  if list=$(listed); then
    for id in $(installed_companions); do
      [[ $id == "$lock_id" && ${2:-} != "lock" ]] && continue
      is_enabled "$list" "$id" && continue
      if ours "$id"; then
        rm -rf -- "${plugins:?}/${id:?}"
      else
        kept=$((kept + 1))
      fi
    done
    omarchy-shell -q shell rescanPlugins >/dev/null 2>&1
    sleep 1
  fi
  heal "$config"
  is_bar "$config" || forget "$config"
}

# lock_home <shell.json>: lock_back for when Liminal has left. 0: done, or
# there was nothing to do. 1: not now. 2: Liminal is the bar again, whose
# frame sees to the lock screen.
lock_home() {
  local list says
  list=$(listed) || return 1
  lock_ours "$list" || return 0
  says=$(lock_settles)
  installed && is_bar "$1" && return 2
  lock_back "$says"
}

# lock_waits <shell.json>: Liminal's lock screen is still in charge and its
# frame, which would try again, is gone. So this does, every ten seconds: a
# session can stay locked for hours. One run at a time: the newest notes its
# process id, and one that finds another's there (or none: Liminal is back)
# ends. So does one whose shell has been gone for a minute (a logout). False
# when it ended without the lock screen being handed back.
lock_waits() {
  local note="$state/leaving" down=0 rc=1
  { mkdir -p -- "$state" && printf '%s\n' "$$" >"$note"; } 2>/dev/null || return 1
  while sleep 10; do
    [[ $(cat -- "$note" 2>/dev/null) == "$$" ]] || return 1
    if ! omarchy-shell shell ping >/dev/null 2>&1; then
      down=$((down + 1))
      (( down < 6 )) && continue
      break
    fi
    down=0
    lock_home "$1"
    case $? in
      0) rc=0; break ;;
      2) break ;;
    esac
  done
  [[ $(cat -- "$note" 2>/dev/null) == "$$" ]] && rm -f -- "$note"
  return "$rc"
}

leave() {
  local config="${1:-}" lua="${2:-}" glass="${3:-}" menu="${4:-}" menu_script="${5:-}" try alive=0 kept=0

  sleep 3
  # A shell that is restarting needs a moment before it answers.
  for try in {1..20}; do
    omarchy-shell shell ping >/dev/null 2>&1 && { alive=1; break; }
    sleep 0.5
  done
  (( alive )) || exit 0

  # Still installed and still the bar: the shell restarted, or reloaded it.
  installed && is_bar "$config" && exit 0

  windows_own "$lua"
  style_out "$glass" "$menu" "$menu_script"
  hook_out
  companions_off

  # The lock screen last. While it has to wait, what else a removal clears
  # away does not.
  lock_home "$config"
  case $? in
    0) ;;
    2) exit 0 ;;
    *)
      installed || clear_out "$config"
      lock_waits "$config" || exit 0
      ;;
  esac

  # Removed: the companions' folders go too, and what Liminal had noted.
  installed && exit 0
  clear_out "$config" lock
  if (( kept )); then
    tell "Liminal was removed" "$kept plugin folder(s) named $own.* were changed or not Liminal's copies, and were kept."
  fi
  rm -rf -- "${state:?}"
}

case "$mode" in
  enter) enter "${3:-$plugin}" "${4:-on}" "${6:-off}" "${7:-}" ;;
  sum) sum_of "$plugin" ;;
  leave) leave "${3:-}" "${4:-}" "${6:-}" "${7:-}" "${8:-}" ;;
  *) echo "sync.sh: unknown mode $mode" >&2; exit 2 ;;
esac
