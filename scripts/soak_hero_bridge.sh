#!/usr/bin/env bash
set -uo pipefail

# Rule #6 soak of the Remake heroes bridge fields (godot_d1_3d/scripts/perf/soak_hero_bridge.gd): per save,
# character + inventory open together, world clicks, a level change holding an item, spellbook + inventory to
# Legacy and back.
#
#   SOAK_SAVES="1 0 2 3" ./scripts/soak_hud_panels.sh
#   D1DE_MAIN_REPO=<checkout>                     # where DevilutionX/build, assets/ and Godot live (a worktree has none)
#
# Output: scratch/hero_soak/soak.log ([SOAK] lines). It plays REAL saves (level changes, items picked up);
# every *.hsv and diablo.ini is backed up first and restored on exit.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="${D1DE_MAIN_REPO:-$REPO}"
PROJ="$REPO/godot_d1_3d"
OUT="$REPO/scratch/hero_soak"
SAVE_DIR="${SAVE_DIR:-$HOME/.local/share/diasurgical/devilution}"
GODOT_BIN="${GODOT_BIN:-$MAIN/tools/godot4/godot4}"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }

BACKUP="$(mktemp -d "${TMPDIR:-/tmp}/d1de_soak_saves.XXXXXX")"
(cd "$SAVE_DIR" && cp -p ./*.hsv diablo.ini "$BACKUP"/ && sha256sum ./*.hsv diablo.ini > "$BACKUP/SHA256SUMS") || {
  echo "could not back up $SAVE_DIR; not running" >&2; exit 2; }
restore() {
  (cd "$BACKUP" && cp -p ./*.hsv diablo.ini "$SAVE_DIR"/)
  if (cd "$SAVE_DIR" && sha256sum -c --quiet "$BACKUP/SHA256SUMS"); then
    echo "[soak_hero_bridge] saves and diablo.ini restored and verified"
    rm -rf "$BACKUP"
  else
    echo "[soak_hero_bridge] RESTORE CHECK FAILED; the backup is kept in $BACKUP" >&2
  fi
}
trap restore EXIT

export LD_LIBRARY_PATH="$MAIN/DevilutionX/build/3rdParty/bzip2:$PROJ/bin:${LD_LIBRARY_PATH:-}"
export D1_ASSETS_DIR="${D1_ASSETS_DIR:-$MAIN/assets}"
mkdir -p "$OUT"

rc=0
: > "$OUT/soak.log"
for SAVE in ${SOAK_SAVES:-1 0 2 3}; do
  env SOAK_SAVES="$SAVE" "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/offscreen_run.sh" 1920x1080 timeout -k 10 300 \
    "$GODOT_BIN" --display-driver wayland --path "$PROJ" --gpu-index 0 --script res://scripts/perf/soak_hero_bridge.gd \
    > "$OUT/soak_full_$SAVE.log" 2>&1 || rc=1
  grep -E '^\[SOAK\]|SCRIPT ERROR|malloc|SIGSEGV|Segmentation|double free|corrupted' "$OUT/soak_full_$SAVE.log" | tee -a "$OUT/soak.log"
done
echo "$OUT rc=$rc"
exit $rc
