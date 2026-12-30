#!/usr/bin/env bash
# Builds the host tests of the SDL-free core (plan item 87) into scratch/host_tests/:
#
#   ./scripts/build_host_tests.sh && scratch/host_tests/host_tests [name filter]
#   scratch/host_tests/smk_hash <file.smk>              # per-frame and audio hashes of one Smacker video
#   scratch/host_tests/extract_mpq_file <mpq> <name> <out>
#
#   ./scripts/build_host_tests.sh --windows          # those that need no SDL, for Windows, and runs them under Wine
#
# SDL is only the reference the host:: code is compared against (differential tests); the game has none. Those tests
# are built when the headers are in scratch/sdl_reference/{SDL2,SDL_image} (SDL's include/, and SDL_image 2.0.5's IMG.c,
# IMG_png.c, SDL_image.h and miniz.h) and the system has libSDL2-2.0.so.0; otherwise they are left out, with a note.
# Needs the core's build tree (./build_gdextension.sh) for libpng, libmpq and bzip2, and OpenSSL's libcrypto for SHA-256.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# The same tests as a Windows program (plan item 22). Its folder has accents, as a player's user name can.
if [ "${1:-}" = "--windows" ]; then
  CORE="$REPO/DevilutionX/Source"
  WIN="$REPO/scratch/host_tests_windows/Árpád"
  FMT="$REPO/DevilutionX/build/_deps/libfmt-src/include"
  [ -d "$FMT" ] || { echo "ERROR: $FMT missing; run ./build_gdextension.sh first" >&2; exit 2; }
  mkdir -p "$WIN"
  srcs=("$REPO/tools/host_tests/main.cpp" "$CORE/utils/file_util.cpp" "$CORE/utils/str_cat.cpp")
  for f in environment files thread time frame_beat pact_rules diablo_end_rules checkpoint_place; do srcs+=("$REPO/tools/host_tests/test_$f.cpp"); done
  for f in environment log paths stream thread time; do srcs+=("$CORE/host/$f.cpp"); done
  srcs+=("$CORE/pact/pact_rules.cpp" "$CORE/diablo_end_rules.cpp" "$CORE/autosave_rules.cpp" "$CORE/checkpoint_place.cpp")
  x86_64-w64-mingw32-g++-posix -std=c++20 -O1 -g -Wall -Wno-deprecated-declarations -static -DFMT_HEADER_ONLY -isystem "$FMT" -I "$CORE" \
    -isystem "$REPO/DevilutionX/3rdParty/tl" -I "$REPO/tools/host_tests" -o "$WIN/host_tests.exe" "${srcs[@]}" -lshlwapi
  cd "$WIN"
  WINEPREFIX="$REPO/scratch/wine" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=" exec wine host_tests.exe "${2:-}"
fi
BUILD="$REPO/DevilutionX/build"
OUT="$REPO/scratch/host_tests"
. "$REPO/scripts/lib/core_libs.sh"

SDL_INC="$REPO/scratch/sdl_reference/SDL2"
SDL_IMG="$REPO/scratch/sdl_reference/SDL_image"
SDL_LIB=""
for dir in /usr/lib/x86_64-linux-gnu /usr/lib64 /usr/lib; do
  [ -e "$dir/libSDL2-2.0.so.0" ] && { SDL_LIB="$dir/libSDL2-2.0.so.0"; break; }
done
SMK="$REPO/DevilutionX/3rdParty/libsmackerdec"
FMT_FLAGS=(-DFMT_HEADER_ONLY -isystem "$BUILD/_deps/libfmt-src/include")
PNG_FLAGS=(-I "$BUILD/_deps/libpng-src" -I "$BUILD/_deps/libpng-build")
for p in "$SMK/include" "$BUILD/3rdParty/libmpq/liblibmpq.a" "$DVL_BZIP2_LIB" "$DVL_PNG_LIB"; do
  [ -e "$p" ] || { echo "ERROR: $p missing; run ./build_gdextension.sh first" >&2; exit 2; }
done
CXX="${CXX:-g++}"
FLAGS=(-std=c++20 -O1 -g -Wall)
mkdir -p "$OUT"

