#!/usr/bin/env bash
set -uo pipefail

# Combat soak probe (scripts/perf/combat_soak_probe.gd): farm real combat in a temp copy of one
# save until the combat shadow evidence reaches the promotion gate (200 clean checks, at least
# 12 distinct signatures) or COMBAT_SECONDS runs out. Counters accumulate in
# godot_d1_3d/logs/parity_state.json across runs; promotion itself is not done here.
#
#   ./scripts/combat_soak.sh                        # slot 62, as saved, 240 s of fighting
#   COMBAT_LEVEL=5 COMBAT_SECONDS=180 ./scripts/combat_soak.sh   # warp to depth 5 first
#
# The hero played is a temp copy (the player's saves are not touched by the run itself);
# back the save folder up before a batch series anyway and verify checksums afterwards.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
SLOT="${COMBAT_SLOT:-62}"
HOME_DIR="${GAME_DIR:-$HOME/.local/share/diasurgical/devilution}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/d1de_combat.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
cp -p "$HOME_DIR/single_$SLOT.hsv" "$HOME_DIR/diablo.ini" "$WORK/" || exit 2
LOG="${COMBAT_LOG:-$REPO/scratch/combat_soak.log}"
mkdir -p "$(dirname "$LOG")"
env COMBAT_SLOT="$SLOT" COMBAT_LEVEL="${COMBAT_LEVEL:-}" COMBAT_SECONDS="${COMBAT_SECONDS:-240}" \
  COMBAT_MONSTERS="${COMBAT_MONSTERS:-40}" COMBAT_WALK_EVERY_S="${COMBAT_WALK_EVERY_S:-8}" \
  COMBAT_WATCH_SUBSYSTEM="${COMBAT_WATCH_SUBSYSTEM:-combat}" \
  D1DE_TOUCH=1 D1DE_DEV_WARP=1 D1DE_PARITY_CHECK=1 D1DE_SAVE_DIR="$WORK" D1DE_CONFIG_DIR="$WORK" \
  D1_ASSETS_DIR="$REPO/assets" LD_LIBRARY_PATH="$REPO/DevilutionX/build/3rdParty/bzip2:$REPO/godot_d1_3d/bin" \
  timeout -k 5 "${COMBAT_TIMEOUT:-330}" \
  "$REPO/scripts/lib/offscreen_run.sh" 2772x1280 "$GODOT_BIN" --display-driver wayland --path "$REPO/godot_d1_3d" --gpu-index 0 \
  --rendering-method mobile --script res://scripts/perf/combat_soak_probe.gd > "$LOG" 2>&1
rc=$?
grep -E '^\[COMBAT-SOAK\]|^\[PARITY\] combat|SCRIPT ERROR|Parse Error|ABORTED' "$LOG" | tail -40
echo "[combat_soak] godot exit=$rc (0=gate clean, 2=time limit, 1=mismatch or start failure; log: $LOG)"
exit "$rc"
