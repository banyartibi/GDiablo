#include "mpq/mpq_stream.hpp"

#include <cstdint>
#include <cstring>
#include <optional>

#include "utils/str_cat.hpp"

namespace devilution {

namespace {

class MpqStream final : public host::Stream {
public:
	~MpqStream() override
	{
		if (tableOpen)
			mpqArchive->CloseBlockOffsetTable(fileNumber);
	}

	int64_t Size() override
	{
		return size;
	}

	[[nodiscard]] bool IsCompressed() const override
	{
		return true;
	}

	size_t Write(const void * /*src*/, size_t /*size*/, size_t /*count*/) override
	{
		host::SetStreamError("MpqStream: read only");
		return 0;
	}

	int64_t Seek(int64_t offset, host::Whence whence) override;
	size_t Read(void *dst, size_t objectSize, size_t count) override;

	// File information:
	std::optional<MpqArchive> ownedArchive;
	MpqArchive *mpqArchive = nullptr;
	bool tableOpen = false;
	uint32_t fileNumber = 0;
	uint32_t blockSize = 0;
	uint32_t lastBlockSize = 0;
	uint32_t numBlocks = 0;
	uint32_t size = 0;

	// State:
	uint32_t position = 0;
	bool blockRead = false;
	std::unique_ptr<uint8_t[]> blockData;
};

int64_t MpqStream::Seek(int64_t offset, host::Whence whence)
{
	int64_t newPosition = offset;
	if (whence == host::Whence::Cur)
		newPosition += position;
	else if (whence == host::Whence::End)
		newPosition += size;

	if (newPosition == static_cast<int64_t>(position))
		return newPosition;

	if (newPosition > static_cast<int64_t>(size)) {
		host::SetStreamError(StrCat("MpqStream: seek beyond EOF (", static_cast<int>(newPosition), " > ", size, ")"));
		return -1;
	}

	if (newPosition < 0) {
		host::SetStreamError(StrCat("MpqStream: seek beyond BOF (", static_cast<int>(newPosition), " < 0)"));
		return -1;
	}

	if (position / blockSize != newPosition / blockSize)
		blockRead = false;

	position = static_cast<uint32_t>(newPosition);

	return newPosition;
}

size_t MpqStream::Read(void *dst, size_t objectSize, size_t count)
{
	const size_t totalSize = objectSize * count;
	if (totalSize == 0)
		return 0;
	size_t remainingSize = totalSize;

	auto *out = static_cast<uint8_t *>(dst);

	if (blockData == nullptr) {
		blockData = std::unique_ptr<uint8_t[]> { new uint8_t[blockSize] };
	}

	uint32_t blockNumber = position / blockSize;
	while (remainingSize > 0) {
		if (position == size) {
			break;
		}

		const uint32_t currentBlockSize = blockNumber + 1 == numBlocks ? lastBlockSize : blockSize;

		if (!blockRead) {
			const int32_t error = mpqArchive->ReadBlock(fileNumber, blockNumber, blockData.get(), currentBlockSize);
			if (error != 0) {
				host::SetStreamError(StrCat("MpqStream ReadBlock: ", MpqArchive::ErrorMessage(error)));
				return 0;
			}
			blockRead = true;
		}

		const uint32_t blockPosition = position - blockNumber * blockSize;
		const uint32_t remainingBlockSize = currentBlockSize - blockPosition;

		if (remainingSize < remainingBlockSize) {
			std::memcpy(out, blockData.get() + blockPosition, remainingSize);
			position += static_cast<uint32_t>(remainingSize);
			return count;
		}

		std::memcpy(out, blockData.get() + blockPosition, remainingBlockSize);
		out += remainingBlockSize;
		position += remainingBlockSize;
		remainingSize -= remainingBlockSize;
		++blockNumber;
		blockRead = false;
	}

	return (totalSize - remainingSize) / objectSize;
}

std::unique_ptr<host::Stream> Fail(const char *what, int32_t error)
{
	host::SetStreamError(StrCat("OpenMpqFileStream ", what, ": ", MpqArchive::ErrorMessage(error)));
	return nullptr;
}

} // namespace

std::unique_ptr<host::Stream> OpenMpqFileStream(MpqArchive &mpqArchive, uint32_t fileNumber, const char *filename, bool threadsafe)
{
	auto stream = std::make_unique<MpqStream>();
	int32_t error = 0;

	if (threadsafe) {
		stream->ownedArchive = mpqArchive.Clone(error);
		if (error != 0)
			return Fail("Clone", error);
		stream->mpqArchive = &*stream->ownedArchive;
	} else {
		stream->mpqArchive = &mpqArchive;
	}
	stream->fileNumber = fileNumber;
	MpqArchive &archive = *stream->mpqArchive;

	error = archive.OpenBlockOffsetTable(fileNumber, filename);
	if (error != 0)
		return Fail("OpenBlockOffsetTable", error);
	stream->tableOpen = true;

	stream->size = archive.GetUnpackedFileSize(fileNumber, error);
	if (error != 0)
		return Fail("GetUnpackedFileSize", error);

	stream->numBlocks = archive.GetNumBlocks(fileNumber, error);
	if (error != 0)
		return Fail("GetNumBlocks", error);

	stream->blockSize = archive.GetBlockSize(fileNumber, 0, error);
	if (error != 0)
		return Fail("GetBlockSize", error);

	stream->lastBlockSize = stream->blockSize;
	if (stream->numBlocks > 1) {
		stream->lastBlockSize = archive.GetBlockSize(fileNumber, stream->numBlocks - 1, error);
		if (error != 0)
			return Fail("GetBlockSize", error);
	}

	return stream;
}

} // namespace devilution
