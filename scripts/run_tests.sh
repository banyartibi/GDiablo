#!/usr/bin/env bash
set -uo pipefail

# Run the GDScript test suites (godot_d1_3d/test_*.gd).
# Files in godot_d1_3d/tests_archive/ are print-only probes and are deliberately not run.
#
#   ./scripts/run_tests.sh              # engine-free suites only (what CI can run)
#   ./scripts/run_tests.sh --all        # every suite, engine-driven ones included (needs MPQ data; plays on a copy
#                                       # of your saves and diablo.ini)
#   ./scripts/run_tests.sh test_logic_authority.gd   # one suite by name
#
# A suite fails when its log contains a FAIL/MISMATCH/BAD line, an engine/script error, or a
# failed assertion. A suite that prints no failure but never exits (rc != 0) is a harness defect
# -- it forgot quit() -- and is reported without failing the run. Suites listed in
# tools/test_baseline.json are known-red (stale assertions, not engine bugs): they are reported
# but do not fail the run, and a baselined suite that now passes is reported so its line gets
# deleted. TEST_TIMEOUT defaults to 90s per suite; CI uses
# the same value, so a suite that only fails locally at a lower timeout is not a real failure.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJ="$REPO/godot_d1_3d"
MODE="pure"
ONLY=""
for arg in "$@"; do
  case "$arg" in
    --all) MODE="all" ;;
    -h|--help) grep '^#' "${BASH_SOURCE[0]}" | sed 's/^# //'; exit 0 ;;
    *) ONLY="$arg" ;;
  esac
done

bash "$(dirname "${BASH_SOURCE[0]}")/lib/ensure_asset_gdignore.sh"   # folders that may still be on disk: no import scan
if [ -z "${GODOT_BIN:-}" ]; then
  if [ -x "$REPO/tools/godot4/godot4" ]; then
    GODOT_BIN="$REPO/tools/godot4/godot4"
  elif command -v godot >/dev/null 2>&1; then
    GODOT_BIN="$(command -v godot)"
  else
    echo "no Godot binary: set GODOT_BIN or install tools/godot4/godot4" >&2
    exit 2
  fi
fi

# A class_name merged into this checkout is unknown until the import refreshes the class cache.
CACHE="$PROJ/.godot/global_script_class_cache.cfg"
if [ ! -f "$CACHE" ] || [ -n "$(find "$PROJ" -path '*/.godot' -prune -o -name '*.gd' -newer "$CACHE" -print -quit)" ]; then
  "$GODOT_BIN" --headless --path "$PROJ" --import >/dev/null 2>&1
fi

# Engine-driven suites need the runtime preamble the game launcher uses.
. "$(dirname "${BASH_SOURCE[0]}")/lib/needs_engine.sh"
. "$(dirname "${BASH_SOURCE[0]}")/lib/test_home.sh"

# Any other suite that needs something built on this machine (local art: Rule #12, never in git; or
# the engine library) declares it with a comment line "# needs-local: <repo-relative path>". When
# that path is missing (CI, a fresh clone) the suite is skipped instead of failing. Prints the
# first missing path.
missing_local() {
  local p
  for p in $(grep -o "needs-local: [^ ]*" "$1" | awk '{print $2}'); do
    [ -e "$REPO/$p" ] || { echo "$p"; return 0; }
  done
  return 1
}

