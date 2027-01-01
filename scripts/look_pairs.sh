#!/usr/bin/env bash
set -uo pipefail

# The same places in the Legacy and the Definitive look, and their colours side by side (plan item 92).
#
#   ./scripts/look_pairs.sh before                      # Town, its village and one level of each of the six themes
#   ./scripts/look_pairs.sh light1 cathedral,hell       # only these
#   LOOK_FROM=before ./scripts/look_pairs.sh light1     # only Definitive is shot; Legacy comes from the run "before"
#
# Output: scratch/definitive_look/<tag>/ with the pictures, colors.txt and the capture's log; a tag is used once. Local only:
# the Legacy pictures are the game's art (Rule #12). The run plays a copy of the saves.

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TAG="${1:?usage: look_pairs.sh <tag> [place,place...]}"
OUT="$REPO/scratch/definitive_look/$TAG"
export LOOK_PLACES="${2:-}"
if compgen -G "$OUT/*.png" >/dev/null; then
  echo "[look_pairs] $OUT has pictures already: take another tag" >&2
  exit 2
fi
mkdir -p "$OUT"
if [ -n "${LOOK_FROM:-}" ]; then
  export LOOK_ONLY_DEFINITIVE=1
fi
# The run plays a copy of the saves, so it can go beside another run and never touches the player's folder.
PLAYER_DIR="${SAVE_DIR:-$HOME/.local/share/diasurgical/devilution}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/d1de_look_saves.XXXXXX")" || exit 2
trap 'rm -rf -- "${WORK:?}"' EXIT
cp -p "$PLAYER_DIR"/*.hsv "$PLAYER_DIR/diablo.ini" "$WORK"/ || exit 2
export SAVE_DIR="$WORK" D1DE_SAVE_DIR="$WORK" D1DE_CONFIG_DIR="$WORK"
# A second working copy has no engine build of its own: take the first one's.
if [ ! -d "$REPO/DevilutionX/build" ]; then
  export D1DE_MAIN_REPO="${D1DE_MAIN_REPO:-$(dirname "$(git -C "$REPO" rev-parse --path-format=absolute --git-common-dir)")}"
fi
CAPTURE_SCRIPT=res://scripts/remake/capture_look_pairs.gd CAPTURE_OUT_DIR="$OUT" CAPTURE_TIMEOUT="${CAPTURE_TIMEOUT:-900}" \
  REMAKE_TIME_OF_DAY="${REMAKE_TIME_OF_DAY:-noon}" "$REPO/scripts/capture_remake_cathedral.sh" || exit $?
if [ -n "${LOOK_FROM:-}" ]; then
  for f in "$OUT"/*.json; do
    p="$(basename "$f" .json)"
    cp "$REPO/scratch/definitive_look/$LOOK_FROM/${p}_legacy.png" "$OUT/" || exit 1
  done
fi
"$REPO/.venv/bin/python" "$REPO/tools/look_colors.py" "$OUT" | tee "$OUT/colors.txt"
