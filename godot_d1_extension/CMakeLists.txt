cmake_minimum_required(VERSION 3.16)
project(diablo_gdextension LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

# Which Godot template this .so is built against. The gdextension manifest maps
# linux.debug.x86_64 -> template_debug and linux.release.x86_64 -> template_release,
# so shipping an export preset needs this configured with -DTEMPLATE=template_release
# (see ./build_gdextension.sh --release). Linking the debug godot-cpp lib into a
# release export is what previously made the release entry point at a debug build.
set(TEMPLATE "template_debug" CACHE STRING "Godot template: template_debug | template_release")
set_property(CACHE TEMPLATE PROPERTY STRINGS "template_debug;template_release")

# godot-cpp checkout to bind against (default: the in-repo tree). A 4.8 test build
# passes -DGODOT_CPP_DIR=<path to the 4.8 godot-cpp checkout> (see build_gdextension.sh).
set(GODOT_CPP_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../godot-cpp" CACHE PATH "godot-cpp checkout to bind against")

# The system and the chip in every file name: linux/x86_64 on the PC, android/arm64 on a phone (plan item 88).
if(ANDROID)
    set(PLATFORM_NAME "android.${TEMPLATE}.arm64")
elseif(WIN32)
    set(PLATFORM_NAME "windows.${TEMPLATE}.x86_64")
else()
    set(PLATFORM_NAME "linux.${TEMPLATE}.x86_64")
endif()

# A library for a package (build_gdextension.sh --linux, --windows): it brings along all that a player's system may lack.
option(PACKAGE "Build for a package" OFF)

set(GODOT_CPP_LIB "${GODOT_CPP_DIR}/bin/libgodot-cpp.${PLATFORM_NAME}.a")
if(PACKAGE)
    set(GODOT_CPP_LIB "${GODOT_CPP_DIR}/bin/libgodot-cpp.package.${PLATFORM_NAME}.a")
endif()
if(NOT EXISTS "${GODOT_CPP_LIB}")
    message(FATAL_ERROR
        "Missing godot-cpp lib for TEMPLATE=${TEMPLATE}: ${GODOT_CPP_LIB}\n"
        "Build it first, e.g.:\n"
        "  cmake -B ../godot-cpp/build_release -S ../godot-cpp -G Ninja -DCMAKE_BUILD_TYPE=Release -DGODOTCPP_TARGET=template_release -DGODOTCPP_API_VERSION=4.7\n"
        "  ninja -C ../godot-cpp/build_release\n"
        "  cp ../godot-cpp/build_release/bin/libgodot-cpp.${PLATFORM_NAME}.a ../godot-cpp/bin/")
endif()

# The core build's own static archives. DevilutionX/build is configured as Debug (CMAKE_BUILD_TYPE in its cache), and
# a Debug core writes libpng and fmt with a "d" postfix (libpng16d.a, libfmtd.a); a Release core writes the plain names.
# Link the names the current core build makes. Fixed plain names picked up leftovers of an older Release configuration
# (2026-12-21: a 2026-09 libpng16.a built with LTO crashed GCC 16's lto1 in the main checkout's link; the remake-m0
# worktree had covered it with libpng16.a -> libpng16d.a symlinks).
set(DVL_BUILD "${CMAKE_CURRENT_SOURCE_DIR}/../DevilutionX/build" CACHE PATH "The core's build folder")
# Where the sources of the core's libraries are. A phone build takes the ones the PC build has fetched.
set(DVL_DEPS "${DVL_BUILD}/_deps" CACHE PATH "The fetched library sources")
set(DVL_POSTFIX "")
if(EXISTS "${DVL_BUILD}/CMakeCache.txt")
    file(STRINGS "${DVL_BUILD}/CMakeCache.txt" DVL_BUILD_TYPE REGEX "^CMAKE_BUILD_TYPE:STRING=")
    if(DVL_BUILD_TYPE MATCHES "=Debug$")
        set(DVL_POSTFIX "d")
    endif()
endif()
set(DVL_PNG_LIB "${DVL_BUILD}/_deps/libpng-build/libpng16${DVL_POSTFIX}.a")
set(DVL_FMT_LIB "${DVL_BUILD}/_deps/libfmt-build/libfmt${DVL_POSTFIX}.a")
# bzip2: the core's own library, static or shared as its DEVILUTIONX_STATIC_BZIP2 says (no debug postfix).
set(DVL_BZIP2_LIB "${DVL_BUILD}/3rdParty/bzip2/libBZip2.so")
if(EXISTS "${DVL_BUILD}/CMakeCache.txt")
    file(STRINGS "${DVL_BUILD}/CMakeCache.txt" DVL_STATIC_BZIP2 REGEX "^DEVILUTIONX_STATIC_BZIP2:BOOL=")
    if(DVL_STATIC_BZIP2 MATCHES "=ON$")
        set(DVL_BZIP2_LIB "${DVL_BUILD}/3rdParty/bzip2/libBZip2.a")
    endif()
endif()
if(ANDROID)
    # always static there: CMake/platforms/android.cmake sets it without a cache entry
    set(DVL_BZIP2_LIB "${DVL_BUILD}/3rdParty/bzip2/libBZip2.a")
endif()
foreach(lib IN ITEMS "${DVL_PNG_LIB}" "${DVL_FMT_LIB}" "${DVL_BZIP2_LIB}")
    if(NOT EXISTS "${lib}")
        message(FATAL_ERROR "Missing core library ${lib}: build the core first (ninja -C DevilutionX/build)")
    endif()
endforeach()

# The DevilutionX object files: exactly the ones the core's build.ninja defines. A glob over the object folder also
# linked leftovers of deleted sources (2026-12-21: engine/render_d2r.cpp.o from 2026-09, its source gone since 53d8963,
# sat in every main-checkout build). The glob stays as the fallback for a core built without Ninja.
set(DVL_OBJECTS "")
if(EXISTS "${DVL_BUILD}/build.ninja")
    file(STRINGS "${DVL_BUILD}/build.ninja" DVL_OBJ_RULES REGEX "^build Source/CMakeFiles/libdevilutionx\\.dir/[^ :]+\\.(o|obj):")
    foreach(rule IN LISTS DVL_OBJ_RULES)
        string(REGEX REPLACE "^build (Source/CMakeFiles/libdevilutionx\\.dir/[^ :]+\\.(o|obj)):.*$" "\\1" obj "${rule}")
        list(APPEND DVL_OBJECTS "${DVL_BUILD}/${obj}")
    endforeach()
endif()
if(NOT DVL_OBJECTS)
    file(GLOB_RECURSE DVL_OBJECTS "${DVL_BUILD}/Source/CMakeFiles/libdevilutionx.dir/*.o")
endif()
list(LENGTH DVL_OBJECTS DVL_OBJECT_COUNT)
message(STATUS "DevilutionX core objects: ${DVL_OBJECT_COUNT}")

add_library(diablo SHARED
    src/register_types.cpp
    src/diablo_bridge.cpp
    ${DVL_OBJECTS}
)

target_include_directories(diablo PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/src
    ${GODOT_CPP_DIR}/include
    ${GODOT_CPP_DIR}/gen/include
    ${GODOT_CPP_DIR}/gdextension
    ${CMAKE_CURRENT_SOURCE_DIR}/../DevilutionX/Source
    ${DVL_BUILD}/Source
    # Mirror the core build's include paths (see DevilutionX/build/build.ninja) so that
    # any header chain pulled in by render_bridge.hpp/sound.h/palette.h/multi.h resolves.
    ${CMAKE_CURRENT_SOURCE_DIR}/../DevilutionX/3rdParty/hoehrmann_utf8
    ${CMAKE_CURRENT_SOURCE_DIR}/../DevilutionX/3rdParty/libmpq
    ${CMAKE_CURRENT_SOURCE_DIR}/../DevilutionX/3rdParty/PKWare/.
    ${CMAKE_CURRENT_SOURCE_DIR}/../DevilutionX/3rdParty/tl
    ${DVL_DEPS}/bzip2-src
    ${DVL_DEPS}/libfmt-src/include
    ${DVL_DEPS}/libmpq-src
    ${DVL_BUILD}/_deps/libpng-build
    ${DVL_DEPS}/libpng-src
    ${CMAKE_CURRENT_SOURCE_DIR}/../DevilutionX/3rdParty/libsmackerdec/include
    ${DVL_DEPS}/simpleini-src
)

target_compile_options(diablo PRIVATE
    -fPIC
    -O3
    -DNDEBUG
)

target_link_libraries(diablo PRIVATE
    ${GODOT_CPP_LIB}
    ${DVL_BUILD}/3rdParty/libsmackerdec/liblibsmackerdec.a
    ${DVL_BUILD}/3rdParty/libmpq/liblibmpq.a
    ${DVL_BUILD}/3rdParty/PKWare/libPKWare.a
    ${DVL_PNG_LIB}
    ${DVL_FMT_LIB}
    ${DVL_BZIP2_LIB}
    z
    # part of Android's libc
    $<$<NOT:$<BOOL:${ANDROID}>>:pthread>
    $<$<NOT:$<BOOL:${WIN32}>>:dl>
    # a missing function stops the link here, not the game at start (on Windows it always does)
    $<$<NOT:$<BOOL:${WIN32}>>:-Wl,-z,defs>
)

set(LIBRARY_SUFFIX ".so")
if(WIN32)
    set(LIBRARY_SUFFIX ".dll")
endif()
set_target_properties(diablo PROPERTIES
    OUTPUT_NAME "diablo.${PLATFORM_NAME}"
    PREFIX "lib"
    SUFFIX "${LIBRARY_SUFFIX}"
    LIBRARY_OUTPUT_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/../godot_d1_3d/bin"
)
if(ANDROID OR PACKAGE)
    # The full library stays here for crash reports; build_gdextension.sh puts a stripped copy in godot_d1_3d/bin.
    set_target_properties(diablo PROPERTIES LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/full"
        RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/full")
else()
    set_target_properties(diablo PROPERTIES
        BUILD_WITH_INSTALL_RPATH TRUE
        INSTALL_RPATH "$ORIGIN;${DVL_BUILD}/3rdParty/bzip2")
endif()
if(PACKAGE AND NOT WIN32)
    target_sources(diablo PRIVATE src/older_linux.c)
endif()
if(PACKAGE)
    target_link_options(diablo PRIVATE -static-libgcc -static-libstdc++ -Wl,--gc-sections)
endif()
if(WIN32)
    # -static: MinGW's thread library too. The core's archives name each other in both directions.
    target_link_options(diablo PRIVATE -static)
    set(CMAKE_CXX_STANDARD_LIBRARIES "-lshlwapi -lws2_32 ${CMAKE_CXX_STANDARD_LIBRARIES}")
endif()
