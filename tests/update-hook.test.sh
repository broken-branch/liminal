#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
#
# Runs bundle/update-hook.sh, the script Update Automatically puts among
# Omarchy's post-update hooks, in a HOME of its own. Liminal there is a small
# git clone of a repository made for the test, and `omarchy`, `omarchy-shell`
# stand in for the real ones: the first fast-forwards the clone the way
# `omarchy plugin update` does and notes what it was asked, the second
# answers the ping. No system update is run, nothing is fetched from the
# network, and the running shell and the real HOME are not touched.
#
#   tests/update-hook.test.sh
set -uo pipefail

plugin=$(realpath "$(dirname "$0")/..")
id="io.github.broken-branch.liminal"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

export HOME="$work/home"
unset XDG_STATE_HOME
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
plugins="$HOME/.config/omarchy/plugins"
hooks="$HOME/.config/omarchy/hooks/post-update.d"
dir="$plugins/$id"
origin="$work/origin"
mkdir -p "$plugins" "$hooks" "$work/bin"

cat >"$work/bin/omarchy" <<'STUB'
#!/bin/bash
echo "$*" >>"$HOME/omarchy.log"
case "$1 $2" in
  "plugin update")
    [[ -e $HOME/update-fails ]] && exit 1
    dir="$HOME/.config/omarchy/plugins/$3"
    git -C "$dir" fetch --quiet origin HEAD && git -C "$dir" merge --quiet --ff-only FETCH_HEAD >/dev/null 2>&1 || exit 1
    echo "Updated $3."
    cat "$HOME/.local/state/liminal/updating" >"$HOME/noted-by-hook" 2>/dev/null
    # The frame's part (bundle/sync.sh): the companions copied in from the
    # new version, and that version noted.
    if [[ ! -e $HOME/frame-is-slow ]]; then
      mkdir -p "$HOME/.local/state/liminal"
      jq -r .version "$dir/manifest.json" >"$HOME/.local/state/liminal/synced"
    fi
    ;;
  "restart shell") ;;
  *) exit 1 ;;
