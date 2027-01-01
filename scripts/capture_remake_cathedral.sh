#!/usr/bin/env bash
set -uo pipefail

# Remake Cathedral in the real game: load a Town save, warp to levels 1-4 (dev warp, D1DE_DEV_WARP=1), shoot Definitive vs Legacy,
# walk, soak Town -> Cathedral -> Hell (Rule #6). Script: godot_d1_3d/scripts/remake/capture_remake_cathedral.gd
#
#   ./scripts/capture_remake_cathedral.sh              # save 1 (Town)
#   CAPTURE_SAVE=1 ./scripts/capture_remake_cathedral.sh
#   CAPTURE_RES=1920x1080                        # the off-screen display size (default 2560x1440)
#   GODOT_ARGS="--rendering-method mobile"       # extra words for Godot: here the phone's renderer (plan item 88)
#   D1DE_MAIN_REPO=<checkout>                     # where DevilutionX/build and assets/ live (a worktree has neither)
#
# Test-hero clones (2026-12-16): one copy of a hero per dungeon level, each saved on the level's arrival point and
# named <Name>_<level> (base name shortened so it fits the 15-character hero list). Needs a _DEBUG extension build
# (./build_gdextension.sh) for the dev-only bridge actions. The saves are the owner's real ones: back up the folder.
#   CAPTURE_MODE=clone_list ./scripts/capture_remake_cathedral.sh            # print every hero: slot name class level
#   CAPTURE_MODE=clone_heroes CLONE_SOURCE=<slot> ./scripts/capture_remake_cathedral.sh
#       CLONE_FIRST_SLOT=50 (clone of level L goes to slot CLONE_FIRST_SLOT + L - 1), CAPTURE_LEVELS=1,...,24 (17-24 =
#       Hellfire Hive/Crypt), CLONE_WORK_SLOT=98 (scratch copy the run plays on; removed after). Refuses to start if
#       any target slot or the work slot exists: delete the old clones in the game's character select first.
#       The source slot is never opened by the engine (it plays the scratch copy); every save that existed before
#       is restored byte for byte, and only the new clone slots are kept.
#   CAPTURE_MODE=clone_verify ./scripts/capture_remake_cathedral.sh           # list names, load every clone, print level
#
#   CAPTURE_MODE=niches CAPTURE_LEVELS=1,5 ./scripts/capture_remake_cathedral.sh   # what stands at the walls (plan items 111, 112, 114)
#
# Output: scratch/remake_cathedral/capture/ (local only: the 2D NPCs in the shots are the game's art, Rule #12).
# It plays a REAL save; every *.hsv and diablo.ini is backed up first and restored and verified on exit.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="${D1DE_MAIN_REPO:-$REPO}"
PROJ="$REPO/godot_d1_3d"
OUT="$REPO/scratch/remake_cathedral/capture"
[ "${CAPTURE_MODE:-}" = "objects" ] && OUT="$REPO/scratch/remake_cathedral/capture_objects"   # Task 13: chests, doors, torches
[ "${CAPTURE_MODE:-}" = "newload" ] && OUT="$REPO/scratch/remake_cathedral/capture_newload"   # plan item 53: Remake after Load Game / New Game
[ "${CAPTURE_MODE:-}" = "gold" ] && OUT="$REPO/scratch/remake_cathedral/capture_gold_${CAPTURE_RES:-2560x1440}"   # plan items 74-75: gold pile + label
[ "${CAPTURE_MODE:-}" = "hellfade" ] && OUT="$REPO/scratch/remake_cathedral/capture_hellfade${CAPTURE_TAG:+_$CAPTURE_TAG}"   # plan items 76-77: Hell wall fade, door height
[ "${CAPTURE_MODE:-}" = "helltusks" ] && OUT="$REPO/scratch/remake_cathedral/capture_helltusks${CAPTURE_TAG:+_$CAPTURE_TAG}"   # plan item 80: Hell tusks, wall-end columns
[ "${CAPTURE_MODE:-}" = "floor_items" ] && OUT="$REPO/scratch/remake_cathedral/capture_floor_items"   # plan item 78: Legacy vs 2.5D item anchor
[ "${CAPTURE_MODE:-}" = "setpieces" ] && OUT="$REPO/scratch/remake_cathedral/capture_setpieces"   # Tasks 14-15: Butcher's room, Skeleton King's tomb, chest/door check
[ "${CAPTURE_MODE:-}" = "locksoak" ] && OUT="$REPO/scratch/remake_cathedral/capture_locksoak"   # plan item 30: bridge-lock soak over real level loads (Rule #6)
[ "${CAPTURE_MODE:-}" = "stairs" ] && OUT="$REPO/scratch/remake_cathedral/capture_stairs${CAPTURE_TAG:+_$CAPTURE_TAG}"   # plan item 83: stairs, Remake vs HD 2x
[ "${CAPTURE_MODE:-}" = "sound" ] && OUT="$REPO/scratch/remake_cathedral/capture_sound"   # plan items 56/57
[ -n "${CAPTURE_OUT_DIR:-}" ] && OUT="$CAPTURE_OUT_DIR"   # another script's run (look_pairs.sh)
SAVE_DIR="${SAVE_DIR:-$HOME/.local/share/diasurgical/devilution}"
GODOT_BIN="${GODOT_BIN:-$MAIN/tools/godot4/godot4}"
SAVE="${CAPTURE_SAVE:-1}"
KEEP_SLOTS=""   # clone_heroes: the new slots that survive restore()
case "${CAPTURE_MODE:-}" in
  clone_list|clone_heroes|clone_verify)
    OUT="$REPO/scratch/hero_clones/${CAPTURE_MODE}"
    CLONE_FIRST_SLOT="${CLONE_FIRST_SLOT:-50}"
    export CAPTURE_LEVELS="${CAPTURE_LEVELS:-$(seq -s, 1 24)}"
    export CLONE_FIRST_SLOT
    for l in ${CAPTURE_LEVELS//,/ }; do KEEP_SLOTS="$KEEP_SLOTS single_$((CLONE_FIRST_SLOT + l - 1)).hsv"; done
    ;;
esac
if [ "${CAPTURE_MODE:-}" = "clone_heroes" ]; then
  [ -n "${CLONE_SOURCE:-}" ] && [ -f "$SAVE_DIR/single_${CLONE_SOURCE}.hsv" ] || { echo "CLONE_SOURCE=<slot> of an existing hero is required" >&2; exit 2; }
  CLONE_WORK_SLOT="${CLONE_WORK_SLOT:-98}"
  for f in $KEEP_SLOTS "single_${CLONE_WORK_SLOT}.hsv"; do
    [ -e "$SAVE_DIR/$f" ] && { echo "slot file $f already exists; refusing to overwrite (pick CLONE_FIRST_SLOT / CLONE_WORK_SLOT)" >&2; exit 2; }
  done
  [ "$((CLONE_FIRST_SLOT + 23))" -lt 99 ] && [ "$CLONE_WORK_SLOT" -lt 99 ] || { echo "slots must stay below 99 (MAX_CHARACTERS)" >&2; exit 2; }
  SAVE="$CLONE_WORK_SLOT"
fi
[ "${CAPTURE_MODE:-}" = "clone_verify" ] && SAVE="$CLONE_FIRST_SLOT"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }

