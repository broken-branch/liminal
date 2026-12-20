#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Rebuilds blob.frag.qsb from blob.frag. Needs qsb from qt6-shadertools.
# Same targets as Caelestia's qt_add_shaders call: GLSL 300 es and 330, plus
# the SPIR-V qsb always writes (for Vulkan).
set -euo pipefail
cd "$(dirname "$0")"
qsb=$(command -v qsb || echo /usr/lib/qt6/bin/qsb)
"$qsb" --glsl "300 es,330" -o ../blob.frag.qsb blob.frag
