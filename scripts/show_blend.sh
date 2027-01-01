#!/usr/bin/env bash
set -euo pipefail

# Shows a Blender model (tools/blender/models/<name>.py or .blend) as the game draws it: exported, packed with its levels of detail, lit by the
# object shader, in the game's projection, from four sides. Nothing goes into assets/. Renders on the processor.
#   ./scripts/show_blend.sh anvil                        # scratch/blender/anvil.png, and the scene as scratch/blender/anvil.blend
#   ./scripts/show_blend.sh anvil --tris 800 --k 6 --turns 0,45

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$REPO/scripts/lib/venv.sh"
require_venv
export GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
[ -x "$GODOT_BIN" ] || { echo "no Godot binary at $GODOT_BIN (set GODOT_BIN)" >&2; exit 2; }
exec "$PY" "$REPO/tools/figures/show_blend.py" "$@"
