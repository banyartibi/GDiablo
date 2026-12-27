/*
 * libsmackerdec - Smacker video decoder
 * Copyright (C) 2011 Barry Duncan
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 *
 * This library is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 * Lesser General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public
 * License along with this library; if not, write to the Free Software
 * Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301  USA
 */

#include "FileStream.h"
#include <utility>

namespace SmackerCommon {

bool FileStream::Open(std::unique_ptr<devilution::host::Stream> newStream)
{
	stream = std::move(newStream);
	is_eos = false;
	return stream != nullptr;
}

bool FileStream::Is_Open()
{
	return stream != nullptr;
}

void FileStream::Close()
{
	stream = nullptr;
}

int32_t FileStream::ReadBytes(uint8_t *data, uint32_t nBytes)
{
	size_t bytesRead = stream->Read(data, 1, nBytes);
	is_eos = bytesRead == 0;
	return static_cast<int32_t>(bytesRead);
}

uint32_t FileStream::ReadUint32LE()
{
	uint8_t b[4];
	if (ReadBytes(b, 4) < 4)
		return 0;
	return b[0] | (b[1] << 8) | (b[2] << 16) | (static_cast<uint32_t>(b[3]) << 24);
}

uint32_t FileStream::ReadUint32BE()
{
	uint8_t b[4];
	if (ReadBytes(b, 4) < 4)
		return 0;
	return (static_cast<uint32_t>(b[0]) << 24) | (b[1] << 16) | (b[2] << 8) | b[3];
}

uint16_t FileStream::ReadUint16LE()
{
	uint8_t b[2];
	if (ReadBytes(b, 2) < 2)
		return 0;
	return static_cast<uint16_t>(b[0] | (b[1] << 8));
}

uint16_t FileStream::ReadUint16BE()
{
	uint8_t b[2];
	if (ReadBytes(b, 2) < 2)
		return 0;
	return static_cast<uint16_t>((b[0] << 8) | b[1]);
}

uint8_t FileStream::ReadByte()
{
	uint8_t value;
	int32_t bytesRead = ReadBytes(reinterpret_cast<uint8_t *>(&value), 1);
	if (bytesRead < 1)
		return 0;
	return value;
}

bool FileStream::Seek(int32_t offset, SeekDirection direction)
{
	using devilution::host::Whence;
	int64_t result = -1;
	if (kSeekStart == direction)
		result = stream->Seek(offset, Whence::Set);
	else if (kSeekCurrent == direction)
		result = stream->Seek(offset, Whence::Cur);
	else if (kSeekEnd == direction)
		result = stream->Seek(offset, Whence::End);
	return result >= 0;
}

bool FileStream::Skip(int32_t offset)
{
	return Seek(offset, kSeekCurrent);
}

bool FileStream::Is_Eos()
{
	return is_eos;
}

int32_t FileStream::GetPosition()
{
	return static_cast<int32_t>(stream->Tell());
}

} // close namespace SmackerCommon
