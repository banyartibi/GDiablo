#!/usr/bin/env bash
set -uo pipefail

# R-9 probe launcher (plan 2026-12-07-r9-remake-playtest-fixes, Task 1): the hidden vanilla panel's hover
# strings must not leak into the hover-info export in Definitive mode (godot_d1_3d/scripts/perf/probe_hover_leak.gd).
#
#   PROBE_SAVE=1 ./scripts/probe_hover_leak.sh
#   D1DE_MAIN_REPO=<checkout>                     # where DevilutionX/build deps and Godot live (a worktree has neither)
#
# Output: scratch/hover_leak/probe.log ([HOVER] lines). It plays a REAL save; every *.hsv and diablo.ini
# is backed up first and restored on exit. Exit 0 = all three legs passed.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="${D1DE_MAIN_REPO:-$REPO}"
PROJ="$REPO/godot_d1_3d"
OUT="$REPO/scratch/hover_leak"
SAVE_DIR="${SAVE_DIR:-$HOME/.local/share/diasurgical/devilution}"
GODOT_BIN="${GODOT_BIN:-$MAIN/tools/godot4/godot4}"
PROBE_SAVE="${PROBE_SAVE:-1}"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }

BACKUP="$(mktemp -d "${TMPDIR:-/tmp}/d1de_probe_saves.XXXXXX")"
(cd "$SAVE_DIR" && cp -p ./*.hsv diablo.ini "$BACKUP"/ && sha256sum ./*.hsv diablo.ini > "$BACKUP/SHA256SUMS") || {
  echo "could not back up $SAVE_DIR; not running" >&2; exit 2; }
restore() {
  (cd "$BACKUP" && cp -p ./*.hsv diablo.ini "$SAVE_DIR"/)
  if (cd "$SAVE_DIR" && sha256sum -c --quiet "$BACKUP/SHA256SUMS"); then
    echo "[probe_hover_leak] saves and diablo.ini restored and verified"
    rm -rf "$BACKUP"
  else
    echo "[probe_hover_leak] RESTORE CHECK FAILED; the backup is kept in $BACKUP" >&2
  fi
}
trap restore EXIT

export LD_LIBRARY_PATH="$MAIN/DevilutionX/build/3rdParty/bzip2:$PROJ/bin:${LD_LIBRARY_PATH:-}"
export D1_ASSETS_DIR="${D1_ASSETS_DIR:-$MAIN/assets}"
mkdir -p "$OUT"

rc=0
: > "$OUT/probe.log"
env PROBE_SAVE="$PROBE_SAVE" timeout 300 "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/offscreen_run.sh" 1920x1080 \
  "$GODOT_BIN" --display-driver wayland --path "$PROJ" --gpu-index 0 --script res://scripts/perf/probe_hover_leak.gd \
  > "$OUT/probe_full.log" 2>&1 || rc=$?
grep -E '^\[HOVER\]|SCRIPT ERROR|malloc|SIGSEGV|Segmentation|double free|corrupted' "$OUT/probe_full.log" | tee -a "$OUT/probe.log"
echo "$OUT rc=$rc"
exit $rc