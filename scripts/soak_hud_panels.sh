#!/usr/bin/env bash
set -uo pipefail

# R-5 Rule #6 soak of the two-panel bridge change (godot_d1_3d/scripts/perf/soak_hud_panels.gd): per save,
# character + inventory open together, world clicks, a level change holding an item, spellbook + inventory to
# Legacy and back.
#
#   SOAK_SAVES="1 0 2 3" ./scripts/soak_hud_panels.sh
#   D1DE_MAIN_REPO=<checkout>                     # where DevilutionX/build, assets/ and Godot live (a worktree has none)
#
#   ./scripts/soak_hud_panels.sh --check-log <log> [save]   # dry run of the result check on an existing log, no game, no saves touched
#
# Output: scratch/hud_soak/soak.log ([SOAK] lines). It plays REAL saves (level changes, items picked up);
# every *.hsv and diablo.ini is backed up first and restored on exit.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="${D1DE_MAIN_REPO:-$REPO}"
PROJ="$REPO/godot_d1_3d"
OUT="$REPO/scratch/hud_soak"
SAVE_DIR="${SAVE_DIR:-$HOME/.local/share/diasurgical/devilution}"
# A save only counts as green when the engine really ran: the log needs the connect line and a [SOAK] result
# line (a GDExtension that fails to load, e.g. an ASAN-built .so, otherwise exits 0 with nothing in it).
check_soak_log() { # $1 = full log, $2 = save slot
  local ok=0
  grep -q 'In-Process Engine Connected' "$1" || { echo "[soak_hud_panels] save $2: no 'In-Process Engine Connected' line, the GDExtension did not load: FAIL" >&2; ok=1; }
  grep -q '^\[SOAK\]' "$1" || { echo "[soak_hud_panels] save $2: no [SOAK] result line: FAIL" >&2; ok=1; }
  return $ok
}
[ "${1:-}" = "--check-log" ] && { check_soak_log "${2:?log}" "${3:-?}"; exit $?; }   # dry run on an existing log

GODOT_BIN="${GODOT_BIN:-$MAIN/tools/godot4/godot4}"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }

BACKUP="$(mktemp -d "${TMPDIR:-/tmp}/d1de_soak_saves.XXXXXX")"
(cd "$SAVE_DIR" && cp -p ./*.hsv diablo.ini "$BACKUP"/ && sha256sum ./*.hsv diablo.ini > "$BACKUP/SHA256SUMS") || {
  echo "could not back up $SAVE_DIR; not running" >&2; exit 2; }
restore() {
  (cd "$BACKUP" && cp -p ./*.hsv diablo.ini "$SAVE_DIR"/)
  if (cd "$SAVE_DIR" && sha256sum -c --quiet "$BACKUP/SHA256SUMS"); then
    echo "[soak_hud_panels] saves and diablo.ini restored and verified"
    rm -rf "$BACKUP"
  else
    echo "[soak_hud_panels] RESTORE CHECK FAILED; the backup is kept in $BACKUP" >&2
  fi
}
trap restore EXIT

export LD_LIBRARY_PATH="$MAIN/DevilutionX/build/3rdParty/bzip2:$PROJ/bin:${LD_LIBRARY_PATH:-}"
export D1_ASSETS_DIR="${D1_ASSETS_DIR:-$MAIN/assets}"
mkdir -p "$OUT"

rc=0
: > "$OUT/soak.log"
for SAVE in ${SOAK_SAVES:-1 0 2 3}; do
  env SOAK_SAVES="$SAVE" timeout -k 10 300 "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/offscreen_run.sh" 1920x1080 \
    "$GODOT_BIN" --display-driver wayland --path "$PROJ" --gpu-index 0 --script res://scripts/perf/soak_hud_panels.gd \
    > "$OUT/soak_full_$SAVE.log" 2>&1 || rc=1
  # The exit hang (IMPLEMENTATION_PLAN item 15): godot can ignore SIGTERM after its script finished, and
  # xvfb-run does not exec, so timeout cannot reach the orphan. Sweep any leftover soak process between
  # saves: an orphan would fight the next save for the GPU and could touch the saves after the wrapper
  # restores them. SIGKILL cannot corrupt anything — the restore at exit is checksummed.
  pkill -9 -f "soak_hud_panels.gd" 2>/dev/null || true
  grep -E '^\[SOAK\]|SCRIPT ERROR|malloc|SIGSEGV|Segmentation|double free|corrupted' "$OUT/soak_full_$SAVE.log" | tee -a "$OUT/soak.log"
  check_soak_log "$OUT/soak_full_$SAVE.log" "$SAVE" || rc=1
done
echo "$OUT rc=$rc"
exit $rc
