#!/bin/bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ./build_gdextension.sh            -> template_debug  (dev run path)
# ./build_gdextension.sh --release  -> template_release (from the development core; captures and measurements)
# ./build_gdextension.sh --all      -> both
# ./build_gdextension.sh --linux    -> template_release for the Linux package: its own core, needs no library of this project
# ./build_gdextension.sh --windows  -> template_release for the Windows package (plan item 22); needs a PC build,
#                                      g++-mingw-w64-x86-64 and libz-mingw-w64-dev
# ./build_gdextension.sh --windows-debug -> template_debug for Windows, with the dev actions the suites use
# ./build_gdextension.sh --android  -> template_release for arm64 phones (plan item 88); needs a PC build and the NDK
TEMPLATE="template_debug"
BUILD_SUBDIR="build"
case "${1:-}" in
  --release) TEMPLATE="template_release"; BUILD_SUBDIR="build_release" ;;
  --all)     TEMPLATE="both" ;;
  --android|--linux|--windows|--windows-debug) TEMPLATE="${1#--}" ;;
  "")        ;;
  *) echo "Unknown option: $1 (use --release, --all, --linux, --windows, --windows-debug or --android)" >&2; exit 1 ;;
esac

# GODOT_CPP_DIR / GODOTCPP_API pick the godot-cpp tree and the engine API to bind against.
# Default since 2026-12-13: Godot 4.8 (the godot-cpp-4.8 checkout, API 4.8). The 4.7.2 backup build runs:
#   GODOT_CPP_DIR=$PWD/godot-cpp GODOTCPP_API=4.7 ./build_gdextension.sh
CPP_DIR="${GODOT_CPP_DIR:-$DIR/godot-cpp-4.8}"
CPP_API="${GODOTCPP_API:-4.8}"
# Without the checkout cmake only says "Specify --help for usage" after the core has compiled (2026-12-21, main
# checkout: godot-cpp-4.8 existed only in a worktree). Stop before any work instead.
if [ ! -f "$CPP_DIR/CMakeLists.txt" ]; then
  echo "godot-cpp checkout not found: $CPP_DIR" >&2
  echo "Put a godot-cpp checkout matching Godot $CPP_API there (gdextension/ synced to $CPP_API-stable; it is" >&2
  echo "gitignored), e.g. copy another clone's godot-cpp-$CPP_API, or pass GODOT_CPP_DIR=<path>." >&2
  exit 1
fi

build_one() { # $1=template $2=build subdir
  local tpl="$1" sub="$2"
  # build.ninja and not CMakeCache.txt: a configure that broke off (no network) leaves the cache behind.
  if [ ! -f "$DIR/DevilutionX/build/build.ninja" ]; then
    echo "=== 0/2 Configuring the DevilutionX core (first time only; downloads its libraries) ==="
    # Static libpng and fmt from source: the extension links the ones under build/_deps.
    cmake -B "$DIR/DevilutionX/build" -S "$DIR/DevilutionX" -G Ninja \
      -DCMAKE_BUILD_TYPE=Debug -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DNONET=ON -DNOSOUND=OFF \
      -DASAN=OFF -DUBSAN=OFF -DBUILD_TESTING=OFF -DDISCORD_INTEGRATION=OFF \
      -DDEVILUTIONX_SYSTEM_LIBPNG=OFF -DDEVILUTIONX_STATIC_LIBPNG=ON \
      -DDEVILUTIONX_SYSTEM_LIBFMT=OFF -DDEVILUTIONX_STATIC_LIBFMT=ON \
      -DDEVILUTIONX_SYSTEM_BZIP2=OFF -DDEVILUTIONX_STATIC_BZIP2=OFF -DDEVILUTIONX_SYSTEM_SIMPLEINI=OFF
  fi
  echo "=== 1/2 Recompiling DevilutionX Core ==="
  ninja -C "$DIR/DevilutionX/build"

  local cpp_lib="$CPP_DIR/bin/libgodot-cpp.linux.${tpl}.x86_64.a"
  if [ ! -f "$cpp_lib" ]; then
    echo "=== 0/2 Building godot-cpp ${tpl} static lib (first time only, ~2 min) ==="
    cmake -B "$CPP_DIR/build_${tpl}" -S "$CPP_DIR" -G Ninja \
      -DCMAKE_BUILD_TYPE=Release -DGODOTCPP_TARGET="$tpl" -DGODOTCPP_API_VERSION="$CPP_API"
    ninja -C "$CPP_DIR/build_${tpl}"
    cp "$CPP_DIR/build_${tpl}/bin/libgodot-cpp.linux.${tpl}.x86_64.a" "$CPP_DIR/bin/"
  fi

  echo "=== 2/2 Building Godot ${CPP_API} GDExtension (DiabloBridge, ${tpl}) ==="
  mkdir -p "$DIR/godot_d1_extension/${sub}"
  cmake -B "$DIR/godot_d1_extension/${sub}" -S "$DIR/godot_d1_extension" -G Ninja -DTEMPLATE="$tpl" -DGODOT_CPP_DIR="$CPP_DIR"
  ninja -C "$DIR/godot_d1_extension/${sub}"

  # Keep a per-engine-version snapshot so run_d1_godot3d.sh can pick the .so that matches
  # the engine binary it launches (…x86_64.godot47 / .godot48).
  cp -f "$DIR/godot_d1_3d/bin/libdiablo.linux.${tpl}.x86_64.so" \
      "$DIR/godot_d1_3d/bin/libdiablo.linux.${tpl}.x86_64.godot${CPP_API//./}"
  # The canonical .so is what every tool that does not go through run_d1_godot3d.sh loads (test suites, soaks,
  # captures) with the default engine (tools/godot4/godot4 = 4.8 since 2026-12-13; 4.7.2 backup: godot4-4.7.2).
  # After a non-default build put the default-version snapshot back under the canonical name (review 2026-12-13).
  local default_snap="$DIR/godot_d1_3d/bin/libdiablo.linux.${tpl}.x86_64.godot48"
  if [ "$CPP_API" != "4.8" ] && [ -f "$default_snap" ]; then
    cp -f "$default_snap" "$DIR/godot_d1_3d/bin/libdiablo.linux.${tpl}.x86_64.so.tmp" && \
      mv -f "$DIR/godot_d1_3d/bin/libdiablo.linux.${tpl}.x86_64.so.tmp" "$DIR/godot_d1_3d/bin/libdiablo.linux.${tpl}.x86_64.so"
    echo "=== ${CPP_API} build kept as …godot${CPP_API//./}; canonical .so restored to the 4.8 build (run_d1_godot3d.sh switches per engine) ==="
  fi

  echo "=== Build Successful: godot_d1_3d/bin/libdiablo.linux.${tpl}.x86_64.so ==="
}

