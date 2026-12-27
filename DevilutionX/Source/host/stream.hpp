/**
 * @file host/stream.hpp
 *
 * Byte streams of the core without SDL_RWops (plan item 87). They count in objects and report -1 like SDL_RWops, so
 * the callers' arithmetic is unchanged.
 */
#pragma once

#include <cstddef>
#include <cstdint>
#include <memory>
#include <string>

namespace devilution::host {

enum class Whence : uint8_t {
	Set,
	Cur,
	End,
};

class Stream {
public:
	Stream() = default;
	Stream(const Stream &) = delete;
	Stream &operator=(const Stream &) = delete;
	/** Closes the stream. */
	virtual ~Stream() = default;

	/** Returns the number of whole objects read; fewer than `count` at the end of the data or after an error. */
	virtual size_t Read(void *dst, size_t size, size_t count) = 0;
	/** Returns the number of whole objects written; 0 on a read-only stream. */
	virtual size_t Write(const void *src, size_t size, size_t count) = 0;
	/** Returns the new position, or -1. */
	virtual int64_t Seek(int64_t offset, Whence whence) = 0;
	/** Returns the size of the data in bytes, or -1. */
	virtual int64_t Size() = 0;
	int64_t Tell() { return Seek(0, Whence::Cur); }

	/** Whether seeking means decompressing again (a file in an MPQ), so reading the whole file at once is better. */
	[[nodiscard]] virtual bool IsCompressed() const { return false; }
};

/** Opens a regular file; `mode` is fopen()'s. nullptr when it cannot be opened (see GetStreamError()). */
std::unique_ptr<Stream> OpenFile(const char *path, const char *mode);

/** Reads from memory that has to outlive the stream. */
std::unique_ptr<Stream> OpenMemory(const void *data, size_t size);

/** What went wrong last in a stream on this thread; "" when nothing has. */
const char *GetStreamError();
void SetStreamError(std::string error);

} // namespace devilution::host
