#!/usr/bin/env bash
set -uo pipefail

# Plan items 71 and 100: render the loading pictures (one per level theme and the Skeleton King's, each with its chief
# monster) off-screen at 2560x1200, on a private headless Wayland compositor (scripts/lib/offscreen_run.sh; never the
# desktop). One Godot run per picture (the kit's theme and material caches are per process). Everything is drawn by code
# from the Definitive kit and the sculpted figures, so the PNGs hold no game art (Rule #12) and are committed:
#   godot_d1_3d/assets/remake/loading/<name>.png   (assets/ is the repo-root folder the Godot project links to)
#
#   scripts/render_remake_loading_screens.sh                 # all eight
#   scripts/render_remake_loading_screens.sh town hell       # some
#   LOADING_OUT=/some/dir scripts/render_remake_loading_screens.sh   # a review copy elsewhere
#
# So close, the monsters want more detail than the game's own files have. Before:
#   FIG_DETAIL=8 scripts/bake_figures.sh butcher skeleton_king goat_mace slayer diablo defiler nakrul
# and after it: git checkout -- assets/figures

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
[ -x "$GODOT_BIN" ] || GODOT_BIN="${D1DE_MAIN_REPO:-}/tools/godot4/godot4"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary (set GODOT_BIN)" >&2; exit 2; }
OUT="${LOADING_OUT:-$REPO/assets/remake/loading}"
LOGDIR="$REPO/scratch/remake_loading"
mkdir -p "$OUT" "$LOGDIR"
THEMES=("$@")
[ ${#THEMES[@]} -gt 0 ] || THEMES=(town cathedral skeleton_king catacombs caves hell hive crypt)
fail=0
for t in "${THEMES[@]}"; do
  log="$LOGDIR/$t.log"
  env LOADING_THEME="$t" LOADING_OUT="$OUT" timeout 150 "$REPO/scripts/lib/offscreen_run.sh" 1920x1080 \
    "$GODOT_BIN" --display-driver wayland --path "$REPO/godot_d1_3d" --gpu-index 0 \
    --script res://scripts/remake/loading/capture_loading_screens.gd > "$log" 2>&1
  rc=$?
  if grep -qE "Display driver .* failed|present_queue_family" "$log"; then
    echo "$t: ABORTED, the private compositor did not take the window (log $log)"; exit 3
  fi
  grep -E '^\[LOADING\]|SCRIPT ERROR|SHADER ERROR|Parse Error' "$log" | head -20
  if [ "$rc" -eq 124 ] && grep -q "^\[LOADING\] saved .*$t.png" "$log" && ! grep -q "^\[LOADING\] FAIL" "$log"; then
    echo "$t: saved, but Godot did not exit (killed by timeout; the known exit hang, not this script's)"
  elif [ "$rc" -ne 0 ]; then
    echo "$t: exit $rc (log $log)"; fail=1
  fi
done
echo "$OUT"
exit "$fail"
