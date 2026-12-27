#pragma once

#include <cstdint>
#include <memory>

#include "host/stream.hpp"
#include "mpq/mpq_reader.hpp"

namespace devilution {

/** `threadsafe` opens the archive a second time, so the stream can be read on another thread. */
std::unique_ptr<host::Stream> OpenMpqFileStream(MpqArchive &archive, uint32_t fileNumber, const char *filename, bool threadsafe);

} // namespace devilution
