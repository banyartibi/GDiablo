# libsmackerdec (LGPL 2.1 or later, see COPYING), copied from https://github.com/diasurgical/libsmackerdec
# commit 91e732bb6953489077430572f43fc802bf2c75b2. Local changes are in this repository's git history.
add_library(libsmackerdec STATIC
  src/BitReader.cpp
  src/FileStream.cpp
  src/LogError.cpp
  src/SmackerDecoder.cpp)

# FileStream reads through host::Stream (Source/host/stream.hpp, an interface: nothing to link).
target_include_directories(libsmackerdec PUBLIC include "${DevilutionX_SOURCE_DIR}/Source")
