#!/usr/bin/env bash
# The pictures of the PC's stone HUD (plan item 145), traced from shapes made for this project (tools/hud/), and the table of
# where everything stands on them (scripts/ui/stone_places.gd). A few minutes on the CPU; the video card is not used.
#   ./scripts/render_hud_art.sh [part ...]      bar medal frame plaque fist window slab; all of them without a word
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$REPO/scripts/lib/venv.sh"
require_venv
WORK="$REPO/scratch/hud_art"
OUT="$REPO/assets/hud/stone"
[ $# -gt 0 ] || rm -rf "$WORK"
mkdir -p "$WORK" "$OUT"
g++ -O3 -march=native -ffast-math -fopenmp -std=c++20 -o "$WORK/hud" "$REPO/tools/hud/hud.cpp"
"$WORK/hud" places > "$REPO/godot_d1_3d/scripts/ui/stone_places.gd"
export OMP_NUM_THREADS="${OMP_NUM_THREADS:-$(( $(nproc) > 2 ? $(nproc) - 2 : 1 ))}"
PARTS=("$@")
[ ${#PARTS[@]} -gt 0 ] || PARTS=(frame plaque medal fist window slab bar)
for part in "${PARTS[@]}"; do
  case "$part" in
    bar) nice -n 15 "$WORK/hud" bar "$WORK/bar.raw" 2 128; nice -n 15 "$WORK/hud" hood "$WORK/hood.raw" 2 16; nice -n 15 "$WORK/hud" wings "$WORK/wings.raw" 2 16 ;;  # once more alone: the light of the wings lies behind the hood
    slab) nice -n 15 "$WORK/hud" slab "$WORK/slab.raw" 1 48 ;;            # quiet stone: its own size is enough
    *) nice -n 15 "$WORK/hud" "$part" "$WORK/$part.raw" 2 128 ;;
  esac
done
"$PY" -W ignore "$REPO/tools/hud/pictures.py" "$WORK" "$OUT"
