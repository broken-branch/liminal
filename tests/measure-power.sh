#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
#
# What do the glass styles cost in power next to solid?
#
# Switches Liminal between its three styles in turn, several rounds over, and
# reads the machine's power draw once a second during each. Rounds are
# interleaved (solid, light glass, dark glass, solid, ...) so slow drift, such
# as a fan spinning down, lands on every style alike.
#
#   tests/measure-power.sh                 background loop paused (the default)
#   tests/measure-power.sh --loop          background loop left playing
#   tests/measure-power.sh --rounds 5 --seconds 45
#
# Two readings, whichever the machine offers:
#   battery  whole-machine draw from the battery gauge. Only while unplugged.
#   soc      processor and graphics package power from the amdgpu sensor.
#            Readable on mains too, so it stands in when the charger is in.
#
# Leave the machine alone while it runs: anything that repaints the screen
# shows up in the numbers. The style and the loop are put back at the end.

set -euo pipefail

rounds=3
seconds=30
settle=8
loop="paused"

while (($#)); do
  case $1 in
    --rounds) rounds=$2; shift 2 ;;
    --seconds) seconds=$2; shift 2 ;;
    --settle) settle=$2; shift 2 ;;
    --loop) loop="playing"; shift ;;
    -h | --help) sed -n '4,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

styles=(solid light-glass dark-glass)

original=$(omarchy-shell liminal get 2>/dev/null) || {
  echo "Liminal is not running: omarchy plugin enable io.github.broken-branch.liminal" >&2
  exit 1
}

battery=$(find /sys/class/power_supply -maxdepth 1 -name 'BAT*' | sort | head -n 1)
soc=$(find /sys/class/drm/card*/device/hwmon/ -maxdepth 2 -name power1_average 2>/dev/null | head -n 1 || true)

discharging() {
  [[ -n $battery && $(<"$battery/status") == "Discharging" ]]
}

battery_watts() {
  if [[ -r $battery/power_now ]]; then
    awk '{ printf "%.3f", $1 / 1e6 }' "$battery/power_now"
  else
    awk -v i="$(<"$battery/current_now")" -v v="$(<"$battery/voltage_now")" \
      'BEGIN { printf "%.3f", i * v / 1e12 }'
  fi
}

soc_watts() {
  awk '{ printf "%.3f", $1 / 1e6 }' "$soc"
}

work=$(mktemp -d)
paused_here=false

# "Solid on battery" would turn every style into solid once unplugged.
battery_rule=$(omarchy-shell liminal battery 2>/dev/null || echo off)
[[ $battery_rule == "on" ]] && omarchy-shell -q liminal setBattery off

restore() {
  omarchy-shell -q liminal set "$original" 2>/dev/null || true
  [[ $battery_rule == "on" ]] && omarchy-shell -q liminal setBattery on 2>/dev/null || true
  if $paused_here; then owe resume >/dev/null 2>&1 || true; fi
  rm -rf "$work"
}
trap restore EXIT

if [[ $loop == "paused" ]] && command -v owe >/dev/null; then
  if [[ $(owe status 2>/dev/null | jq -r '.manual_pause') != "true" ]]; then
    owe pause >/dev/null 2>&1 && paused_here=true
  fi
fi

if discharging; then
  source="battery"
else
  source="mains"
  echo "On mains power: the battery gauge reads nothing useful, so only the" >&2
  echo "soc column is filled. Unplug and run again for the battery figure." >&2
fi
[[ -n $soc ]] || { discharging || { echo "No power sensor to read on mains." >&2; exit 1; }; }

echo "power: $source, background loop: $loop, $rounds rounds of ${seconds}s per style" >&2

for ((round = 1; round <= rounds; round++)); do
  for style in "${styles[@]}"; do
    omarchy-shell -q liminal set "$style"
    sleep "$settle"
    for ((i = 0; i < seconds; i++)); do
      if discharging; then battery_watts >>"$work/$style.battery"; echo >>"$work/$style.battery"; fi
      if [[ -n $soc ]]; then soc_watts >>"$work/$style.soc"; echo >>"$work/$style.soc"; fi
      sleep 1
    done
    echo "  round $round: $style" >&2
  done
done

# mean and standard deviation of a column of numbers
stats() {
  awk 'NF { n++; s += $1; q += $1 * $1 }
       END { if (!n) { print "- -"; exit }
             m = s / n; v = q / n - m * m; if (v < 0) v = 0
             printf "%.2f %.2f", m, sqrt(v) }' "$1" 2>/dev/null || echo "- -"
}

printf '\n%-12s %14s %14s\n' "style" "battery W" "soc W"
declare -A mean
for style in "${styles[@]}"; do
  read -r bm bs <<<"$(stats "$work/$style.battery")"
  read -r sm ss <<<"$(stats "$work/$style.soc")"
  mean[$style.battery]=$bm
  mean[$style.soc]=$sm
  printf '%-12s %8s ±%-5s %8s ±%-5s\n' "$style" "$bm" "$bs" "$sm" "$ss"
done

printf '\n%-12s %14s %14s\n' "over solid" "battery W" "soc W"
for style in light-glass dark-glass; do
  line=$(printf '%-12s' "$style")
  for kind in battery soc; do
    a=${mean[$style.$kind]}
    b=${mean[solid.$kind]}
    if [[ $a == "-" || $b == "-" ]]; then
      line+=$(printf ' %14s' "-")
    else
      line+=$(awk -v a="$a" -v b="$b" 'BEGIN { printf " %+8.2f (%+.1f%%)", a - b, (a - b) / b * 100 }')
    fi
  done
  echo "$line"
done
