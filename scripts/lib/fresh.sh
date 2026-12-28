#!/usr/bin/env bash
# Is what was built still newer than its sources? (plan item 139: after a merge the game started with an old library and an old
# list of classes, and printed script errors without end.) Sourced by run_d1_godot3d.sh and check_all.sh.
#   scripts/lib/fresh.sh --self-test

# The library is older than a source it is made of. A merge gives every file it changes the time of the merge.
engine_is_old() {   # <repo> <library>
  [ -f "$2" ] || return 0
  [ -n "$(find "$1/DevilutionX/Source" "$1/DevilutionX/CMake" "$1/DevilutionX/CMakeLists.txt" "$1/godot_d1_extension/src" \
      "$1/godot_d1_extension/CMakeLists.txt" -type f \( -name '*.cpp' -o -name '*.hpp' -o -name '*.c' -o -name '*.h' -o -name '*.inc' \
      -o -name '*.cmake' -o -name 'CMakeLists.txt' \) -newer "$2" -print -quit 2>/dev/null)" ]
}

# Godot reads the scripts' class names from a list that only an import refreshes, never the running game.
classes_are_old() {   # <repo>
  local list="$1/godot_d1_3d/.godot/global_script_class_cache.cfg"
  [ -f "$list" ] || return 0
  [ -n "$(find "$1/godot_d1_3d" -path '*/.godot' -prune -o -type f \( -name '*.gd' -o -name '*.gdextension' -o -name 'project.godot' \) -newer "$list" -print -quit)" ]
}

refresh_classes() {   # <repo> <godot> <log>
  "$2" --headless --path "$1/godot_d1_3d" --import >"$3" 2>&1 || return 1
  touch "$1/godot_d1_3d/.godot/global_script_class_cache.cfg"   # an import that finds the same classes leaves the file alone
}

if [ "${BASH_SOURCE[0]}" = "$0" ] && [ "${1:-}" = "--self-test" ]; then
  t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
  mkdir -p "$t"/DevilutionX/{Source/engine,CMake} "$t/godot_d1_extension/src" "$t/godot_d1_3d/.godot" "$t/godot_d1_3d/scripts"
  bad=0
  want() { local rc=0; "${@:3}" || rc=1; [ "$rc" = "$1" ] || { echo "FAIL: $2"; bad=1; }; }   # want 0 = old, 1 = fresh
  at() { touch -d "2026-01-01 00:00:$1" "$2"; }
  lib="$t/lib.so"; list="$t/godot_d1_3d/.godot/global_script_class_cache.cfg"
  for f in DevilutionX/Source/engine/a.cpp DevilutionX/CMakeLists.txt godot_d1_extension/src/b.h godot_d1_extension/CMakeLists.txt godot_d1_3d/scripts/a.gd; do at 10 "$t/$f"; done
  want 0 "no library: build it" engine_is_old "$t" "$lib"
  want 0 "no list: make it" classes_are_old "$t"
  at 20 "$lib"; at 20 "$list"
  want 1 "a library newer than its sources is fresh" engine_is_old "$t" "$lib"
  want 1 "a list newer than the scripts is fresh" classes_are_old "$t"
  at 30 "$t/DevilutionX/Source/notes.md"; at 30 "$t/godot_d1_3d/.godot/x.gd"
  want 1 "a text file builds nothing" engine_is_old "$t" "$lib"
  want 1 "Godot's own folder is no source" classes_are_old "$t"
  at 30 "$t/DevilutionX/Source/engine/a.cpp"; at 30 "$t/godot_d1_3d/scripts/a.gd"
  want 0 "a core source changed" engine_is_old "$t" "$lib"
  want 0 "a script changed" classes_are_old "$t"
  at 40 "$lib"; at 50 "$t/godot_d1_extension/src/b.h"
  want 0 "a bridge header changed" engine_is_old "$t" "$lib"
  [ "$bad" = 0 ] && echo "fresh.sh self-test: PASS"
  exit "$bad"
fi
