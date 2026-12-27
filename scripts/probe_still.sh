#!/usr/bin/env bash
set -uo pipefail

# Plan item 88, stage 5, Task 4: the still picture of a phone's Low level beside the live one, on a real level
# (godot_d1_3d/scripts/perf/probe_still.gd), about 12 s a level.
#
#   ./scripts/probe_still.sh 51                                    # test hero 51 = level 2
#   STILL_SHOT=/path/picture.png ./scripts/probe_still.sh 63       # and both pictures, live above, still below: game art, keep it local
#
# The hero is a temp copy; the player's saves are not touched.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SLOT="${1:-51}"
HOME_DIR="${GAME_DIR:-$HOME/.local/share/diasurgical/devilution}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/d1de_still.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
cp -p "$HOME_DIR/single_$SLOT.hsv" "$HOME_DIR/diablo.ini" "$WORK/" || exit 2
env STILL_SLOT="$SLOT" D1DE_TOUCH=1 D1DE_SAVE_DIR="$WORK" D1DE_CONFIG_DIR="$WORK" D1_ASSETS_DIR="$REPO/assets" \
  LD_LIBRARY_PATH="$REPO/DevilutionX/build/3rdParty/bzip2:$REPO/godot_d1_3d/bin" timeout -k 5 40 \
  "$REPO/scripts/lib/offscreen_run.sh" "${STILL_RES:-2400x1080}" "${GODOT_BIN:-$REPO/tools/godot4/godot4}" --display-driver wayland \
  --path "$REPO/godot_d1_3d" --gpu-index 0 --rendering-method mobile --script res://scripts/perf/probe_still.gd > "$WORK/log" 2>&1
grep -E '^\[STILL\]|SCRIPT ERROR|SHADER ERROR|Parse Error' "$WORK/log" | head -20
grep -q '^\[STILL\] level' "$WORK/log"
