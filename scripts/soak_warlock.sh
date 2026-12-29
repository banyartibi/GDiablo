#!/usr/bin/env bash
set -uo pipefail

# Rule #6 soak of the Warlock with the picture on (godot_d1_3d/scripts/perf/soak_warlock.gd), about two minutes: Town, Cathedral,
# Catacombs, Caves, Hell and back, with bound demons, his spells, open panels and both looks. A new hero in a temp folder;
# the player's saves are not touched. It uses the graphics card.
#
#   ./scripts/soak_warlock.sh        # log: scratch/soak_warlock.log
#   SOAK_SYSTEM=windows ./scripts/soak_warlock.sh   # the same as a Windows program under Wine, with the test export and
#                                                   # the Wine folder of run_tests_windows.sh; log: scratch/soak_warlock_windows.log
#   SOAK_PICTURES=<folder>           # a picture of each level in both looks

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
HOME_DIR="${GAME_DIR:-$HOME/.local/share/diasurgical/devilution}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/d1de_soak.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
. "$REPO/scripts/lib/test_home.sh"
neutral_options "$HOME_DIR" "$WORK"; [ -f "$WORK/diablo.ini" ] || exit 2
SYSTEM="${SOAK_SYSTEM:-linux}"
LOG="${SOAK_LOG:-$REPO/scratch/soak_warlock$([ "$SYSTEM" = linux ] || echo "_$SYSTEM").log}"
mkdir -p "$(dirname "$LOG")"
[ -z "${SOAK_PICTURES:-}" ] || { mkdir -p "$SOAK_PICTURES"; SOAK_PICTURES="$(realpath "$SOAK_PICTURES")"; export SOAK_PICTURES; }
if [ "$SYSTEM" = windows ]; then
  cd "$REPO/scratch/windows_tests/game" || exit 2
  env D1DE_DEV_WARP=1 D1DE_SAVE_DIR="Z:$WORK" D1DE_CONFIG_DIR="Z:$WORK" SOAK_PICTURES="${SOAK_PICTURES:+Z:$SOAK_PICTURES}" \
    WINEPREFIX="$REPO/scratch/wine" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=;winedbg.exe=" USER="Árpád" USERNAME="Árpád" \
    timeout -k 5 280 "$REPO/scripts/lib/offscreen_run.sh" "${SOAK_RES:-1920x1080}" \
    wine DiabloDefinitiveEdition.exe --rendering-method "${SOAK_RENDERER:-forward_plus}" -s res://scripts/perf/soak_warlock.gd > "$LOG" 2>&1
  WINEPREFIX="$REPO/scratch/wine" wineserver -k
else
env D1DE_DEV_WARP=1 D1DE_SAVE_DIR="$WORK" D1DE_CONFIG_DIR="$WORK" D1_ASSETS_DIR="$REPO/assets" \
  LD_LIBRARY_PATH="$REPO/DevilutionX/build/3rdParty/bzip2:$REPO/godot_d1_3d/bin" timeout -k 5 280 \
  "$REPO/scripts/lib/offscreen_run.sh" "${SOAK_RES:-1920x1080}" "$GODOT_BIN" --display-driver wayland --path "$REPO/godot_d1_3d" --gpu-index 0 \
  --rendering-method "${SOAK_RENDERER:-forward_plus}" --script res://scripts/perf/soak_warlock.gd > "$LOG" 2>&1
fi
grep -E '^\[SOAK\]|SCRIPT ERROR|SHADER ERROR|Parse Error|SIGSEGV|signal 11|malloc|corrupted|ABORTED' "$LOG" | head -60
grep -q '^\[SOAK\] done, 0 failed' "$LOG" && ! grep -qE 'SCRIPT ERROR|SHADER ERROR|SIGSEGV|signal 11|corrupted' "$LOG"
