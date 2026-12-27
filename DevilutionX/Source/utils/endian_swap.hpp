/**
 * @file endian_swap.hpp
 *
 * Between the machine's byte order and little or big endian (plan item 87). As with SDL's macros on a little-endian
 * machine, the value keeps its type: a negative int16_t from a save stays negative when it is assigned to an int.
 */
#pragma once

#include <bit>
#include <cstdint>

namespace devilution {

namespace endian_detail {

constexpr uint16_t ByteSwap(uint16_t x)
{
	return static_cast<uint16_t>((x << 8) | (x >> 8));
}

constexpr uint32_t ByteSwap(uint32_t x)
{
	return (x << 24) | ((x << 8) & 0x00FF0000) | ((x >> 8) & 0x0000FF00) | (x >> 24);
}

constexpr uint64_t ByteSwap(uint64_t x)
{
	return (static_cast<uint64_t>(ByteSwap(static_cast<uint32_t>(x))) << 32) | ByteSwap(static_cast<uint32_t>(x >> 32));
}

template <typename Raw, std::endian Order, typename T>
constexpr T Swap(T x)
{
	if constexpr (std::endian::native == Order)
		return x;
	else
		return static_cast<T>(ByteSwap(static_cast<Raw>(x)));
}

} // namespace endian_detail

template <typename T>
constexpr T SwapLE16(T x) { return endian_detail::Swap<uint16_t, std::endian::little>(x); }
template <typename T>
constexpr T SwapLE32(T x) { return endian_detail::Swap<uint32_t, std::endian::little>(x); }
template <typename T>
constexpr T SwapLE64(T x) { return endian_detail::Swap<uint64_t, std::endian::little>(x); }
template <typename T>
constexpr T SwapBE16(T x) { return endian_detail::Swap<uint16_t, std::endian::big>(x); }
template <typename T>
constexpr T SwapBE32(T x) { return endian_detail::Swap<uint32_t, std::endian::big>(x); }
template <typename T>
constexpr T SwapBE64(T x) { return endian_detail::Swap<uint64_t, std::endian::big>(x); }

} // namespace devilution