# The core, godot-cpp and the extension for arm64 phones. One release build: a phone has no use for the dev actions.
build_android() {
  local ndk="${ANDROID_NDK:-$HOME/Android/Sdk/ndk/29.0.14206865}"
  local tpl="template_release" name="android.template_release.arm64"
  local core="$DIR/DevilutionX/build_android" ext="$DIR/godot_d1_extension/build_android" deps="$DIR/DevilutionX/build/_deps"
  if [ ! -f "$ndk/build/cmake/android.toolchain.cmake" ]; then
    echo "Android NDK r29 not found: $ndk (set ANDROID_NDK)" >&2
    exit 1
  fi
  if [ ! -d "$deps/libpng-src" ]; then
    echo "No library sources in $deps: run ./build_gdextension.sh for the PC first" >&2
    exit 1
  fi
  # API 24 is the oldest Android that Godot 4.8 runs on.
  local target=(-G Ninja "-DCMAKE_TOOLCHAIN_FILE=$ndk/build/cmake/android.toolchain.cmake"
    -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-24 -DANDROID_STL=c++_static)

  echo "=== 1/3 DevilutionX core (arm64) ==="
  if [ ! -f "$core/build.ninja" ]; then
    local lib sources=()
    for lib in bzip2 libfmt libmpq libpng simpleini; do
      sources+=("-DFETCHCONTENT_SOURCE_DIR_${lib^^}=$deps/$lib-src")
    done
    cmake -B "$core" -S "$DIR/DevilutionX" "${target[@]}" -DCMAKE_BUILD_TYPE=RelWithDebInfo \
      -DCMAKE_POSITION_INDEPENDENT_CODE=ON "${sources[@]}"
  fi
  ninja -C "$core"

  if [ ! -f "$CPP_DIR/bin/libgodot-cpp.$name.a" ]; then
    echo "=== 2/3 godot-cpp (arm64, first time only) ==="
    cmake -B "$CPP_DIR/build_android" -S "$CPP_DIR" "${target[@]}" \
      -DCMAKE_BUILD_TYPE=Release -DGODOTCPP_TARGET="$tpl" -DGODOTCPP_API_VERSION="$CPP_API"
    ninja -C "$CPP_DIR/build_android"
    cp "$CPP_DIR/build_android/bin/libgodot-cpp.$name.a" "$CPP_DIR/bin/"
  fi

  echo "=== 3/3 GDExtension (arm64) ==="
  cmake -B "$ext" -S "$DIR/godot_d1_extension" "${target[@]}" -DCMAKE_BUILD_TYPE=Release \
    -DTEMPLATE="$tpl" -DGODOT_CPP_DIR="$CPP_DIR" -DDVL_BUILD="$core" -DDVL_DEPS="$deps"
  ninja -C "$ext"
  "$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-strip" --strip-unneeded \
    -o "$DIR/godot_d1_3d/bin/libdiablo.$name.so" "$ext/full/libdiablo.$name.so"
  echo "=== Build Successful: godot_d1_3d/bin/libdiablo.$name.so (full: $ext/full) ==="
}

