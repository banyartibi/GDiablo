# The phone build of the core (plan item 88): object files and static libraries that build_gdextension.sh --android
# links into one Godot extension. There is no Android program here; the app is Godot's.
set(BUILD_TESTING OFF)

# The phone has none of these as libraries an app may use. zlib is part of the NDK.
set(DEVILUTIONX_SYSTEM_LIBSODIUM OFF)
set(DEVILUTIONX_SYSTEM_LIBPNG OFF)
set(DEVILUTIONX_STATIC_LIBPNG ON)
set(DEVILUTIONX_SYSTEM_LIBFMT OFF)
set(DEVILUTIONX_STATIC_LIBFMT ON)
set(DEVILUTIONX_SYSTEM_BZIP2 OFF)
set(DEVILUTIONX_STATIC_BZIP2 ON)
set(DEVILUTIONX_SYSTEM_SIMPLEINI OFF)

set(NONET ON)
set(DISCORD_INTEGRATION OFF)
# The extension links the object files itself, so they must be real ones.
set(DISABLE_LTO ON)

# This fmt is older than the NDK's compiler, which refuses its compile-time check of format strings (consteval). The
# PC build still makes that check.
add_compile_definitions(FMT_CONSTEVAL=)

# The assets travel as files, packed by tools/pack_core_assets.py.
set(BUILD_ASSETS_MPQ OFF)

# Disable sanitizers. They're not supported out-of-the-box.
set(ASAN OFF)
set(UBSAN OFF)

# Disable in-game options to exit the game.
set(NOEXIT ON)
