#!/usr/bin/env bash
set -uo pipefail

# Render the Remake Cathedral style frame (docs/superpowers/plans/2026-12-06-remake-cathedral.md, Task 4):
# the hero under a torch and at the edge of the dark, into scratch/remake/ (gitignored). Needs a display
# (or xvfb-run); Godot from GODOT_BIN or tools/godot4/godot4.
#
#   ./scripts/capture_remake_cathedral_frame.sh

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
if [ ! -x "$GODOT_BIN" ]; then
  echo "no Godot binary: set GODOT_BIN or install tools/godot4/godot4" >&2
  exit 2
fi

# On a private headless weston only (plan item 45), never the owner's desktop.
"$REPO/scripts/lib/offscreen_run.sh" 1920x1080 "$GODOT_BIN" --display-driver wayland --path "$REPO/godot_d1_3d" -s res://scripts/remake/capture_cathedral_style_frame.gd
rc=$?
if [ "$rc" -eq 0 ]; then
  echo "$REPO/scratch/remake/cathedral_frame_torch.png"
  echo "$REPO/scratch/remake/cathedral_frame_dark.png"
fi
exit "$rc"
