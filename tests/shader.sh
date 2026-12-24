#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
#
# Checks that the shipped blobs/blob.frag.qsb is what blobs/shaders/blob.frag
# compiles to: builds it again with blobs/shaders/build.sh, into a temporary
# folder, and compares the two byte for byte. Nothing in the repository is
# written.
#
# qsb's output can differ from one Qt version to the next, so this only says
# anything with the version the shipped file was built with, and fails with
# any other. That is Arch Linux's qt6-shadertools 6.12.1-1; the workflow
# (.github/workflows/test.yml) installs exactly that. When the shipped file
# is built with a newer Qt, change it here and there.
#
#   tests/shader.sh
set -euo pipefail

built_with="6.12.1"

plugin=$(realpath "$(dirname "$0")/..")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

qsb=$(command -v qsb || echo /usr/lib/qt6/bin/qsb)
version=$("$qsb" --version) || { echo "qsb is needed, from qt6-shadertools $built_with" >&2; exit 1; }
if [[ $version != "qsb $built_with" ]]; then
  echo "cannot tell: the shipped shader was built with qsb $built_with, and this is $version" >&2
  exit 1
fi

"$plugin/blobs/shaders/build.sh" "$work/blob.frag.qsb"
shipped=$(sha256sum <"$plugin/blobs/blob.frag.qsb")
rebuilt=$(sha256sum <"$work/blob.frag.qsb")
echo "shipped  ${shipped%% *}  blobs/blob.frag.qsb"
echo "rebuilt  ${rebuilt%% *}  from blobs/shaders/blob.frag, $version"
if [[ $shipped != "$rebuilt" ]]; then
  echo "FAIL the shipped shader is not what its source compiles to (rebuild it with blobs/shaders/build.sh)" >&2
  exit 1
fi
echo "ok: the same, byte for byte"
