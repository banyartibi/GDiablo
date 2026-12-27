# Defines without value
foreach(
  def_name
  NOSOUND
  NONET
  NOEXIT
  PREFILL_PLAYER_NAME
  DISABLE_TCP
  DISABLE_ZERO_TIER
  BUILD_TESTING
  GPERF
  GPERF_HEAP_MAIN
  GPERF_HEAP_FIRST_GAME_ITERATION
  PACKET_ENCRYPTION
  DEVILUTIONX_PALETTE_TRANSPARENCY_BLACK_16_LUT
  UNPACKED_MPQS
  UNPACKED_SAVES
)
  if(${def_name})
    list(APPEND DEVILUTIONX_DEFINITIONS ${def_name})
  endif()
endforeach(def_name)

# Defines with value
foreach(
  def_name
  DEFAULT_WIDTH
  DEFAULT_HEIGHT
  DARWIN_MAJOR_VERSION
  DARWIN_MINOR_VERSION
)
  if(DEFINED ${def_name} AND NOT ${def_name} STREQUAL "")
    list(APPEND DEVILUTIONX_DEFINITIONS ${def_name}=${${def_name}})
  endif()
endforeach(def_name)
