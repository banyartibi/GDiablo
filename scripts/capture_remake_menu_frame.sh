#!/usr/bin/env bash
set -uo pipefail

# Plan item 33 style frame: the Remake main menu, hero select and hero create, off-screen (private headless
# Wayland compositor, never the desktop) and without the engine (godot_d1_3d/scripts/remake/menu/capture_menu_frame.gd).
# Everything shown is drawn by code, so the PNGs hold no game art.
#
# CAPTURE_LANG=hu for the Hungarian texts (default en, as the game).
# Output: scratch/remake_menu/frame/menu_{main,select,create}.png

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
OUT="$REPO/scratch/remake_menu/frame"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }
mkdir -p "$OUT"
env CAPTURE_OUT="$OUT" CAPTURE_LANG="${CAPTURE_LANG:-en}" timeout 240 "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/offscreen_run.sh" 1920x1080 \
  "$GODOT_BIN" --display-driver wayland --path "$REPO/godot_d1_3d" --gpu-index 0 --script res://scripts/remake/menu/capture_menu_frame.gd 2>&1 \
  > "$OUT/capture_full.log"; rc=$?
grep -E '^\[MENU\]|SCRIPT ERROR|SHADER ERROR|Parse Error|ERROR' "$OUT/capture_full.log" | head -40
echo "$OUT (exit $rc)"
exit "$rc"
