#!/usr/bin/env bash
set -uo pipefail

# Export the raw 1x sprite frames from your own Diablo MPQ files into scratch/raw_sprites/.
#
# scratch/raw_sprites/ holds the 1x frames as PNG. It is the reference for scripts/sdl_baseline.sh,
# tools/monster_compare_sheet.py and godot_d1_3d/test_engine_tool_run.gd. It is derived
# from proprietary Blizzard data, so it is never in git or in a release: every machine
# exports its own copy. Takes about a minute; no GPU needed.
#
#   ./scripts/export_raw_sprites.sh                # export whatever is missing (resumable)
#   ./scripts/export_raw_sprites.sh --force        # re-export everything
#   D1DE_REPO_ROOT=/tmp/x ./scripts/export_raw_sprites.sh   # write under /tmp/x instead
#
# The exporter (DevilutionX/Source/engine/remaster_exporter.cpp) writes under D1DE_REPO_ROOT;
# this script sets it to the repo it lives in, so any clone exports into its own scratch/.
#
# Needs: godot_d1_3d/bin/libdiablo.linux.template_debug.x86_64.so (built by ./build_gdextension.sh),
# tools/godot4/godot4 (the exporter runs inside headless Godot) and DIABDAT.MPQ (+ the Hellfire MPQs for the
# Hellfire classes) in D1DE_DATA_DIR (default ~/.local/share/diasurgical/devilution).
#
# Known exporter issues handled here:
# - The spellbook sheets data\spellbk / data\spellbkb used to crash the heap (a wrong width hint,
#   76 instead of 61, for the tabs; plan item 37). Fixed in the exporter, which now also skips any frame
#   whose run data does not fit its header and creates output folders only once a frame is written. The
#   loop below still re-runs after a crash as a safety net (a crashed folder is non-empty, so it is skipped).

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ROOT="${D1DE_REPO_ROOT:-$REPO}"   # exporter output root; remaster_exporter.cpp reads this env var
RAW="$ROOT/scratch/raw_sprites"
DATA_DIR="${D1DE_DATA_DIR:-$HOME/.local/share/diasurgical/devilution}"

FORCE=0
for arg in "$@"; do
  case "$arg" in
    --force) FORCE=1 ;;
    -h|--help) grep '^#' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

SO="$REPO/godot_d1_3d/bin/libdiablo.linux.template_debug.x86_64.so"
[ -f "$SO" ] || { echo "ERROR: $SO not built; run ./build_gdextension.sh" >&2; exit 2; }
ls "$DATA_DIR"/[Dd][Ii][Aa][Bb][Dd][Aa][Tt].[Mm][Pp][Qq] >/dev/null 2>&1 || {
  echo "ERROR: no DIABDAT.MPQ in $DATA_DIR (set D1DE_DATA_DIR)" >&2; exit 2; }

if [ "$FORCE" -eq 1 ] && [ -d "$RAW" ]; then
  echo "[raw] --force: clearing $RAW"
  rm -rf "$RAW"
fi
mkdir -p "$RAW"

export D1DE_REPO_ROOT="$ROOT"
LOG_DIR="${TMPDIR:-/tmp}/d1de_raw_export"
mkdir -p "$LOG_DIR"

prev=-1
status=1
for run in $(seq 1 40); do
  "$REPO/scripts/lib/engine_tool_run.sh" --data-dir "$DATA_DIR" -- --remaster-assets >"$LOG_DIR/run$run.log" 2>&1
  rc=$?
  n=$(find "$RAW" -mindepth 1 -maxdepth 1 -type d | wc -l)
  echo "[raw] run $run: exit $rc, $n folders"
  if [ "$rc" -eq 0 ]; then status=0; break; fi
  if [ "$n" -eq "$prev" ]; then
    echo "[raw] no progress after a crash; last log: $LOG_DIR/run$run.log" >&2
    tail -3 "$LOG_DIR/run$run.log" >&2
    break
  fi
  prev=$n
done

echo "[raw] $(find "$RAW" -type f -name '*.png' | wc -l) frames in $(find "$RAW" -mindepth 1 -maxdepth 1 -type d | wc -l) folders ($(du -sh "$RAW" | cut -f1))"
exit $status
