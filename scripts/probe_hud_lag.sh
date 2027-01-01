#!/usr/bin/env bash
set -uo pipefail

# R-5 HUD lag probe: load a Town save and measure frame times with the inventory closed / open, while drinking
# 8 belt potions and while clicking the backpack, in the Legacy and Definitive looks (godot_d1_3d/scripts/perf/probe_hud_lag.gd).
#
#   ./scripts/probe_hud_lag.sh                    # save 1 (Town), 30 s idle scenarios
#   PROBE_SAVE=1 PROBE_SECS=30 ./scripts/probe_hud_lag.sh
#   D1DE_MAIN_REPO=<checkout>                     # where DevilutionX/build, assets/ and Godot live (a worktree has none)
#
# Output: scratch/hud_lag/probe.log ([PROBE] lines and the view's D1DE_PERF [PERF] lines).
# It plays a REAL save (it drinks potions); every *.hsv and diablo.ini is backed up first and restored on exit.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="${D1DE_MAIN_REPO:-$REPO}"
PROJ="$REPO/godot_d1_3d"
OUT="$REPO/scratch/hud_lag"
SAVE_DIR="${SAVE_DIR:-$HOME/.local/share/diasurgical/devilution}"
GODOT_BIN="${GODOT_BIN:-$MAIN/tools/godot4/godot4}"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }

BACKUP="$(mktemp -d "${TMPDIR:-/tmp}/d1de_probe_saves.XXXXXX")"
(cd "$SAVE_DIR" && cp -p ./*.hsv diablo.ini "$BACKUP"/ && sha256sum ./*.hsv diablo.ini > "$BACKUP/SHA256SUMS") || {
  echo "could not back up $SAVE_DIR; not running" >&2; exit 2; }
restore() {
  (cd "$BACKUP" && cp -p ./*.hsv diablo.ini "$SAVE_DIR"/)
  if (cd "$SAVE_DIR" && sha256sum -c --quiet "$BACKUP/SHA256SUMS"); then
    echo "[probe_hud_lag] saves and diablo.ini restored and verified"
    rm -rf "$BACKUP"
  else
    echo "[probe_hud_lag] RESTORE CHECK FAILED; the backup is kept in $BACKUP" >&2
  fi
}
trap restore EXIT

export LD_LIBRARY_PATH="$MAIN/DevilutionX/build/3rdParty/bzip2:$PROJ/bin:${LD_LIBRARY_PATH:-}"
export D1_ASSETS_DIR="${D1_ASSETS_DIR:-$MAIN/assets}"
mkdir -p "$OUT"

env D1DE_PERF=1 PROBE_SAVE="${PROBE_SAVE:-1}" PROBE_SECS="${PROBE_SECS:-30}" timeout 900 "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/offscreen_run.sh" ${PROBE_RES:-1920x1080} \
  "$GODOT_BIN" --display-driver wayland --path "$PROJ" --gpu-index 0 --script res://scripts/perf/probe_hud_lag.gd 2>&1 \
  > "$OUT/probe_full.log"; grep -E '^\[PROBE\]|^\[PERF\]|SCRIPT ERROR' "$OUT/probe_full.log" | tee "$OUT/probe.log"
echo "$OUT"
