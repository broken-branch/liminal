#!/bin/bash
# liminal:update-hook (added by the Liminal plugin while Update Automatically is on; removed when it is off)
# SPDX-License-Identifier: GPL-3.0-only
#
# Run by Omarchy after a system update (omarchy update runs what is in
# ~/.config/omarchy/hooks/post-update.d/). Updates Liminal with Omarchy's own
# `omarchy plugin update`, and restarts the shell if that brought a new
# version. It does nothing to a Liminal that is being worked on: a linked
# folder, one with changed files, or one with commits of its own. Whatever
# happens, it ends with success, so it cannot fail the system update.

id="@ID@"
dir="$HOME/.config/omarchy/plugins/$id"

say() { echo "Liminal: $*"; }

# While this runs, bundle/sync.sh does not ask for the restart that this does.
note="${XDG_STATE_HOME:-$HOME/.local/state}/liminal/updating"

version() { jq -r '.version // ""' "$dir/manifest.json" 2>/dev/null; }

# The companions are copied beside Liminal by its frame once the shell has
# reloaded it (bundle/sync.sh), which then notes the version it copied from.
# True when that is the version the update brought.
companions_current() {
  local noted="${XDG_STATE_HOME:-$HOME/.local/state}/liminal/synced"
  [[ -f $noted && $(<"$noted") == "$(version)" ]]
}

update() {
  local before after try

  # Gone: this file was left behind, and goes too.
  if [[ ! -e $dir ]]; then
    rm -f -- "${BASH_SOURCE[0]}"
    return 0
  fi

  if [[ -L $dir || ! -d $dir/.git ]]; then
    say "not updated: $dir is a linked or hand-made folder, not an installed copy"
    return 0
  fi
  if [[ -n $(git -C "$dir" status --porcelain 2>/dev/null) ]]; then
    say "not updated: $dir has changed files"
    return 0
  fi

  export GIT_TERMINAL_PROMPT=0
  export GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -oBatchMode=yes}"
  if ! timeout 60 git -C "$dir" fetch --quiet origin HEAD 2>/dev/null; then
    say "not updated: could not reach its repository"
    return 0
  fi
  if [[ $(git -C "$dir" rev-parse HEAD 2>/dev/null) == $(git -C "$dir" rev-parse FETCH_HEAD 2>/dev/null) ]]; then
    say "up to date"
    return 0
  fi
  if ! git -C "$dir" merge-base --is-ancestor HEAD FETCH_HEAD 2>/dev/null; then
    say "not updated: $dir has commits of its own"
    return 0
  fi

  before=$(version)
  { mkdir -p -- "${note%/*}" && printf '%s\n' "$$" >"$note"; } 2>/dev/null
  if ! timeout 180 omarchy plugin update "$id" --yes; then
    say "the update did not go through; nothing else was done"
    return 0
  fi
  after=$(version)
  if [[ -z $after || $after == "$before" ]]; then
    return 0
  fi

  # A new version. A running shell keeps the code it has already loaded, so
  # it is restarted, once the frame has had time to copy the companions in.
  omarchy-shell shell ping >/dev/null 2>&1 || return 0
  for try in {1..30}; do
    sleep 1
    companions_current && break
  done
  say "updated from $before to $after; restarting the shell"
  omarchy restart shell >/dev/null 2>&1
  return 0
}

update || true
rm -f -- "$note"
exit 0
