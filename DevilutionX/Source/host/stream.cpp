#include "host/stream.hpp"

#include <sys/stat.h>

#include <algorithm>
#include <cerrno>
#include <cstdio>
#include <cstring>
#include <utility>

#ifdef _WIN32
#include "host/windows_text.hpp"
#endif

namespace devilution::host {

namespace {

thread_local std::string g_streamError;

class FileStream final : public Stream {
public:
	explicit FileStream(std::FILE *file)
	    : file_(file)
	{
	}

	~FileStream() override
	{
		std::fclose(file_);
	}

	size_t Read(void *dst, size_t size, size_t count) override
	{
		const size_t read = std::fread(dst, size, count, file_);
		if (read < count && std::ferror(file_) != 0)
			SetStreamError(std::string("Error reading from file: ") + std::strerror(errno));
		return read;
	}

	size_t Write(const void *src, size_t size, size_t count) override
	{
		const size_t written = std::fwrite(src, size, count, file_);
		if (written < count && std::ferror(file_) != 0)
			SetStreamError(std::string("Error writing to file: ") + std::strerror(errno));
		return written;
	}

	int64_t Seek(int64_t offset, Whence whence) override
	{
		const int origin = whence == Whence::Set ? SEEK_SET : (whence == Whence::Cur ? SEEK_CUR : SEEK_END);
#ifdef _WIN32
		if (::_fseeki64(file_, offset, origin) != 0) {
#else
		if (::fseeko(file_, static_cast<off_t>(offset), origin) != 0) {
#endif
			SetStreamError(std::string("Error seeking in file: ") + std::strerror(errno));
			return -1;
		}
#ifdef _WIN32
		return ::_ftelli64(file_);
#else
		return ::ftello(file_);
#endif
	}

	int64_t Size() override
	{
		const int64_t position = Tell();
		if (position < 0)
			return -1;
		const int64_t size = Seek(0, Whence::End);
		Seek(position, Whence::Set);
		return size;
	}

private:
	std::FILE *file_;
};

class MemoryStream final : public Stream {
public:
	MemoryStream(const void *data, size_t size)
	    : data_(static_cast<const uint8_t *>(data))
	    , size_(size)
	{
	}

	size_t Read(void *dst, size_t size, size_t count) override
	{
		if (size == 0 || count == 0)
			return 0;
		const size_t bytes = std::min(size * count, size_ - position_);
		std::memcpy(dst, data_ + position_, bytes);
		position_ += bytes;
		return bytes / size;
	}

	size_t Write(const void * /*src*/, size_t /*size*/, size_t /*count*/) override
	{
		SetStreamError("Can't write to read-only memory");
		return 0;
	}

	int64_t Seek(int64_t offset, Whence whence) override
	{
		if (whence == Whence::Cur)
			offset += static_cast<int64_t>(position_);
		else if (whence == Whence::End)
			offset += static_cast<int64_t>(size_);
		position_ = static_cast<size_t>(std::clamp<int64_t>(offset, 0, static_cast<int64_t>(size_)));
		return static_cast<int64_t>(position_);
	}

	int64_t Size() override
	{
		return static_cast<int64_t>(size_);
	}

private:
	const uint8_t *data_;
	size_t size_;
	size_t position_ = 0;
};

bool IsRegularFile(std::FILE *file)
{
#ifdef _WIN32
	struct ::_stat64 info;
	return ::_fstat64(::_fileno(file), &info) == 0 && (info.st_mode & _S_IFREG) != 0;
#else
	struct ::stat info;
	return ::fstat(::fileno(file), &info) == 0 && S_ISREG(info.st_mode);
#endif
}

} // namespace

std::unique_ptr<Stream> OpenFile(const char *path, const char *mode)
{
	if (path == nullptr || path[0] == '\0' || mode == nullptr || mode[0] == '\0') {
		SetStreamError("OpenFile: no file or no mode specified");
		return nullptr;
	}
#ifdef _WIN32
	std::FILE *file = ::_wfopen(Wide(path).c_str(), Wide(mode).c_str());
#else
	std::FILE *file = std::fopen(path, mode);
#endif
	if (file == nullptr) {
		SetStreamError(std::string("Couldn't open ") + path + ": " + std::strerror(errno));
		return nullptr;
	}
	if (!IsRegularFile(file)) { // Linux opens a folder for reading without an error
		std::fclose(file);
		SetStreamError(std::string("Couldn't open ") + path + ": not a regular file");
		return nullptr;
	}
	return std::make_unique<FileStream>(file);
}

std::unique_ptr<Stream> OpenMemory(const void *data, size_t size)
{
	return std::make_unique<MemoryStream>(data, size);
}

const char *GetStreamError()
{
	return g_streamError.c_str();
}

void SetStreamError(std::string error)
{
	g_streamError = std::move(error);
}

} // namespace devilution::host
