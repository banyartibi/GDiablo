// utils/endian_swap.hpp (plan item 87, Task 17).
#include "host_test.hpp"

#include <cstdint>
#include <type_traits>

#include <SDL_endian.h>

#include "utils/endian_swap.hpp"

using namespace devilution;

namespace {

enum class SmallEnum : int16_t {
	Negative = -2,
};

// SDL's little-endian macros leave their argument alone on a little-endian machine, type included. The save code
// relies on it: a negative int16_t read through them stays negative when it lands in an int.
static_assert(std::is_same_v<decltype(SwapLE16(int16_t { -1 })), int16_t>);
static_assert(std::is_same_v<decltype(SwapLE32(int32_t { -1 })), int32_t>);
static_assert(std::is_same_v<decltype(SwapLE64(uint64_t { 1 })), uint64_t>);

template <typename T>
int ReadBack(T packed)
{
	return SwapLE16(packed);
}

} // namespace

HOST_TEST(endian_little_matches_sdl)
{
	CHECK(ReadBack(int16_t { -300 }) == -300);
	CHECK(ReadBack(int16_t { -300 }) == static_cast<int>(SDL_SwapLE16(int16_t { -300 })));
	CHECK(ReadBack(uint16_t { 65236 }) == 65236);
	CHECK(SwapLE16(70000) == SDL_SwapLE16(70000));
	CHECK(SwapLE16(SmallEnum::Negative) == SmallEnum::Negative);
	CHECK(SwapLE32(-5) == SDL_SwapLE32(-5));
	CHECK(SwapLE64(uint64_t { 0x0102030405060708 }) == SDL_SwapLE64(uint64_t { 0x0102030405060708 }));
}

HOST_TEST(endian_big_matches_sdl)
{
	CHECK(SwapBE16(uint16_t { 0x0102 }) == 0x0201);
	CHECK(SwapBE16(uint16_t { 0xF0E1 }) == SDL_SwapBE16(0xF0E1));
	CHECK(SwapBE32(uint32_t { 0xF1020304 }) == SDL_SwapBE32(0xF1020304));
	CHECK(SwapBE64(uint64_t { 0xF102030405060708 }) == SDL_SwapBE64(0xF102030405060708));
	CHECK(SwapBE32(SwapBE32(uint32_t { 0xDEADBEEF })) == 0xDEADBEEF);
}
