#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Rebuilds blob.frag.qsb from blob.frag, or writes it to the file given
# (tests/shader.sh does, to compare). Needs qsb from qt6-shadertools; the
# shipped file is built with the version tests/shader.sh names.
# Same targets as Caelestia's qt_add_shaders call: GLSL 300 es and 330, plus
# the SPIR-V qsb always writes (for Vulkan).
#
#   build.sh [output]
set -euo pipefail
out=$(realpath -m -- "${1:-$(dirname "$0")/../blob.frag.qsb}")
cd "$(dirname "$0")"
qsb=$(command -v qsb || echo /usr/lib/qt6/bin/qsb)
"$qsb" --glsl "300 es,330" -o "$out" blob.frag
