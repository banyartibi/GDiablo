#!/usr/bin/env bash
set -uo pipefail

# Render the Remake style frame (docs/superpowers/plans/2026-12-03-remake-m0-style-frame.md) at noon and
# at dusk into scratch/remake/ (gitignored). Needs a display; Godot from GODOT_BIN or tools/godot4/godot4.
#
#   ./scripts/capture_remake_style_frame.sh

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
if [ ! -x "$GODOT_BIN" ]; then
  echo "no Godot binary: set GODOT_BIN or install tools/godot4/godot4" >&2
  exit 2
fi

# On a private headless weston only (plan item 45), never the owner's desktop.
"$REPO/scripts/lib/offscreen_run.sh" 1920x1080 "$GODOT_BIN" --display-driver wayland --path "$REPO/godot_d1_3d" -s res://scripts/remake/capture_style_frame.gd
rc=$?
if [ "$rc" -eq 0 ]; then
  echo "$REPO/scratch/remake/style_frame_noon.png"
  echo "$REPO/scratch/remake/style_frame_dusk.png"
fi
exit "$rc"
