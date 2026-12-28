#!/bin/bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# D1DE_MAIN_REPO: take Godot, the DevilutionX build, assets/ and the saves (XDG dirs) from another checkout,
# e.g. to run a git worktree (which has none of them) with your normal setup. Default: this checkout.
MAIN="${D1DE_MAIN_REPO:-$DIR}"
# GODOT_BIN overrides the engine binary (e.g. a 4.8 stable build during the upgrade evaluation).
GODOT="${GODOT_BIN:-$MAIN/tools/godot4/godot4}"
GODOT_PROJ="$DIR/godot_d1_3d"
LIBEXT_SO="$DIR/godot_d1_3d/bin/libdiablo.linux.template_debug.x86_64.so"

if [ ! -f "$GODOT" ]; then
    echo "ERROR: Godot 4 binary not found at $GODOT!"
    exit 1
fi
# Banner prints the version the binary actually reports, so it never goes stale on an upgrade.
GODOT_VER="$( "$GODOT" --version 2>/dev/null | head -n1 | grep -oE '^[0-9]+(\.[0-9]+)+' || true )"
echo "====================================================="
printf '    %-49s\n' "Launching Diablo: Definitive Edition:"
printf '    %-49s\n' "Native Godot ${GODOT_VER:-4.x} GDExtension Architecture"
echo "====================================================="

# The .so must be built for the same engine major.minor as the binary that loads it, and the
# manifest references one fixed filename. bin/ therefore keeps one snapshot per engine version
# (…x86_64.godot47 / .godot48, written by build_gdextension.sh); copy the snapshot matching
# this binary over the canonical name. cp+mv (atomic rename) so a game already running on
# another version keeps its own mapped file. GODOT_SO=<path> pins one explicitly.
SO_DIR="$(dirname "$LIBEXT_SO")"
SO_BASE="$(basename "$LIBEXT_SO")"
SO_BASE="${SO_BASE%.so}"
case "$GODOT_VER" in
    4.7*) SO_SNAP="$SO_DIR/$SO_BASE.godot47" ;;
    4.8*) SO_SNAP="$SO_DIR/$SO_BASE.godot48" ;;
    *)    SO_SNAP="" ;;
esac
# After a merge the library may be older than its sources and the class list older than the scripts: refresh them first
# (scripts/lib/fresh.sh). D1DE_NO_REFRESH=1 starts what is there.
. "$DIR/scripts/lib/fresh.sh"
if [ -z "${D1DE_NO_REFRESH:-}" ] && [ -z "${GODOT_SO:-}" ] && [[ "$GODOT_VER" == 4.8* ]] && engine_is_old "$DIR" "$SO_SNAP"; then
    echo "[so] the engine library is older than its sources: building it (a few minutes after a big change)..."
    if ! "$DIR/build_gdextension.sh"; then
        echo "ERROR: the engine could not be built, see above. D1DE_NO_REFRESH=1 $0 starts the old one."
        exit 1
    fi
fi
if [ -n "${GODOT_SO:-}" ]; then
    SO_SNAP="$GODOT_SO"
elif [ -z "$SO_SNAP" ] || [ ! -f "$SO_SNAP" ]; then
    SO_SNAP=""
fi
if [ -n "$SO_SNAP" ]; then
    if ! cmp -s "$SO_SNAP" "$LIBEXT_SO"; then
        cp -f "$SO_SNAP" "$LIBEXT_SO.tmp" && mv -f "$LIBEXT_SO.tmp" "$LIBEXT_SO"
        echo "[so] switched $(basename "$LIBEXT_SO") to the $(basename "$SO_SNAP") build"
    fi
else
    echo "[so] no snapshot for engine ${GODOT_VER:-unknown}; using $(basename "$LIBEXT_SO") as built"
fi

if [ ! -f "$LIBEXT_SO" ]; then
    echo "ERROR: GDExtension library not found at $LIBEXT_SO!"
    echo "       Build it first with: ./build_gdextension.sh"
    exit 1
fi

# 1. Setup isolated Godot environment
export XDG_DATA_HOME="$MAIN/tools/godot4/data"
export XDG_CONFIG_HOME="$MAIN/tools/godot4/config"
export XDG_CACHE_HOME="$MAIN/tools/godot4/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"

# 2. Setup runtime library paths for GDExtension (BZip2)
export LD_LIBRARY_PATH="$MAIN/DevilutionX/build/3rdParty/bzip2:$DIR/godot_d1_3d/bin:$LD_LIBRARY_PATH"
if [ -d "$MAIN/assets" ]; then
    export D1_ASSETS_DIR="$MAIN/assets"
else
    export D1_ASSETS_DIR="$MAIN/DevilutionX/build/assets"
fi

if [ -z "${D1DE_NO_REFRESH:-}" ] && classes_are_old "$DIR"; then
    echo "[godot] scripts changed: refreshing the class list (a few seconds)..."
    mkdir -p "$DIR/scratch/logs"
    refresh_classes "$DIR" "$GODOT" "$DIR/scratch/logs/import.log" || echo "[godot] the import failed, see scratch/logs/import.log"
fi

echo "[1/1] Starting Godot ${GODOT_VER:-4.x} with embedded DevilutionX Core (GDExtension)..."
# Old local asset folders stay out of Godot's import scan (scripts/lib/ensure_asset_gdignore.sh).
bash "$DIR/scripts/lib/ensure_asset_gdignore.sh" "$MAIN"
exec "$GODOT" --path "$GODOT_PROJ" "$@"
