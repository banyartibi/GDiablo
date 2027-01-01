#!/usr/bin/env bash
set -euo pipefail

# Renders the baked Definitive figures off-screen on the processor (xvfb + llvmpipe, no video card) for tools/figures/compare.py.
# Arguments go to scripts/tools/show_figures.gd (--list=, --out=, --k=).

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
ICD=/usr/share/vulkan/icd.d/lvp_icd.json
HOMEDIR="$(mktemp -d)"
trap 'rm -rf "$HOMEDIR"' EXIT
export XDG_DATA_HOME="$HOMEDIR" XDG_CONFIG_HOME="$HOMEDIR" XDG_CACHE_HOME="$HOMEDIR" VK_ICD_FILENAMES=$ICD VK_DRIVER_FILES=$ICD
nice timeout 540 xvfb-run -a -s "-screen 0 1280x800x24" "$GODOT_BIN" --display-driver x11 --rendering-driver vulkan --audio-driver Dummy \
  --path "$REPO/godot_d1_3d" --script res://scripts/tools/show_figures.gd -- "$@"