BACKUP="$(mktemp -d "${TMPDIR:-/tmp}/d1de_remake_saves.XXXXXX")"
(cd "$SAVE_DIR" && cp -p ./*.hsv diablo.ini "$BACKUP"/ && sha256sum ./*.hsv diablo.ini > "$BACKUP/SHA256SUMS") || {
  echo "could not back up $SAVE_DIR; not running" >&2; exit 2; }
GODOT_PAT="godot4.*--path $PROJ"
restore() {
  trap - EXIT INT TERM HUP
  # Stop every Godot of THIS project first: a running one can still write the .hsv after the copy back.
  pkill -TERM -f -- "$GODOT_PAT" 2>/dev/null
  for _ in $(seq 1 30); do
    pgrep -f -- "$GODOT_PAT" >/dev/null 2>&1 || break
    sleep 0.5
  done
  if pgrep -f -- "$GODOT_PAT" >/dev/null 2>&1; then
    pkill -KILL -f -- "$GODOT_PAT" 2>/dev/null
    sleep 1
  fi
  if pgrep -f -- "$GODOT_PAT" >/dev/null 2>&1; then
    echo "[capture_remake_cathedral] a Godot process of this project survives; NOT restoring. Your saves are backed up in $BACKUP (copy *.hsv and diablo.ini back to $SAVE_DIR once it is gone)" >&2
    exit 1
  fi
  # saves created during the run were not in the backup: remove them (clone_heroes keeps the new clone slots)
  for f in "$SAVE_DIR"/*.hsv; do
    [ -e "$f" ] || continue
    [ -e "$BACKUP/$(basename "$f")" ] && continue
    if [ "${CAPTURE_MODE:-}" = "clone_heroes" ] && [[ " $KEEP_SLOTS " == *" $(basename "$f") "* ]]; then
      echo "[capture_remake_cathedral] kept new clone $(basename "$f") $(sha256sum < "$f" | cut -c1-16)"
      continue
    fi
    rm -f -- "$f"
  done
  (cd "$BACKUP" && cp -p ./*.hsv diablo.ini "$SAVE_DIR"/)
  if (cd "$SAVE_DIR" && sha256sum -c --quiet "$BACKUP/SHA256SUMS"); then
    echo "[capture_remake_cathedral] saves and diablo.ini restored and verified"
    rm -rf "$BACKUP"
  else
    echo "[capture_remake_cathedral] RESTORE CHECK FAILED; the backup is kept in $BACKUP" >&2
  fi
}
trap restore EXIT
if [ "${CAPTURE_MODE:-}" = "clone_heroes" ]; then
  # after the backup, so restore() removes it: the run plays this copy and never opens the source slot
  cp -p "$SAVE_DIR/single_${CLONE_SOURCE}.hsv" "$SAVE_DIR/single_${CLONE_WORK_SLOT}.hsv" || exit 2
fi
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

export LD_LIBRARY_PATH="$MAIN/DevilutionX/build/3rdParty/bzip2:$PROJ/bin:${LD_LIBRARY_PATH:-}"
export D1DE_DEV_WARP=1
export D1_ASSETS_DIR="${D1_ASSETS_DIR:-$MAIN/assets}"
mkdir -p "$OUT"

# Off-screen for real (plan item 45): a private headless weston (scripts/lib/offscreen_run.sh), never the owner's
# desktop; Godot 4.8's Vulkan cannot present on Xvfb. If the private compositor or the Wayland driver fails, abort.
env REMAKE_HERO_ANY_CLASS="${REMAKE_HERO_ANY_CLASS:-1}" CAPTURE_SAVE="$SAVE" CAPTURE_OUT="$OUT" CAPTURE_MODE="${CAPTURE_MODE:-}" timeout -k 10 "${CAPTURE_TIMEOUT:-900}" \
  "$REPO/scripts/lib/offscreen_run.sh" "${CAPTURE_RES:-2560x1440}" \
  "$GODOT_BIN" --display-driver wayland --path "$PROJ" --gpu-index 0 ${GODOT_ARGS:-} --script "${CAPTURE_SCRIPT:-res://scripts/remake/capture_remake_cathedral.gd}" \
  > "$OUT/capture_full.log" 2>&1; rc=$?
grep -E '^\[DIAG|^\[CAPTURE\]|^\[Remake\]|SCRIPT ERROR|SHADER ERROR' "$OUT/capture_full.log" | tee "$OUT/capture.log"
if [ "$rc" -eq 3 ] || grep -q "Display driver .* failed\|present_queue_family\|\[offscreen_run\] ABORTED" "$OUT/capture_full.log"; then
  echo "[capture_remake_cathedral] ABORTED: no private off-screen display; nothing was shot. See $OUT/capture_full.log" >&2
  exit 3
fi
# A crash is a failure. 124/137/143 are the timeout and its kill (the known exit hang after quit(), plan item 15):
# not a crash unless the log says so.
if grep -q "handle_crash\|Program crashed with signal\|SIGSEGV\|SIGABRT\|malloc(): " "$OUT/capture_full.log"; then
  echo "[capture_remake_cathedral] FAILED: Godot crashed (rc=$rc); see $OUT/capture_full.log" >&2
  exit 4
fi
case "$rc" in
  0|124|137|143) ;;
  *) echo "[capture_remake_cathedral] FAILED: Godot exited with rc=$rc; see $OUT/capture_full.log" >&2; exit 4 ;;
esac
# Leftover Godots are stopped by restore() (EXIT trap), before the saves are copied back.
echo "$OUT"
