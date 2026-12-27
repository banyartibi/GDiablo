#!/usr/bin/env bash
set -uo pipefail

# Remake Town in the real game: load a Town save, switch to Remake, capture morning / noon / dusk / night and
# a short walk, with the game view's GPU frame time at 1440p (godot_d1_3d/scripts/remake/capture_remake_town.gd).
#
#   ./scripts/capture_remake_town.sh              # save 1 (Town)
#   CAPTURE_SAVE=1 ./scripts/capture_remake_town.sh
#   CAPTURE_MODE=church ./scripts/capture_remake_town.sh   # R-10 / R-7: the church, its yard and the entrance states
#   D1DE_MAIN_REPO=<checkout>                     # where DevilutionX/build and assets/ live (a worktree has neither)
#
# Output: scratch/remake_town/ (local only: the 2D NPCs in the shots are the game's art, Rule #12).
# It plays a REAL save; every *.hsv and diablo.ini is backed up first and restored and verified on exit.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="${D1DE_MAIN_REPO:-$REPO}"
PROJ="$REPO/godot_d1_3d"
OUT="$REPO/scratch/remake_town"
SAVE_DIR="${SAVE_DIR:-$HOME/.local/share/diasurgical/devilution}"
GODOT_BIN="${GODOT_BIN:-$MAIN/tools/godot4/godot4}"
SAVE="${CAPTURE_SAVE:-1}"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }

BACKUP="$(mktemp -d "${TMPDIR:-/tmp}/d1de_remake_saves.XXXXXX")"
(cd "$SAVE_DIR" && cp -p ./*.hsv diablo.ini "$BACKUP"/ && sha256sum ./*.hsv diablo.ini > "$BACKUP/SHA256SUMS") || {
  echo "could not back up $SAVE_DIR; not running" >&2; exit 2; }
restore() {
  (cd "$BACKUP" && cp -p ./*.hsv diablo.ini "$SAVE_DIR"/)
  if (cd "$SAVE_DIR" && sha256sum -c --quiet "$BACKUP/SHA256SUMS"); then
    echo "[capture_remake_town] saves and diablo.ini restored and verified"
    rm -rf "$BACKUP"
  else
    echo "[capture_remake_town] RESTORE CHECK FAILED; the backup is kept in $BACKUP" >&2
  fi
}
trap restore EXIT

export LD_LIBRARY_PATH="$MAIN/DevilutionX/build/3rdParty/bzip2:$PROJ/bin:${LD_LIBRARY_PATH:-}"
export D1_ASSETS_DIR="${D1_ASSETS_DIR:-$MAIN/assets}"
mkdir -p "$OUT"

# Off-screen for real (plan item 45): a private headless weston via lib/offscreen_run.sh, never the desktop.
env CAPTURE_MODE="${CAPTURE_MODE:-}" REMAKE_HERO_ANY_CLASS="${REMAKE_HERO_ANY_CLASS:-1}" CAPTURE_SAVE="$SAVE" CAPTURE_OUT="$OUT" timeout 300 "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/offscreen_run.sh" 2560x1440 \
  "$GODOT_BIN" --display-driver wayland --path "$PROJ" --gpu-index 0 --script res://scripts/remake/capture_remake_town.gd 2>&1 \
  > "$OUT/capture_full.log"; grep -E '^\[CAPTURE\]|^\[Remake\]|SCRIPT ERROR|SHADER ERROR' "$OUT/capture_full.log" | tee "$OUT/capture.log"
echo "$OUT"
