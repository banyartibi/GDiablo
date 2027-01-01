#!/usr/bin/env bash
set -euo pipefail

# Sculpts the Definitive figures and level objects (tools/figures/*.py, this project's own art) and packs them into
# assets/figures/*.res and assets/objects/*.res.
# Processor only; about a minute for all of them. Needs numpy and scipy in the venv (requirements.txt).
#   ./scripts/bake_figures.sh                 # every figure
#   ./scripts/bake_figures.sh butcher hero_*  # some: a name, a prefix with *, or a module (monsters_caves, objects_stone)

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$REPO/scripts/lib/venv.sh"
require_venv
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }
export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
nice "$PY" "$REPO/tools/figures/bake.py" "$@" | tee "$LOG"
mapfile -t IDS < <(sed -n 's/^names: //p' "$LOG" | tr ' ' '\n')
mkdir -p "$REPO/assets/figures" "$REPO/assets/objects"
nice timeout 600 "$GODOT_BIN" --headless --path "$REPO/godot_d1_3d" -s res://scripts/tools/pack_figures.gd -- "${IDS[@]}" | grep -v "^Godot\|^$"
# how far they reach now: the still picture asks for it (scripts/remake/figures/figure_reach.gd)
nice timeout 120 "$GODOT_BIN" --headless --path "$REPO/godot_d1_3d" -s res://scripts/tools/measure_reach.gd | grep -v "^Godot\|^$"
