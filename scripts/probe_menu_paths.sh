#!/usr/bin/env bash
# Run godot_d1_3d/probe_menu_paths.gd (credits, new hero, start it) on a temp copy of the player's saves and
# diablo.ini (D1DE_SAVE_DIR, D1DE_CONFIG_DIR), so the probe never writes the real ones; afterwards the real
# folder is checked against its checksums. Headless Godot (no window, no GPU). Exit 0 = every check passed.
#
#   ./scripts/probe_menu_paths.sh

set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="${D1DE_MAIN_REPO:-$REPO}"
PROJ="$REPO/godot_d1_3d"
SAVE_DIR="${SAVE_DIR:-$HOME/.local/share/diasurgical/devilution}"
GODOT_BIN="${GODOT_BIN:-$MAIN/tools/godot4/godot4}"
LOG="$REPO/scratch/probe_menu_paths.log"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }
mkdir -p "$REPO/scratch"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/d1de_probe_saves.XXXXXX")"
SUMS="$WORK/REAL_SHA256SUMS"
(cd "$SAVE_DIR" && cp -p ./*.hsv diablo.ini "$WORK"/ && sha256sum ./*.hsv diablo.ini > "$SUMS") || {
  echo "[probe_menu_paths] could not copy the saves, not running" >&2; exit 2; }
check_real() {
  if (cd "$SAVE_DIR" && sha256sum -c --quiet "$SUMS") && [ "$(ls "$SAVE_DIR"/*.hsv | wc -l)" = "$(grep -c '\.hsv$' "$SUMS")" ]; then
    echo "[probe_menu_paths] the player's saves and diablo.ini are unchanged"
    rm -rf "$WORK"
  else
    echo "[probe_menu_paths] REAL SAVE FOLDER CHANGED: the copies taken before the run are in $WORK" >&2
  fi
}
trap check_real EXIT

export D1DE_SAVE_DIR="$WORK" D1DE_CONFIG_DIR="$WORK" D1DE_SKIP_INTRO=1
export LD_LIBRARY_PATH="$REPO/DevilutionX/build/3rdParty/bzip2:$PROJ/bin:${LD_LIBRARY_PATH:-}"
export D1_ASSETS_DIR="${D1_ASSETS_DIR:-$REPO/assets}"
timeout -k 10 180 "$GODOT_BIN" --headless --path "$PROJ" -s res://probe_menu_paths.gd > "$LOG" 2>&1
rc=$?
grep -E "^(PASS|FAIL):|^\[PROBE\]" "$LOG"
grep -q '^\[PROBE\] menu paths: OK' "$LOG" || { echo "[probe_menu_paths] FAIL (rc=$rc), log: $LOG" >&2; exit 1; }
exit 0
