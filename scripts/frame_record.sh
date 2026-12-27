#!/usr/bin/env bash
# Record and comparison of what a frame of the engine decides and exports (plan item 90, stage 5): the target under the
# mouse for thousands of mouse positions, item labels, panels, zoom, the pause, a shop, missiles, messages.
#
#   scripts/frame_record.sh --make      # on the code before a change: scratch/frame_record/base/record.txt
#   scripts/frame_record.sh --compare   # after it: scratch/frame_record/now/record.txt, and diff
#   scripts/frame_record.sh --cpu       # the engine thread's processor time (90 s): scratch/frame_record/cpu.txt
#
# The recorder is godot_d1_3d/test_frame_record_engine.gd. The first run makes two saves in
# scratch/frame_record/fixture/ (copies of test hero 50 with six items on the floor); later runs start from them.
# The player's own saves are only read. Nothing here leaves the machine (Rule #12).
# Exit 0 when the records match, 1 with the first differences otherwise, 2 on a setup error.
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJ="$REPO/godot_d1_3d"
DIR="$REPO/scratch/frame_record"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }
export D1DE_SKIP_INTRO=1 D1_ASSETS_DIR="${D1_ASSETS_DIR:-$REPO/assets}"
export LD_LIBRARY_PATH="$REPO/DevilutionX/build/3rdParty/bzip2:$PROJ/bin:${LD_LIBRARY_PATH:-}"

play() { # <log> <variable=value>...
  local log="$1"; shift
  env "$@" timeout -k 10 900 "$GODOT_BIN" --headless --path "$PROJ" -s res://test_frame_record_engine.gd >"$log" 2>&1 \
    && ! grep -q "SCRIPT ERROR" "$log" \
    || { echo "ERROR: the recorder failed ($log)" >&2; grep -m5 -E "FAIL|SCRIPT ERROR" "$log" >&2; exit 2; }
}

case "${1:-}" in
  --make) MODE=base ;;
  --compare) MODE=now ;;
  --cpu) MODE=cpu ;;
  *) grep '^#' "${BASH_SOURCE[0]}" | sed '1d; s/^# \{0,1\}//'; exit 2 ;;
esac
mkdir -p "$DIR/fixture"
if [ ! -f "$DIR/fixture/single_91.hsv" ]; then
  [ "$MODE" = base ] || [ "$MODE" = cpu ] || { echo "ERROR: no fixture in $DIR; run --make first" >&2; exit 2; }
  play "$DIR/fixture.log" FRAME_RECORD_FIXTURE="$DIR/fixture"
fi
if [ "$MODE" = cpu ]; then
  play "$DIR/cpu.log" FRAME_RECORD_CPU="$DIR/cpu.txt" FRAME_RECORD_FROM="$DIR/fixture"
  cat "$DIR/cpu.txt"
  exit 0
fi
mkdir -p "$DIR/$MODE"
play "$DIR/$MODE/record.log" FRAME_RECORD_OUT="$DIR/$MODE/record.txt" FRAME_RECORD_FROM="$DIR/fixture"
echo "[frame_record] $(wc -l < "$DIR/$MODE/record.txt") lines in $DIR/$MODE/record.txt"
[ "$MODE" = base ] && exit 0
if diff "$DIR/base/record.txt" "$DIR/now/record.txt" >"$DIR/now/diff.txt"; then
  echo "[frame_record] same as the base"
  exit 0
fi
echo "[frame_record] $(grep -c '^>' "$DIR/now/diff.txt") lines differ:"
head -20 "$DIR/now/diff.txt"
exit 1
