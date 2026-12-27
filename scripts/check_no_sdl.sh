#!/usr/bin/env bash
# The game library has no SDL (plan item 87): no SDL name in the sources, none linked, none expected at load time.
#   ./scripts/check_no_sdl.sh      # exit 1 = SDL came back
# The library checks are skipped when it is not built (CI has no core build).
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAIL=0

# Names in code; comments may mention SDL.
HITS="$("${PYTHON:-python3}" - "$REPO" <<'PY'
import pathlib, re, sys
repo = pathlib.Path(sys.argv[1])
name = re.compile(r'\b(SDL_\w+|SDLK_\w+|KMOD_\w+|IMG_\w+|Aulib\w*)|#\s*include\s*[<"](SDL|Aulib)')
for top in ("DevilutionX/Source", "godot_d1_extension/src"):
    for path in sorted((repo / top).rglob("*")):
        if path.suffix not in (".cpp", ".h", ".hpp", ".c", ".mm"):
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        # blank out comments, keep the line numbers
        text = re.sub(r'/\*.*?\*/', lambda m: "\n" * m[0].count("\n"), text, flags=re.S)
        for number, line in enumerate(text.split("\n"), 1):
            if name.search(line.split("//")[0]):
                print(f"{path.relative_to(repo)}:{number}: {line.strip()[:120]}")
PY
)" || { echo "check_no_sdl: the source scan failed" >&2; exit 1; }
if [ -n "$HITS" ]; then
  echo "SDL names in the sources:"; echo "$HITS"; FAIL=1
fi

# On Windows std::getenv() does not see what the game sets for the engine (plan item 22): host::Environment() does.
HITS="$(grep -rnE 'getenv\("D1' "$REPO/DevilutionX/Source" "$REPO/godot_d1_extension/src" | sed "s|^$REPO/||")"
if [ -n "$HITS" ]; then
  echo "std::getenv() for a setting of the game (use host::Environment()):"; echo "$HITS"; FAIL=1
fi

FOUND=0
for lib in "$REPO"/godot_d1_3d/bin/libdiablo.linux.*.so; do
  [ -f "$lib" ] || continue
  FOUND=1
  needed="$(ldd "$lib" | grep -i 'sdl')"
  symbols="$(nm -D --undefined-only "$lib" | grep -E ' (SDL_|IMG_)|Aulib')"
  if [ -n "$needed$symbols" ]; then
    echo "SDL in ${lib#"$REPO"/}:"; printf '%s\n' "$needed" "$symbols" | sed '/^$/d' | head -20; FAIL=1
  fi
done
[ "$FOUND" = 1 ] || echo "check_no_sdl: no library built, only the sources were checked"
[ "$FAIL" = 0 ] && echo "check_no_sdl: OK"
exit "$FAIL"
