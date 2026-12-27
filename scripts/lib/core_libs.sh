# Libraries of the DevilutionX core build, for scripts that link small tools against its objects.
# Source it after setting REPO (the repo root); it sets:
#   DVL_BUILD       DevilutionX/build
#   DVL_POSTFIX     "d" for a Debug core (libpng16d.a, libfmtd.a), "" otherwise
#   DVL_PNG_LIB     DVL_FMT_LIB     the core's static libpng / libfmt for that build type
#   DVL_BZIP2_LIB   the core's bzip2, .a or .so as its DEVILUTIONX_STATIC_BZIP2 says
# The plain-named libpng16.a / libfmt.a in an older build tree are leftovers of a
# 2026-09 Release configuration: never link them (godot_d1_extension/CMakeLists.txt does the same).

DVL_BUILD="$REPO/DevilutionX/build"
DVL_POSTFIX=""
if grep -q '^CMAKE_BUILD_TYPE:STRING=Debug$' "$DVL_BUILD/CMakeCache.txt" 2>/dev/null; then
  DVL_POSTFIX="d"
fi
DVL_PNG_LIB="$DVL_BUILD/_deps/libpng-build/libpng16${DVL_POSTFIX}.a"
DVL_FMT_LIB="$DVL_BUILD/_deps/libfmt-build/libfmt${DVL_POSTFIX}.a"
DVL_BZIP2_LIB="$DVL_BUILD/3rdParty/bzip2/libBZip2.so"
if grep -q '^DEVILUTIONX_STATIC_BZIP2:BOOL=ON$' "$DVL_BUILD/CMakeCache.txt" 2>/dev/null; then
  DVL_BZIP2_LIB="$DVL_BUILD/3rdParty/bzip2/libBZip2.a"
fi