# The core, godot-cpp and the extension for a package of the PC game: everything static, and no path of this machine in it.
build_pc_package() { # $1=linux|windows $2=template
  local system="$1" tpl="$2" suffix="so" type="RelWithDebInfo" folder="$1" strip="strip"
  local deps="$DIR/DevilutionX/build/_deps" target=(-G Ninja)
  if [ ! -d "$deps/libpng-src" ]; then
    echo "No library sources in $deps: run ./build_gdextension.sh first" >&2
    exit 1
  fi
  if [ "$system" = "windows" ]; then
    command -v x86_64-w64-mingw32-g++-posix >/dev/null || { echo "MinGW is missing: apt install g++-mingw-w64-x86-64 libz-mingw-w64-dev" >&2; exit 1; }
    suffix="dll"; strip="x86_64-w64-mingw32-strip"
    target+=("-DCMAKE_TOOLCHAIN_FILE=$DIR/DevilutionX/CMake/platforms/mingw_posix.toolchain.cmake")
  fi
  [ "$tpl" = "template_debug" ] && { type="Debug"; folder="${system}_debug"; }
  local name="$system.$tpl.x86_64"
  local core="$DIR/DevilutionX/build_$folder" ext="$DIR/godot_d1_extension/build_$folder" cpp="$CPP_DIR/build_$folder"
  # What __FILE__ and the like put into the library starts at the project, not at this machine's home folder.
  local flags="-ffile-prefix-map=$DIR/= -ffile-prefix-map=$(readlink -f "$CPP_DIR")/=godot-cpp/ -ffile-prefix-map=$(readlink -f "$deps")/=deps/"

  echo "=== 1/3 DevilutionX core ($system, $type) ==="
  if [ ! -f "$core/build.ninja" ]; then
    local lib sources=()
    for lib in bzip2 libfmt libmpq libpng simpleini; do
      sources+=("-DFETCHCONTENT_SOURCE_DIR_${lib^^}=$deps/$lib-src")
    done
    cmake -B "$core" -S "$DIR/DevilutionX" "${target[@]}" -DCMAKE_BUILD_TYPE="$type" -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
      -DCMAKE_C_FLAGS="$flags" -DCMAKE_CXX_FLAGS="$flags" -DNONET=ON -DNOSOUND=OFF -DASAN=OFF -DUBSAN=OFF \
      -DBUILD_TESTING=OFF -DDISCORD_INTEGRATION=OFF -DDEVILUTIONX_SYSTEM_LIBPNG=OFF -DDEVILUTIONX_STATIC_LIBPNG=ON \
      -DDEVILUTIONX_SYSTEM_LIBFMT=OFF -DDEVILUTIONX_STATIC_LIBFMT=ON -DDEVILUTIONX_SYSTEM_BZIP2=OFF \
      -DDEVILUTIONX_STATIC_BZIP2=ON -DDEVILUTIONX_SYSTEM_ZLIB=ON -DDEVILUTIONX_SYSTEM_SIMPLEINI=OFF "${sources[@]}"
  fi
  ninja -C "$core"

  echo "=== 2/3 godot-cpp ($system, first time only) ==="
  if [ ! -f "$CPP_DIR/bin/libgodot-cpp.package.$name.a" ]; then
    cmake -B "$cpp" -S "$CPP_DIR" "${target[@]}" -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_FLAGS="$flags" \
      -DGODOTCPP_TARGET="$tpl" -DGODOTCPP_API_VERSION="$CPP_API"
    ninja -C "$cpp"
    # for Windows its name has no chip in it: "template_release..a"
    cp "$cpp"/bin/libgodot-cpp."$system.$tpl".*a "$CPP_DIR/bin/libgodot-cpp.package.$name.a"
  fi

  echo "=== 3/3 GDExtension ($system) ==="
  cmake -B "$ext" -S "$DIR/godot_d1_extension" "${target[@]}" -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_FLAGS="$flags" -DPACKAGE=ON \
    -DTEMPLATE="$tpl" -DGODOT_CPP_DIR="$CPP_DIR" -DDVL_BUILD="$core" -DDVL_DEPS="$deps"
  ninja -C "$ext"
  "$strip" --strip-unneeded -o "$DIR/godot_d1_3d/bin/libdiablo.$name.$suffix" "$ext/full/libdiablo.$name.$suffix"
  [ "$system" != "windows" ] || python3 "$DIR/tools/check_dll.py" "$DIR/godot_d1_3d/bin/libdiablo.$name.dll"
  echo "=== Build Successful: godot_d1_3d/bin/libdiablo.$name.$suffix (full: $ext/full) ==="
}

if [ "$TEMPLATE" = "android" ]; then
  build_android
elif [ "$TEMPLATE" = "linux" ] || [ "$TEMPLATE" = "windows" ]; then
  build_pc_package "$TEMPLATE" template_release
elif [ "$TEMPLATE" = "windows-debug" ]; then
  build_pc_package windows template_debug
elif [ "$TEMPLATE" = "both" ]; then
  build_one template_debug build
  build_one template_release build_release
else
  build_one "$TEMPLATE" "$BUILD_SUBDIR"
fi
