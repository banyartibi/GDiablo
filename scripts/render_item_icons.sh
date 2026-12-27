#!/usr/bin/env bash
# The item pictures of the bag and the HUD (assets/icons/items), rendered from the item models (plan item 93).
# Off-screen; on the CPU renderer when Mesa's lavapipe is installed, so the video card stays free (a few minutes).
#   ./scripts/render_item_icons.sh
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$REPO/scripts/lib/venv.sh"
require_venv
GODOT="${GODOT:-$REPO/tools/godot4/godot4}"
OUT="$REPO/scratch/item_icons"
LVP=/usr/share/vulkan/icd.d/lvp_icd.json
rm -rf "$OUT"
mkdir -p "$OUT"
if [ -f "$LVP" ]; then
  export VK_ICD_FILENAMES="$LVP" VK_DRIVER_FILES="$LVP"
fi
nice xvfb-run -a -s "-screen 0 1280x800x24" "$GODOT" --display-driver x11 --rendering-driver vulkan --audio-driver Dummy \
  --path "$REPO/godot_d1_3d" --script res://scripts/tools/render_item_icons.gd -- --out="$OUT"
"$PY" "$REPO/tools/item_icons.py" "$OUT"
