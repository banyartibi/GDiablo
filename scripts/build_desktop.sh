#!/usr/bin/env bash
set -euo pipefail

# The packages for the PC (plan item 22), checked: build/<version>/DiabloDefinitiveEdition-<version>-windows.zip and
# -linux.tar.gz. Each is one folder: unpack it, start the program. The version is the one in the file VERSION.
#
#   ./scripts/build_desktop.sh windows|linux
#   DEBUG_FOLDER=scratch/x ./scripts/build_desktop.sh windows   # no package: a debug export in that folder, with the test
#                                                               # suites and the dev actions inside, for runs under Wine
#
# The engine's library is brought up to date first (build_gdextension.sh --windows or --linux). A package never contains
# game data: tools/check_desktop.py refuses anything that is not this project's own (Rule #12).

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYSTEM="${1:-}"
case "$SYSTEM" in
  windows) PRESET="Windows"; PROGRAM="DiabloDefinitiveEdition.exe" ;;
  linux)   PRESET="Linux";   PROGRAM="DiabloDefinitiveEdition.x86_64" ;;
  *) echo "usage: build_desktop.sh windows|linux" >&2; exit 2 ;;
esac
PROJ="$REPO/godot_d1_3d"
GODOT_BIN="${GODOT_BIN:-$REPO/tools/godot4/godot4}"
LOGS="$REPO/scratch/desktop"
mkdir -p "$LOGS"
VERSION="$(python3 "$REPO/tools/version.py" for-build)" || exit 1
KIND="--$SYSTEM" EXPORT="--export-release"
[ -z "${DEBUG_FOLDER:-}" ] || { KIND="--windows-debug"; EXPORT="--export-debug"; PRESET="$PRESET test"; }

"$REPO/build_gdextension.sh" "$KIND" > "$LOGS/engine-$SYSTEM.log" 2>&1 || {
  echo "[build_desktop] the engine could not be built; the end of $LOGS/engine-$SYSTEM.log:" >&2
  tail -15 "$LOGS/engine-$SYSTEM.log" >&2
  exit 1
}
python3 "$REPO/tools/pack_core_assets.py" "$PROJ/core_assets.zip"

NAME="DiabloDefinitiveEdition-$VERSION"
if [ -n "${DEBUG_FOLDER:-}" ]; then
  FOLDER="$(realpath -m "$DEBUG_FOLDER")"
else
  STAGE="$(mktemp -d "$LOGS/stage.XXXXXX")"
  trap 'rm -rf "$STAGE"' EXIT
  FOLDER="$STAGE/$NAME"
fi
mkdir -p "$FOLDER"
"$GODOT_BIN" --headless --path "$PROJ" "$EXPORT" "$PRESET" "$FOLDER/$PROGRAM" > "$LOGS/export-$SYSTEM.log" 2>&1 || true
[ -s "$FOLDER/$PROGRAM" ] && [ -s "$FOLDER/DiabloDefinitiveEdition.pck" ] || {
  echo "[build_desktop] Godot made no program; the end of $LOGS/export-$SYSTEM.log:" >&2
  grep -iE "error" "$LOGS/export-$SYSTEM.log" | tail -15 >&2
  exit 1
}
[ -z "${DEBUG_FOLDER:-}" ] || { echo "[build_desktop] $FOLDER/$PROGRAM"; exit 0; }

echo "$VERSION, $(git -C "$REPO" rev-parse --short HEAD), $(date +%Y-%m-%d)" > "$FOLDER/version.txt"
PACKAGES="$REPO/build/$VERSION"
mkdir -p "$PACKAGES"
if [ "$SYSTEM" = windows ]; then
  sed 's/$/\r/' "$REPO/docs/package/README.txt" > "$FOLDER/README.txt"
  sed 's/$/\r/' "$REPO/assets/LICENSES.txt" > "$FOLDER/LICENSES.txt"
  PACKAGE="$PACKAGES/$NAME-windows.zip"
  rm -f "$PACKAGE"
  (cd "$STAGE" && python3 -m zipfile -c "$PACKAGE" "$NAME")
else
  cp "$REPO/docs/package/README.txt" "$FOLDER/README.txt"
  cp "$REPO/assets/LICENSES.txt" "$FOLDER/LICENSES.txt"
  chmod 755 "$FOLDER/$PROGRAM"
  PACKAGE="$PACKAGES/$NAME-linux.tar.gz"
  tar -C "$STAGE" --owner=0 --group=0 --numeric-owner -czf "$PACKAGE" "$NAME"
fi
python3 "$REPO/tools/check_desktop.py" "$PACKAGE" || { mv "$PACKAGE" "$PACKAGE.refused"; exit 1; }
echo "[build_desktop] $PACKAGE"
