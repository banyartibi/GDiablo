#!/usr/bin/env bash
set -uo pipefail

# Plan item 99: the cost of a crowd with many spells (godot_d1_3d/scripts/perf/probe_fight.gd), about 45 s.
#
#   ./scripts/probe_fight.sh                                   # the phone's renderer and screen, test hero 62 (level 13)
#   FIGHT_SLOT=51 FIGHT_MONSTERS=20 ./scripts/probe_fight.sh   # another level, a smaller crowd
#   FIGHT_SPLIT=1 ./scripts/probe_fight.sh                     # and what each part of it costs (30 s more)
#   FIGHT_FPS=60 ./scripts/probe_fight.sh                      # held at a phone's frame rate: what is done once per engine step counts in full
#   FIGHT_LONG=8 FIGHT_FPS=60 ./scripts/probe_fight.sh         # and the worst frames of each part: what was more in them
#   FIGHT_QUALITY=2 FIGHT_WALK=1 ./scripts/probe_fight.sh      # a phone's Low level, and a walk before the fight
#   FIGHT_WARLOCK=1 ./scripts/probe_fight.sh                   # a Warlock with four demons and his spells (FIGHT_LEVEL=13)
#   FIGHT_RENDERER=forward_plus FIGHT_RES=2560x1440 ...        # the PC's
#
# The hero is a temp copy; the player's saves are not touched. Stop the local AI server first: it uses the same graphics card.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
SLOT="${FIGHT_SLOT:-62}"
HOME_DIR="${GAME_DIR:-$HOME/.local/share/diasurgical/devilution}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/d1de_fight.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
cp -p "$HOME_DIR/single_$SLOT.hsv" "$HOME_DIR/diablo.ini" "$WORK/" || exit 2
LOG="${FIGHT_LOG:-$REPO/scratch/probe_fight.log}"
mkdir -p "$(dirname "$LOG")"
env FIGHT_SLOT="$SLOT" FIGHT_MONSTERS="${FIGHT_MONSTERS:-40}" D1DE_TOUCH="${D1DE_TOUCH:-1}" D1DE_DEV_WARP=1 D1DE_SAVE_DIR="$WORK" D1DE_CONFIG_DIR="$WORK" \
  D1_ASSETS_DIR="$REPO/assets" LD_LIBRARY_PATH="$REPO/DevilutionX/build/3rdParty/bzip2:$REPO/godot_d1_3d/bin" timeout -k 5 110 \
  "$REPO/scripts/lib/offscreen_run.sh" "${FIGHT_RES:-2772x1280}" "$GODOT_BIN" --display-driver wayland --path "$REPO/godot_d1_3d" --gpu-index 0 \
  --rendering-method "${FIGHT_RENDERER:-mobile}" --script res://scripts/perf/probe_fight.gd > "$LOG" 2>&1
grep -E '^\[FIGHT\]|SCRIPT ERROR|SHADER ERROR|Parse Error|ABORTED' "$LOG" | head -90
grep -q '^\[FIGHT\] done' "$LOG"
