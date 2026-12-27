#!/usr/bin/env bash
set -uo pipefail

# Render the Remake monster style frame (plan docs/superpowers/plans/2026-12-13-remake-cathedral-monsters-spells.md,
# Task 3) into scratch/remake_monsters/ (gitignored). MONSTER_SHOT=lineup,closeup (default) or crowd30 (the
# 30-figure frame-time measurement). Godot from GODOT_BIN or tools/godot4/godot4. Runs only on a private headless
# weston (scripts/lib/offscreen_run.sh), never the owner's desktop: exit 3 if that cannot start.
#
#   ./scripts/capture_remake_monster_frame.sh
#   MONSTER_SHOT=crowd30 ./scripts/capture_remake_monster_frame.sh
#   MONSTER_BAND=catacombs ./scripts/capture_remake_monster_frame.sh   # plan item 10: the Catacombs families, catacombs_*.png

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
if [ ! -x "$GODOT_BIN" ]; then
  echo "no Godot binary: set GODOT_BIN or install tools/godot4/godot4" >&2
  exit 2
fi
if pgrep -af "godot4|Godot_v4" | grep -v pgrep >/dev/null; then
  echo "another Godot runs (a sibling capture?): wait until it ends" >&2
  exit 5
fi
MONSTER_BAND="${MONSTER_BAND:-}" MONSTER_SHOT="${MONSTER_SHOT:-}" "$REPO/scripts/lib/offscreen_run.sh" 1920x1080 "$GODOT_BIN" --display-driver wayland --path "$REPO/godot_d1_3d" -s res://scripts/remake/capture_monster_style_frame.gd
exit $?