esac
STUB
printf '#!/bin/bash\n[[ $* == "shell ping" && ! -e $HOME/shell-is-down ]] && echo ok\n' >"$work/bin/omarchy-shell"
chmod +x "$work"/bin/*
export PATH="$work/bin:$PATH"

failures=0
checks=0
check() {
  checks=$((checks + 1))
  if [[ $1 == "$2" ]]; then return; fi
  failures=$((failures + 1))
  printf 'FAIL %s\n  got      %s\n  expected %s\n' "$3" "$1" "$2" >&2
}

# publish <version>: a new commit in the repository Liminal is installed from.
publish() {
  jq -n --arg id "$id" --arg version "$1" '{id: $id, version: $version}' >"$origin/manifest.json"
  echo "$RANDOM$RANDOM" >"$origin/code.qml"
  git -C "$origin" add -A && git -C "$origin" commit --quiet -m "$1"
}

# A Liminal at 1.0.0, installed the way `omarchy plugin add` does, with the
# hook written the way bundle/sync.sh writes it.
fresh() {
  rm -rf "$origin" "$dir" "$HOME"/*.log "$HOME/update-fails" "$HOME/shell-is-down" "$HOME/frame-is-slow" "$HOME/.local/state/liminal"
  mkdir -p "$origin" && git -C "$origin" init --quiet -b main
  publish 1.0.0
  git clone --quiet "$origin" "$dir"
  sed "s/@ID@/$id/g" "$plugin/bundle/update-hook.sh" >"$hooks/liminal-update"
}

# The way Omarchy runs it (omarchy-hook).
run() { out=$(bash "$hooks/liminal-update" 2>&1); status=$?; }
version() { jq -r .version "$dir/manifest.json"; }
asked() { cat "$HOME/omarchy.log" 2>/dev/null | tr '\n' ';'; }

fresh
run
check "$status" "0" "nothing new: ends well"
check "$(asked)" "" "nothing new: no update asked for, no restart"
check "$out" "Liminal: up to date" "nothing new: says so"

publish 1.0.1
run
check "$status" "0" "a new version: ends well"
check "$(version)" "1.0.1" "a new version: installed"
check "$([[ $(cat "$HOME/noted-by-hook") =~ ^[0-9]+$ ]] && echo noted) $(ls "$HOME/.local/state/liminal")" "noted synced" "a new version: noted that the hook is at it, until it is done"
check "$(asked)" "plugin update $id --yes;restart shell;" "a new version: updated with Omarchy's own command, then the shell restarted, once"

# The frame has not copied the companions in yet: the restart waits for it,
# half a minute at most.
fresh
publish 1.0.1
touch "$HOME/frame-is-slow"
( sleep 4; mkdir -p "$HOME/.local/state/liminal"; echo 1.0.1 >"$HOME/.local/state/liminal/synced" ) &
started=$SECONDS
run
wait
took=$((SECONDS - started))
check "$(asked)" "plugin update $id --yes;restart shell;" "the frame still copying: the shell is restarted all the same"
check "$(( took >= 3 && took < 20 ))" "1" "the frame still copying: once it has noted the new version, not before"

fresh
echo "more" >>"$origin/code.qml" && git -C "$origin" commit --quiet -am "same version"
before=$(git -C "$dir" rev-parse HEAD)
run
check "$([[ $(git -C "$dir" rev-parse HEAD) != "$before" ]] && echo moved)" "moved" "new commits, same version: updated"
check "$(asked)" "plugin update $id --yes;" "new commits, same version: the shell is not restarted"

fresh
publish 1.0.1
touch "$HOME/shell-is-down"
run
check "$(version) $(asked)" "1.0.1 plugin update $id --yes;" "a new version with no shell running: updated, and nothing to restart"

fresh
publish 1.0.1
echo "mine" >>"$dir/code.qml"
run
check "$status" "0" "changed files: ends well"
check "$(version) $(asked)" "1.0.0 " "changed files: left as it is, nothing asked of Omarchy"
check "$(tail -n 1 "$dir/code.qml")" "mine" "changed files: the change is still there"

fresh
publish 1.0.1
echo "new" >"$dir/untracked.qml"
run
check "$(version) $(asked)" "1.0.0 " "a file of the user's own in the folder: left as it is"

fresh
publish 1.0.1
echo "mine" >>"$dir/code.qml" && git -C "$dir" commit --quiet -am "my own"
run
check "$status" "0" "commits of its own: ends well"
check "$(version) $(asked)" "1.0.0 " "commits of its own: left as it is"

# A development checkout: the plugin's folder is a link to one.
fresh
publish 1.0.1
mv "$dir" "$work/checkout" && ln -s "$work/checkout" "$dir"
run
check "$status" "0" "a linked development checkout: ends well"
check "$(version) $(asked)" "1.0.0 " "a linked development checkout: left as it is"
rm -f "$dir"; rm -rf "$work/checkout"

fresh
rm -rf "$dir/.git"
run
check "$status $(asked)" "0 " "a folder that is not a git checkout: left as it is"

fresh
publish 1.0.1
rm -rf "$origin"
run
check "$status $(version) $(asked)" "0 1.0.0 " "the repository cannot be reached: ends well, nothing done"

fresh
publish 1.0.1
touch "$HOME/update-fails"
run
check "$status" "0" "Omarchy's update command fails: the hook still ends well"
check "$(asked)" "plugin update $id --yes;" "Omarchy's update command fails: no restart"

# With the commands it needs missing altogether.
fresh
publish 1.0.1
out=$(PATH="$work/empty" /bin/bash "$hooks/liminal-update" 2>&1); status=$?
check "$status" "0" "with nothing on the PATH: still ends well"

# Liminal removed while this file stayed behind.
fresh
rm -rf "$dir"
echo other >"$hooks/mine"
run
check "$status $(asked)" "0 " "Liminal gone: ends well, nothing asked"
check "$(ls "$hooks" | tr '\n' ' ')" "mine " "Liminal gone: the script takes itself away, and nothing else"

if (( failures )); then
  echo "$failures of $checks checks failed" >&2
  exit 1
fi
echo "ok: $checks checks"
