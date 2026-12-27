#!/usr/bin/env bash
# Run one headless engine tool (the sprite export) inside Godot. This replaces the standalone
# DevilutionX/build/devilutionx program (plan item 87). No window and no GPU of its own; exits with the engine's
# status (2 = setup error).
#
#   scripts/lib/engine_tool_run.sh [--data-dir <dir>] -- <engine args>
#   scripts/lib/engine_tool_run.sh -- --remaster-monster zombie
#
# --data-dir defaults to D1DE_DATA_DIR, then ~/.local/share/diasurgical/devilution. The exporter's own environment
# (D1DE_REPO_ROOT, D1DE_FORCE_REMASTER) passes through.
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PROJ="$REPO/godot_d1_3d"
DATA_DIR="${D1DE_DATA_DIR:-$HOME/.local/share/diasurgical/devilution}"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"

if [ "${1:-}" = "--data-dir" ]; then
  DATA_DIR="${2:?--data-dir needs a folder}"
  shift 2
fi
[ "${1:-}" = "--" ] && [ "$#" -ge 2 ] || { grep '^#  ' "${BASH_SOURCE[0]}" | sed 's/^# *//' >&2; exit 2; }
shift
[ -x "$GODOT_BIN" ] || { echo "[engine_tool_run] no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }

# Godot changes into the project folder, so a relative path must be resolved here.
DATA_DIR="$(realpath -m "$DATA_DIR")"
[ -n "${D1DE_REPO_ROOT:-}" ] && export D1DE_REPO_ROOT="$(realpath -m "$D1DE_REPO_ROOT")"

# A fresh clone has no extension list yet, and Godot would start without DiabloBridge.
[ -f "$PROJ/.godot/extension_list.cfg" ] || "$GODOT_BIN" --headless --path "$PROJ" --import >/dev/null 2>&1

export LD_LIBRARY_PATH="$REPO/DevilutionX/build/3rdParty/bzip2:$PROJ/bin:${LD_LIBRARY_PATH:-}"
# The core's own assets, as the standalone program read them. A file in the game's assets/
# folder would override the MPQ's (until 2026-12-22 a broken l5s.clx did) and change the export.
export D1_ASSETS_DIR="${D1_ASSETS_DIR:-$REPO/DevilutionX/build/assets}"
exec "$GODOT_BIN" --headless --path "$PROJ" -s res://scripts/tools/engine_tool_run.gd -- --data-dir "$DATA_DIR" "$@"
