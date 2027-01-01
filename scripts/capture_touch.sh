#!/usr/bin/env bash
# Pictures of the touch HUD at four screen shapes, on copies of test heroes, off the desktop.
#   SHEETS=bag,hero,... ./scripts/capture_touch.sh ...   the full screens instead of the fight, in Town
#   SHEETS=death TOWN=0 ...                              nobody dies in Town
#   MENU=main,options,files,heroes,delete,new,keyboard ...   the menus before the game
#   GAME_LANGUAGE=de ...                                 in another language than the player's own
#   ./scripts/capture_touch.sh [out folder] [phone|small|wide|tablet ...]
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
OUT="${1:-scratch/definitive_look/touch}"; shift || true
SHAPES=("$@"); [ ${#SHAPES[@]} -gt 0 ] || SHAPES=(phone small wide tablet)
declare -A SIZE=([phone]=2772x1280 [small]=1280x720 [wide]=2520x1080 [tablet]=2048x1536)
declare -A INCHES=([phone]=6.83 [small]=5.0 [wide]=6.8 [tablet]=11.0)
SAVES="$HOME/.local/share/diasurgical/devilution"
mkdir -p "$OUT"

shoot() { # shape, slot, town, tag
  local work; work="$(mktemp -d "${TMPDIR:-/tmp}/d1de_touch.XXXXXX")"
  cp -p "$SAVES/single_$2.hsv" "$SAVES/diablo.ini" "$work/"
  [ -z "${GAME_LANGUAGE:-}" ] || sed -i "s/^Code=.*/Code=$GAME_LANGUAGE/" "$work/diablo.ini"
  if [ -n "${MENU:-}" ]; then # each hero also has his own save from before the app was left (the mark: no stash)
    cp -p "$SAVES"/single_5[2-6].hsv "$work/"; mkdir "$work/before_leave"; cp -p "$work"/single_*.hsv "$work/before_leave/"
    for f in "$work"/before_leave/*.hsv; do printf 14695981039346656037 > "$f.mark"; done
  fi
  D1DE_TOUCH=1 D1DE_TOUCH_INCHES="${INCHES[$1]}" D1DE_DEV_WARP=1 D1DE_SAVE_DIR="$work" D1DE_CONFIG_DIR="$work" D1_ASSETS_DIR="$PWD/assets" \
  TOUCH_SLOT="$2" TOUCH_TOWN="$3" TOUCH_SHEETS="${SHEETS:-}" TOUCH_MENU="${MENU:-}" TOUCH_OUT="$PWD/$OUT/$1$4" LD_LIBRARY_PATH="$PWD/DevilutionX/build/3rdParty/bzip2:$PWD/godot_d1_3d/bin" \
    timeout 60 ./scripts/lib/offscreen_run.sh "${SIZE[$1]}" tools/godot4/godot4 --display-driver wayland --path godot_d1_3d \
    --rendering-method "${RENDERER:-mobile}" --resolution "${SIZE[$1]}" --script res://scripts/perf/capture_touch.gd > "$OUT/$1$4.log" 2>&1 || echo "[capture_touch] $1$4 failed, see $OUT/$1$4.log"
  rm -rf "$work"
  grep -E "SCRIPT ERROR|Parse Error|Display driver .* failed" "$OUT/$1$4.log" || true
}

for shape in "${SHAPES[@]}"; do
  if [ -n "${MENU:-}" ]; then shoot "$shape" "${SLOT:-51}" 0 "_menu" & continue; fi
  if [ -n "${SHEETS:-}" ]; then shoot "$shape" "${SLOT:-51}" "${TOWN:-1}" "_sheet" & continue; fi
  shoot "$shape" "${SLOT:-51}" 0 "" &
  if [ "$shape" = phone ]; then shoot phone 50 1 "" & fi
  wait
done
wait
