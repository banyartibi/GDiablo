#!/usr/bin/env bash
set -uo pipefail

# D1DE verification gate -- run everything that proves the build and the assets are still correct.
#   ./scripts/check_all.sh            # parse + no SDL + engine pictures only + GDScript suites (about 1.5 min)
#   ./scripts/check_all.sh --quick    # parse every script (about 10 s)
# Exit code: 0 = every gate passed, 1 = at least one failed.
# Godot is NOT in git (tools/godot4/ is ignored); set GODOT_BIN to a Godot 4.8 binary (4.7.2 backup: tools/godot4/godot4-4.7.2).
#
# "engine pictures only" is tools/verify_pbr_invariants.py (the view draws the engine's own pictures, Rules #1 and #2).
# It needs only python3 (standard library). Every check is absolute: any FAIL makes the run exit 1.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

QUICK=0
for arg in "$@"; do
  case "$arg" in
    --quick) QUICK=1 ;;
    -h|--help) grep '^#' "${BASH_SOURCE[0]}" | sed 's/^# //'; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

bash "$(dirname "${BASH_SOURCE[0]}")/lib/ensure_asset_gdignore.sh"   # folders that may still be on disk: no import scan
if [ -z "${GODOT_BIN:-}" ]; then
  if [ -x "$ROOT_DIR/tools/godot4/godot4" ]; then
    GODOT_BIN="$ROOT_DIR/tools/godot4/godot4"
  elif command -v godot >/dev/null 2>&1; then
    GODOT_BIN="$(command -v godot)"
  else
    echo "[SKIP] GDScript parse check: no Godot binary (set GODOT_BIN or install tools/godot4/godot4)"
    GODOT_BIN=""
  fi
fi

LOG_DIR="${KIROCREW_SCRATCH:-${TMPDIR:-/tmp}}"
fail=0

report() {
  local name="$1" rc="$2"
  if [ "$rc" -eq 0 ]; then
    printf '  %-26s PASS\n' "$name"
  else
    printf '  %-26s FAIL (exit %s)\n' "$name" "$rc"
    fail=$((fail + 1))
  fi
}

echo "== D1DE check gate ($ROOT_DIR)"

if [ -n "$GODOT_BIN" ]; then
  # A class_name merged into this checkout stays unknown until the import refreshes
  # .godot/global_script_class_cache.cfg. Run it when the cache is missing or older than any script.
  CACHE="$ROOT_DIR/godot_d1_3d/.godot/global_script_class_cache.cfg"
  if [ ! -f "$CACHE" ] || [ -n "$(find "$ROOT_DIR/godot_d1_3d" -path '*/.godot' -prune -o -name '*.gd' -newer "$CACHE" -print -quit)" ]; then
    "$GODOT_BIN" --headless --path godot_d1_3d --import >"$LOG_DIR/d1de_import.log" 2>&1
    report "godot --import (class cache)" $?
  fi

  # Parse EVERY script under scripts/ plus the test_*.gd suites (a parse error anywhere used to pass),
  # 8 at a time. One failing path is printed per failure.
  parse_one() { # $1 = path relative to godot_d1_3d
    "$GODOT_BIN" --headless --path godot_d1_3d --check-only --script "res://$1" >/dev/null 2>&1 || echo "$1"
  }
  export -f parse_one
  export GODOT_BIN
  script_list=$(cd godot_d1_3d && { find scripts -name '*.gd'; find . -maxdepth 1 -name 'test_*.gd' | sed 's|^\./||'; } | sort)
  parse_total=$(echo "$script_list" | wc -l)
  bad_list=$(echo "$script_list" | xargs -P 8 -I{} bash -c 'parse_one "$1"' _ {})
  if [ -z "$bad_list" ]; then
    report "parse $parse_total scripts" 0
  else
    report "parse $parse_total scripts" 1
    echo "$bad_list" | sed 's/^/    parse error: /'
  fi
fi

if [ "$QUICK" -eq 0 ]; then
  bash "$ROOT_DIR/scripts/check_no_sdl.sh" >"$LOG_DIR/d1de_no_sdl.log" 2>&1
  report "no SDL in the core" $?
  sed 's/^/    /' "$LOG_DIR/d1de_no_sdl.log"

  python3 "$ROOT_DIR/tools/verify_pbr_invariants.py" --self-test >"$LOG_DIR/d1de_pictures.log" 2>&1 \
    && python3 "$ROOT_DIR/tools/verify_pbr_invariants.py" >>"$LOG_DIR/d1de_pictures.log" 2>&1
  report "engine pictures only" $?
  tail -6 "$LOG_DIR/d1de_pictures.log" | sed 's/^/    /'

  : >"$LOG_DIR/d1de_packages.log"
  rc=0
  for tool in version check_apk check_dll check_desktop check_public; do
    python3 "$ROOT_DIR/tools/$tool.py" --self-test >>"$LOG_DIR/d1de_packages.log" 2>&1 || rc=1
  done
  report "version and package checks" $rc
  sed 's/^/    /' "$LOG_DIR/d1de_packages.log"

  bash "$ROOT_DIR/scripts/run_tests.sh" >"$LOG_DIR/d1de_suites.log" 2>&1
  rc=$?
  report "GDScript suites" $rc
  [ "$rc" -eq 0 ] || tail -15 "$LOG_DIR/d1de_suites.log" | sed 's/^/    /'
fi

echo "--"
if [ "$fail" -eq 0 ]; then
  echo "ALL CHECKS PASS"
  exit 0
fi
echo "$fail check(s) failed."
exit 1
