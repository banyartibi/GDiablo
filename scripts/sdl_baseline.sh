#!/usr/bin/env bash
# Baseline and comparison for the SDL-free core (plan item 87, docs/superpowers/plans/2026-12-21-sdl-free-core.md).
#
#   scripts/sdl_baseline.sh --make      # once, before stage 0's code changes: writes scratch/sdl_baseline/base/
#   scripts/sdl_baseline.sh --compare   # after every stage: writes scratch/sdl_baseline/now/ and diffs it with base/
#
# What is compared (all of it built from the player's MPQ, so it stays in scratch/ and is never committed, Rule #12):
# - raw_sprites_pixels.txt: decoded RGBA pixels of a full 1x sprite export (tools/png_pixel_manifest.py). The export,
#   which runs inside headless Godot since stage 1,
#   goes through scripts/export_raw_sprites.sh into scratch/sdl_baseline/export_<mode>/, never into the real
#   scratch/raw_sprites/.
# - smk_<name>.txt: per-frame and audio hashes of two cutscenes (scratch/host_tests/smk_hash).
# - settings.json: every engine setting as read from a copy of the baseline diablo.ini (test_settings_dump.gd with
#   D1DE_CONFIG_DIR), so the player's own diablo.ini is never read for it or written.
# Exit 0 when everything matches; 1 with the differing files listed otherwise; 2 on a setup error.
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$REPO/scripts/lib/venv.sh"
require_venv
DATA_DIR="${D1DE_DATA_DIR:-$HOME/.local/share/diasurgical/devilution}"
DIR="$REPO/scratch/sdl_baseline"
VIDEOS=("gendata\\diabvic1.smk" "gendata\\fprst3.smk")

case "${1:-}" in
  --make) MODE=base ;;
  --compare) MODE=now ;;
  *) grep '^#' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
if [ "$MODE" = now ] && [ ! -f "$DIR/base/raw_sprites_pixels.txt" ]; then
  echo "ERROR: no baseline in $DIR/base; run --make first" >&2; exit 2
fi
MPQ="$(ls "$DATA_DIR"/[Dd][Ii][Aa][Bb][Dd][Aa][Tt].[Mm][Pp][Qq] 2>/dev/null | head -1)"
[ -n "$MPQ" ] || { echo "ERROR: no DIABDAT.MPQ in $DATA_DIR" >&2; exit 2; }

OUT="$DIR/$MODE"
rm -rf "$OUT"
mkdir -p "$OUT" "$DIR/smk"
"$REPO/scripts/build_host_tests.sh" >"$OUT/build_host_tests.log" 2>&1 || { echo "ERROR: host tools did not build ($OUT/build_host_tests.log)" >&2; exit 2; }
HT="$REPO/scratch/host_tests"

# 1. Cutscenes: extracted once (the input never changes), hashed every time.
for v in "${VIDEOS[@]}"; do
  name="$(basename "${v//\\//}" .smk)"
  if [ ! -f "$DIR/smk/$name.smk" ]; then
    "$HT/extract_mpq_file" "$MPQ" "$v" "$DIR/smk/$name.smk" >/dev/null || { echo "ERROR: cannot extract $v" >&2; exit 2; }
  fi
  "$HT/smk_hash" "$DIR/smk/$name.smk" >"$OUT/smk_$name.txt" || { echo "ERROR: smk_hash failed on $name" >&2; exit 2; }
done

# 2. Settings, read from a temporary copy of the baseline diablo.ini.
[ "$MODE" = base ] && cp "$DATA_DIR/diablo.ini" "$DIR/diablo.ini"
CFG="$(mktemp -d)"
cp "$DIR/diablo.ini" "$CFG/diablo.ini"
D1DE_CONFIG_DIR="$CFG" D1DE_SETTINGS_DUMP="$OUT/settings.json" \
  "$REPO/scripts/run_tests.sh" --all test_settings_dump.gd >"$OUT/settings_dump.log" 2>&1
rc=$?
rm -rf "$CFG"
[ "$rc" -eq 0 ] && [ -s "$OUT/settings.json" ] || { echo "ERROR: settings dump failed ($OUT/settings_dump.log)" >&2; exit 2; }

# 3. A full 1x sprite export into its own root, then its pixel manifest.
EXPORT_ROOT="$DIR/export_$MODE"
rm -rf "$EXPORT_ROOT"
mkdir -p "$EXPORT_ROOT/scratch"
D1DE_REPO_ROOT="$EXPORT_ROOT" "$REPO/scripts/export_raw_sprites.sh" >"$OUT/export.log" 2>&1 \
  || { echo "ERROR: export failed ($OUT/export.log)" >&2; exit 2; }
"$PY" "$REPO/tools/png_pixel_manifest.py" "$EXPORT_ROOT/scratch/raw_sprites" -o "$OUT/raw_sprites_pixels.txt" \
  || { echo "ERROR: pixel manifest failed" >&2; exit 2; }

echo "[baseline] $MODE: $(wc -l <"$OUT/raw_sprites_pixels.txt") sprite frames, $(cat "$OUT"/smk_*.txt | grep -vc '^audio') video frames"
[ "$MODE" = base ] && exit 0

status=0
for f in raw_sprites_pixels.txt settings.json "${VIDEOS[@]}"; do
  case "$f" in *.smk) f="smk_$(basename "${f//\\//}" .smk).txt" ;; esac
  if cmp -s "$DIR/base/$f" "$OUT/$f"; then
    echo "[baseline] same: $f"
  else
    echo "[baseline] DIFFERENT: $f ($(diff "$DIR/base/$f" "$OUT/$f" | grep -c '^[<>]') changed lines)"
    status=1
  fi
done
exit "$status"
