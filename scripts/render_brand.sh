#!/usr/bin/env bash
# GDiablo's own emblem (a horn, a wing, a gold GD in a ring), traced from shapes made for this project (tools/brand/, tools/hud/), and
# the app's icon made of it: assets/icons/app_icon*.png. About three minutes on the CPU; the video card is not used.
#   ./scripts/render_brand.sh
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$REPO/scripts/lib/venv.sh"
require_venv
WORK="$REPO/scratch/brand"
mkdir -p "$WORK"
cd "$REPO"
g++ -O3 -march=native -ffast-math -fopenmp -std=c++20 -o "$WORK/emblem" tools/brand/emblem.cpp
"$PY" -W ignore tools/brand/letters.py G "$WORK/g.sdf" 106 900
"$PY" -W ignore tools/brand/letters.py D "$WORK/d.sdf" 106 900
"$PY" -W ignore tools/brand/letters.py GDIABLO "$WORK/title.sdf" 60 800 3
export OMP_NUM_THREADS="${OMP_NUM_THREADS:-$(( $(nproc) > 2 ? $(nproc) - 2 : 1 ))}"
nice -n 15 "$WORK/emblem" all all "$WORK/emblem.raw" 2.4 64 "$WORK"
"$PY" -W ignore tools/brand/icons.py "$WORK/emblem.raw" "$REPO/assets/icons"
