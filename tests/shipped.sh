#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
#
# Writes bundle/shipped.sums: the checksum of every companion folder Liminal
# has shipped, one "name checksum" to a line. bundle/sync.sh takes on a
# companion folder it has no record of only when its checksum is in that
# list, so every commit that changes companions/ has to be in it: run this
# before a release, with the release's companions in place.
# tests/sync.test.sh fails when the ones in the working tree are missing.
#
# It reads every commit of the history that touched companions/, plus the
# working tree, and keeps what the list already had. Needs the full history
# (not a shallow clone).
#
#   tests/shipped.sh
set -euo pipefail

plugin=$(realpath "$(dirname "$0")/..")
list="$plugin/bundle/shipped.sums"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

sums() {
  local dir
  for dir in "$1"/companions/*/; do
    [[ -f ${dir}manifest.json ]] || continue
    printf '%s %s\n' "$(basename -- "$dir")" "$(bash "$plugin/bundle/sync.sh" sum "$dir")"
  done
}

{
  [[ -f $list ]] && cat "$list"
  sums "$plugin"
  for commit in $(git -C "$plugin" rev-list HEAD -- companions); do
    rm -rf "$work/tree" && mkdir "$work/tree"
    git -C "$plugin" archive "$commit" companions | tar -x -C "$work/tree"
    sums "$work/tree"
  done
} | LC_ALL=C sort -u >"$work/list"
cat "$work/list" >"$list"
echo "$(wc -l <"$list") checksums in bundle/shipped.sums"
