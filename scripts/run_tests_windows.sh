#!/usr/bin/env bash
set -uo pipefail

# The engine-driven suites as a Windows program under Wine (plan item 22), several at a time, as a user whose name has
# accents. Each plays on its own copy of your saves. Needs MinGW, Wine and the game files.
#
#   ./scripts/run_tests_windows.sh                       # builds the test export first, then all of them
#   ./scripts/run_tests_windows.sh test_a.gd test_b.gd   # these ones
#   NO_BUILD=1 ./scripts/run_tests_windows.sh            # with the test export that is there
#
# The other suites read the project's source files, which an export does not have; run_tests.sh covers them.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJ="$REPO/godot_d1_3d"
OUT="$REPO/scratch/windows_tests"
PLAYER_DIR="${D1DE_DATA_DIR:-$HOME/.local/share/diasurgical/devilution}"
export OUT PLAYER_DIR
. "$REPO/scripts/lib/needs_engine.sh"
. "$REPO/scripts/lib/test_home.sh"

[ "${NO_BUILD:-0}" = 1 ] || DEBUG_FOLDER="$OUT/game" "$REPO/scripts/build_desktop.sh" windows >/dev/null || exit 1
[ -f "$OUT/game/DiabloDefinitiveEdition.exe" ] || { echo "no test export in $OUT/game" >&2; exit 2; }

export D1DE_TEST_REPO="Z:$REPO"
export WINEPREFIX="$REPO/scratch/wine" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=;winedbg.exe=" USER="Árpád" USERNAME="Árpád"
DATA="$WINEPREFIX/drive_c/users/Árpád/AppData/Roaming/DiabloDefinitiveEdition"
wineboot -u >/dev/null 2>&1
# The suites look for the game files and the heroes under HOME, which Wine does not hand on.
TEST_HOME="$(mktemp -d "${TMPDIR:-/tmp}/d1de_test_home.XXXXXX")" || exit 2
trap 'rm -rf "$TEST_HOME"' EXIT
make_test_home "$TEST_HOME" "$PLAYER_DIR"
wine reg add 'HKCU\Environment' /v HOME /d "Z:$TEST_HOME" /f >/dev/null 2>&1
mkdir -p "$DATA" "$OUT/logs"
for file in DIABDAT.MPQ hellfire.mpq hfmonk.mpq hfmusic.mpq hfvoice.mpq; do
  [ -e "$DATA/$file" ] || ln -s "$PLAYER_DIR/$file" "$DATA/$file"
done

suites=("$@")
if [ ${#suites[@]} = 0 ]; then
  for f in "$PROJ"/test_*.gd; do
    case "$(basename "$f")" in
      test_engine_tool_run.gd) continue ;;    # runs one of the project's shell scripts
      test_sdl_not_started.gd) continue ;;    # reads /proc/self/maps; check_dll.py knows what the DLL needs
    esac
    needs_engine "$f" && suites+=("$(basename "$f")")
  done
fi

run_one() {
  local name="$1" log="$OUT/logs/$1.log" saves="$OUT/saves_$1" rc bad
  rm -rf "$saves"; mkdir -p "$saves"
  cp -p "$PLAYER_DIR"/*.hsv "$saves"/ 2>/dev/null
  neutral_options "$PLAYER_DIR" "$saves"
  cd "$OUT/game" || return 1
  D1DE_SAVE_DIR="Z:$saves" D1DE_CONFIG_DIR="Z:$saves" D1DE_SKIP_INTRO=1 \
    timeout -s KILL "${TEST_TIMEOUT:-90}" wine DiabloDefinitiveEdition.exe --headless -s "res://$name" > "$log" 2>&1
  rc=$?
  rm -rf "$saves"
  bad=$(grep -cE "FAIL|MISMATCH|BAD |SCRIPT ERROR|Parse Error|Assertion failed" "$log")
  if [ "$bad" -gt 0 ] || [ "$rc" -ne 0 ]; then
    printf '  %-44s FAIL (rc=%s bad_lines=%s)\n' "$name" "$rc" "$bad"
    grep -m3 -E "FAIL|MISMATCH|BAD |SCRIPT ERROR|Parse Error|Assertion failed" "$log" | sed 's/^/      /' | cut -c1-240
    return 1
  fi
  printf '  %-44s PASS (%s checks)\n' "$name" "$(grep -cE "PASS|^OK" "$log")"
}
export -f run_one neutral_options
printf '%s\n' "${suites[@]}" | xargs -P "${JOBS:-4}" -I{} bash -c 'run_one {}'
rc=$?
wineserver -k 2>/dev/null
[ "$rc" = 0 ] && echo "ALL ${#suites[@]} SUITES PASS ON WINDOWS (WINE)" || echo "SOME SUITES FAILED ON WINDOWS (WINE); logs in $OUT/logs"
exit "$rc"