shopt -s nullglob
CORE="$REPO/DevilutionX/Source"
HOST_SRCS=("$CORE"/host/*.cpp "$CORE/controls/devices/game_controller.cpp" "$CORE/DiabloUI/text_input.cpp" "$CORE/engine/light_maps.cpp" "$CORE/engine/message_queue.cpp" "$CORE/autosave_rules.cpp" "$CORE/checkpoint_place.cpp" "$CORE/diablo_end_rules.cpp" "$CORE/pact/pact_rules.cpp" "$CORE/pact/recolour.cpp" "$CORE/utils/file_util.cpp" "$CORE/utils/str_cat.cpp" "$CORE/utils/utf8.cpp")
SMK_OBJS=()
for src in "$SMK"/src/*.cpp; do
  obj="$OUT/smk_$(basename "$src" .cpp).o"
  "$CXX" "${FLAGS[@]}" -w -I "$SMK/include" -I "$REPO/DevilutionX/Source" -c "$src" -o "$obj"
  SMK_OBJS+=("$obj")
done
rm -f "$OUT/libsmackerdec.a"
ar rcs "$OUT/libsmackerdec.a" "${SMK_OBJS[@]}"
"$CXX" "${FLAGS[@]}" -w -I "$SMK/include" -I "$REPO/DevilutionX/Source" -o "$OUT/smk_hash" \
  "$REPO/tools/host_tests/smk_hash.cpp" "$REPO/DevilutionX/Source/host/stream.cpp" "$OUT/libsmackerdec.a" -lcrypto

TESTS=()
SDL_ARGS=()
if [ -f "$SDL_INC/SDL.h" ] && [ -n "$SDL_LIB" ]; then
  TESTS=("$REPO"/tools/host_tests/test_*.cpp)
  SDL_ARGS=(-I "$SDL_INC" "$SDL_LIB")
  if [ -f "$SDL_IMG/IMG_png.c" ] && [ -f "$SDL_IMG/IMG.c" ]; then
    for src in "$SDL_IMG/IMG_png.c" "$SDL_IMG/IMG.c"; do
      "${CC:-gcc}" -O1 -g -w -DLOAD_PNG -DSDL_IMAGE_USE_COMMON_BACKEND -I "$SDL_IMG" -I "$SDL_INC" "${PNG_FLAGS[@]}" \
        -c "$src" -o "$OUT/$(basename "$src" .c).o"
    done
    SDL_ARGS=(-DD1DE_HAVE_SDL_IMAGE "$OUT/IMG_png.o" "$OUT/IMG.o" "${SDL_ARGS[@]}")
  fi
else
  for src in "$REPO"/tools/host_tests/test_*.cpp; do
    grep -q '<SDL' "$src" || TESTS+=("$src")
  done
  echo "NOTE: no SDL reference (scratch/sdl_reference, libSDL2-2.0.so.0): the tests that compare with SDL are left out"
fi
"$CXX" "${FLAGS[@]}" -I "$REPO/DevilutionX/Source" "${PNG_FLAGS[@]}" -isystem "$SMK/include" \
  -isystem "$REPO/DevilutionX/3rdParty/tl" -isystem "$REPO/DevilutionX/3rdParty/hoehrmann_utf8" \
  "${FMT_FLAGS[@]}" -I "$REPO/tools/host_tests" \
  -o "$OUT/host_tests" "$REPO"/tools/host_tests/main.cpp "${TESTS[@]}" "${HOST_SRCS[@]}" \
  "$OUT/libsmackerdec.a" "${SDL_ARGS[@]}" "$DVL_PNG_LIB" -lcrypto -lpthread -lz -lm

"$CXX" -std=c++17 -O2 -o "$OUT/extract_mpq_file" "$REPO/tools/extract_mpq_file.cpp" -I "$BUILD/_deps/libmpq-src" \
  "$BUILD/3rdParty/libmpq/liblibmpq.a" "$DVL_BZIP2_LIB" -Wl,-rpath,"$(dirname "$DVL_BZIP2_LIB")" -lz -lm
