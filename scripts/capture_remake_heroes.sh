#!/usr/bin/env bash
set -uo pipefail

# Remake hero in the real game: per save (one process each), shots "stand" and (dungeon levels) "monster", the
# hero / monster / floor brightness and, with REMAKE_HERO_TRACE=1, the [TRACE] action-key frames
# (godot_d1_3d/scripts/remake/capture_remake_heroes.gd).
#
#   CAPTURE_SAVES="2 0 4" ./scripts/capture_remake_heroes.sh      # default "2" (a Cathedral save, Warrior)
#   REMAKE_HERO_CLASS=<0..5> ...                                   # force that class (1 = Rogue; no Rogue save exists)
#   REMAKE_HERO_ANY_CLASS=1 ...                                    # default 0: the save's real class
#   REMAKE_HERO_TRACE=1 ...                                        # log the action-key frames
#   D1DE_MAIN_REPO=<checkout>                                      # where DevilutionX/build, assets/ and Godot live
#
# Output: scratch/remake_heroes_ingame/ (local only: the shots contain the game's own 1x art, Rule #12).
# It plays REAL saves; every *.hsv and diablo.ini is backed up first and restored and verified on exit.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="${D1DE_MAIN_REPO:-$REPO}"
PROJ="$REPO/godot_d1_3d"
OUT="$REPO/scratch/remake_heroes_ingame"
SAVE_DIR="${SAVE_DIR:-$HOME/.local/share/diasurgical/devilution}"
GODOT_BIN="${GODOT_BIN:-$MAIN/tools/godot4/godot4}"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }

BACKUP="$(mktemp -d "${TMPDIR:-/tmp}/d1de_remake_saves.XXXXXX")"
(cd "$SAVE_DIR" && cp -p ./*.hsv diablo.ini "$BACKUP"/ && sha256sum ./*.hsv diablo.ini > "$BACKUP/SHA256SUMS") || {
  echo "could not back up $SAVE_DIR; not running" >&2; exit 2; }
restore() {
  (cd "$BACKUP" && cp -p ./*.hsv diablo.ini "$SAVE_DIR"/)
  if (cd "$SAVE_DIR" && sha256sum -c --quiet "$BACKUP/SHA256SUMS"); then
    echo "[capture_remake_heroes] saves and diablo.ini restored and verified"
    rm -rf "$BACKUP"
  else
    echo "[capture_remake_heroes] RESTORE CHECK FAILED; the backup is kept in $BACKUP" >&2
  fi
}
trap restore EXIT

export LD_LIBRARY_PATH="$MAIN/DevilutionX/build/3rdParty/bzip2:$PROJ/bin:${LD_LIBRARY_PATH:-}"
export D1_ASSETS_DIR="${D1_ASSETS_DIR:-$MAIN/assets}"
mkdir -p "$OUT"

rc=0
: > "$OUT/capture.log"
for SAVE in ${CAPTURE_SAVES:-2}; do
  # timeout inside xvfb-run: a hung game is killed (xvfb-run itself would wait for it forever)
  env REMAKE_HERO_ANY_CLASS="${REMAKE_HERO_ANY_CLASS:-0}" REMAKE_HERO_CLASS="${REMAKE_HERO_CLASS:-}" REMAKE_HERO_TRACE="${REMAKE_HERO_TRACE:-0}" \
    CAPTURE_SAVE="$SAVE" CAPTURE_OUT="$OUT" "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/offscreen_run.sh" 2560x1440 timeout -k 10 300 \
    "$GODOT_BIN" --display-driver wayland --path "$PROJ" --gpu-index 0 --script res://scripts/remake/capture_remake_heroes.gd \
    > "$OUT/capture_full_$SAVE.log" 2>&1 || rc=1
  grep -E '^\[CAPTURE\]|^\[TRACE\]|^\[Remake\]|SCRIPT ERROR|SHADER ERROR|malloc|SIGSEGV|Segmentation' "$OUT/capture_full_$SAVE.log" | tee -a "$OUT/capture.log"
done
echo "$OUT rc=$rc"
exit $rc
