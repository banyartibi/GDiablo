# For run_tests.sh and run_tests_windows.sh; $PROJ is the Godot project's folder.
# Does this suite start the engine? A suite can start it in the script it extends.
needs_engine() {
  local f="$1"
  while [ -n "$f" ] && [ -f "$f" ]; do
    grep -qE "init_engine|DiabloBridge|launch_hero_game" "$f" && return 0
    f=$(sed -n 's|^extends "res://\(.*\)"|'"$PROJ"'/\1|p' "$f" | head -1)
  done
  return 1
}
