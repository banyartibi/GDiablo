#!/usr/bin/env bash
set -uo pipefail

# R-10 / R-7 style frame without the engine: the Remake Town layer built from a local town_inputs.json dump
# (written by scripts/capture_remake_town.sh), the church at noon and dusk and every entrance closed and forced
# open (godot_d1_3d/scripts/remake/capture_church_frame.gd).
#
#   CAPTURE_INPUT=<town_inputs.json> ./scripts/capture_remake_church_frame.sh     # default scratch/remake_church/town_inputs.json
#   CAPTURE_ONLY=church ./scripts/capture_remake_church_frame.sh                  # the church shots only
#
# Output: scratch/remake_church/frame/ (local only; the input numbers come from the player's game data, Rule #12).

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
IN="${CAPTURE_INPUT:-$REPO/scratch/remake_church/town_inputs.json}"
OUT="$REPO/scratch/remake_church/frame"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }
[ -f "$IN" ] || { echo "no Town input dump at $IN (run scripts/capture_remake_town.sh once)" >&2; exit 2; }
mkdir -p "$OUT"
env CAPTURE_INPUT="$IN" CAPTURE_OUT="$OUT" CAPTURE_ONLY="${CAPTURE_ONLY:-}" timeout 240 "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/offscreen_run.sh" 1920x1080 \
  "$GODOT_BIN" --display-driver wayland --path "$REPO/godot_d1_3d" --gpu-index 0 --script res://scripts/remake/capture_church_frame.gd 2>&1 \
  > "$OUT/capture_full.log"; rc=$?
grep -E '^\[CHURCH\]|SCRIPT ERROR|SHADER ERROR|Parse Error' "$OUT/capture_full.log"
echo "$OUT (exit $rc)"
exit "$rc"