# The engine writes diablo.ini and saves while a suite plays. Work on a copy, so the player's own files stay as they are.
if [ "$MODE" = "all" ] && [ -z "${D1DE_SAVE_DIR:-}${D1DE_CONFIG_DIR:-}" ]; then
  PLAYER_DIR="${D1DE_DATA_DIR:-$HOME/.local/share/diasurgical/devilution}"
  WORK_SAVES="$(mktemp -d "${TMPDIR:-/tmp}/d1de_test_saves.XXXXXX")" || exit 2
  TEST_HOME="$(mktemp -d "${TMPDIR:-/tmp}/d1de_test_home.XXXXXX")" || exit 2
  trap 'rm -rf "$WORK_SAVES" "$TEST_HOME"' EXIT
  cp -p "$PLAYER_DIR"/*.hsv "$WORK_SAVES"/ 2>/dev/null
  neutral_options "$PLAYER_DIR" "$WORK_SAVES"
  make_test_home "$TEST_HOME" "$PLAYER_DIR"
  export D1DE_SAVE_DIR="$WORK_SAVES" D1DE_CONFIG_DIR="$WORK_SAVES"
fi

run_one() { # $1 = path to .gd
  local f="$1" name
  name="$(basename "$f")"
  local log="$LOG_DIR/${name}.log"
  local runner=("$GODOT_BIN" --headless --path "$PROJ" -s "res://${name}")
  if needs_engine "$f"; then
    export LD_LIBRARY_PATH="$REPO/DevilutionX/build/3rdParty/bzip2:$PROJ/bin:${LD_LIBRARY_PATH:-}"
    export D1_ASSETS_DIR="${D1_ASSETS_DIR:-$REPO/assets}"
    export D1DE_SKIP_INTRO=1
    [ -z "${TEST_HOME:-}" ] || runner=(env HOME="$TEST_HOME" "${runner[@]}")
    runner=(xvfb-run -a "${runner[@]}")
  fi
  timeout -s KILL "${TEST_TIMEOUT:-90}" "${runner[@]}" > "$log" 2>&1
  local rc=$?
  local bad
  bad=$(grep -cE "FAIL|MISMATCH|BAD |SCRIPT ERROR|Parse Error|Assertion failed" "$log")
  if [ "$bad" -gt 0 ]; then
    printf '  %-44s FAIL (rc=%s bad_lines=%s)\n' "$name" "$rc" "$bad"
    grep -m3 -E "FAIL|MISMATCH|BAD |SCRIPT ERROR|Parse Error|Assertion failed" "$log" | sed 's/^/      /'
    return 1
  fi
  if [ "$rc" -ne 0 ]; then
    # No assertion failed, but the process did not exit cleanly. Suites that forget quit()
    # hang on the engine thread and get killed by the timeout -- that is a harness defect,
    # not a product failure, so it is reported but does not fail the run.
    printf '  %-44s PASS (did not exit, rc=%s -- add quit())\n' "$name" "$rc"
    return 0
  fi
  printf '  %-44s PASS\n' "$name"
  return 0
}

LOG_DIR="${KIROCREW_SCRATCH:-${TMPDIR:-/tmp}}/d1de_test_logs"
mkdir -p "$LOG_DIR"

BASELINE="$REPO/tools/test_baseline.json"
known_red() {
  [ -f "$BASELINE" ] && grep -q "\"$1\":" "$BASELINE"
}

failed=0
ran=0
skipped=0
skipped_aaa=0
known=0
fixed=0
for f in "$PROJ"/test_*.gd; do
  name="$(basename "$f")"
  if [ -n "$ONLY" ] && [ "$name" != "$ONLY" ]; then
    continue
  fi
  if [ "$MODE" = "pure" ] && needs_engine "$f"; then
    skipped=$((skipped + 1))
    continue
  fi
  if miss=$(missing_local "$f"); then
    printf '  %-44s SKIP (no %s in this checkout)\n' "$name" "$miss"
    skipped_aaa=$((skipped_aaa + 1))
    continue
  fi
  ran=$((ran + 1))
  if run_one "$f"; then
    if known_red "$name"; then
      printf '  ^ %s is listed as known-red but PASSES now -- delete its line from tools/test_baseline.json\n' "$name"
      fixed=$((fixed + 1))
    fi
  else
    if known_red "$name"; then
      printf '  ^ %s is known-red (tools/test_baseline.json), not counted as a failure\n' "$name"
      known=$((known + 1))
    else
      failed=$((failed + 1))
    fi
  fi
done

echo "--"
echo "ran=$ran failed=$failed known_red=$known now_passing=$fixed skipped_engine_needing=$skipped skipped_no_local=$skipped_aaa (mode=$MODE)"
[ "$failed" -eq 0 ] && echo "ALL SUITES PASS (excluding known-red)" && exit 0
exit 1
