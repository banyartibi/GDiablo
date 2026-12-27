// host/image.hpp against SDL 2.32 (plan item 87): the same bytes as the surface calls it replaces.
// SDL is used here only as the reference, without SDL_Init (surfaces need no video system).
#include "host_test.hpp"

#include <cstdint>
#include <cstring>
#include <memory>
#include <random>
#include <vector>

#include <SDL.h>

#include "host/image.hpp"

using namespace devilution;

namespace {

using SdlSurface = std::unique_ptr<SDL_Surface, void (*)(SDL_Surface *)>;

SdlSurface Own(SDL_Surface *surface)
{
	return SdlSurface(surface, SDL_FreeSurface);
}

SdlSurface MakeSdl8(int w, int h)
{
	return Own(SDL_CreateRGBSurfaceWithFormat(0, w, h, 8, SDL_PIXELFORMAT_INDEX8));
}

SdlSurface MakeSdlRgb888(int w, int h)
{
	return Own(SDL_CreateRGBSurfaceWithFormat(0, w, h, 32, SDL_PIXELFORMAT_RGB888));
}

SDL_Rect ToSdl(const host::Rect &r)
{
	return SDL_Rect { r.x, r.y, r.w, r.h };
}

// Uniform integer in [lo, hi] from the fixed-seed generator (no std distributions: same numbers everywhere).
int Rand(std::mt19937 &rng, int lo, int hi)
{
	return lo + static_cast<int>(rng() % static_cast<uint32_t>(hi - lo + 1));
}

// A mix of rectangles inside the picture and ones that overhang it, start negative or are empty.
host::Rect RandomRect(std::mt19937 &rng, int w, int h)
{
	if (Rand(rng, 0, 2) == 0) {
		const int x = Rand(rng, 0, w - 1);
		const int y = Rand(rng, 0, h - 1);
		return { x, y, Rand(rng, 1, w - x), Rand(rng, 1, h - y) };
	}
	return { Rand(rng, -w / 2 - 3, w + 3), Rand(rng, -h / 2 - 3, h + 3), Rand(rng, -3, w + 10), Rand(rng, -3, h + 10) };
}

// Rectangles around a w x h picture: every side partly outside, negative start, fully outside, empty, negative size.
std::vector<host::Rect> EdgeRects(int w, int h)
{
	return {
		{ 0, 0, w, h },
		{ 2, 1, w / 2, h / 2 },
		{ -5, 2, w / 2, h / 2 },      // overhangs the left
		{ w - 4, 2, 10, h / 2 },      // overhangs the right
		{ 2, -4, w / 2, h / 2 },      // overhangs the top
		{ 2, h - 3, w / 2, 9 },       // overhangs the bottom
		{ -3, -3, 6, 6 },             // negative corner
		{ -7, -7, w + 14, h + 14 },   // bigger than the picture
		{ w + 5, h + 5, 4, 4 },       // fully outside, bottom right
		{ -20, -20, 5, 5 },           // fully outside, top left
		{ w, 0, 4, h },               // touching the right edge from outside
		{ 3, 3, 0, 4 },               // zero width
		{ 3, 3, 4, 0 },               // zero height
		{ 5, 5, -3, -3 },             // negative size
		{ 1, 1, 1, 1 },               // one pixel
	};
}

std::vector<uint8_t> RandomBytes(std::mt19937 &rng, size_t count)
{
	std::vector<uint8_t> bytes(count);
	for (uint8_t &b : bytes)
		b = static_cast<uint8_t>(rng());
	return bytes;
}

// Palette with random colours and random alpha, as an SDL palette and as host::Palette.
struct PaletteSet {
	std::vector<SDL_Color> sdl;
	host::Palette host;
};

PaletteSet RandomPalette(std::mt19937 &rng)
{
	PaletteSet set;
	set.sdl.resize(256);
	for (int i = 0; i < 256; ++i) {
		const SDL_Color c { static_cast<Uint8>(rng()), static_cast<Uint8>(rng()), static_cast<Uint8>(rng()), static_cast<Uint8>(rng()) };
		set.sdl[i] = c;
		set.host.colors[i] = { c.r, c.g, c.b, c.a };
	}
	return set;
}

// Whole-buffer compares: one bool per case, so a mismatch fails one CHECK.
bool SameBytes(const uint8_t *a, const uint8_t *b, size_t count)
{
	return std::memcmp(a, b, count) == 0;
}

// Compares the visible w*4 bytes of every row; the pitches may differ.
bool SameRgba(const uint8_t *a, int pitchA, const uint8_t *b, int pitchB, int w, int h)
{
	for (int y = 0; y < h; ++y) {
		if (std::memcmp(a + static_cast<size_t>(y) * pitchA, b + static_cast<size_t>(y) * pitchB, static_cast<size_t>(w) * 4) != 0)
			return false;
	}
	return true;
}

// SDL's RGB888 surface as the engine's old chain left it: converted to RGBA32 with every alpha byte forced to 255.
// Returns the tightly packed RGBA bytes.
std::vector<uint8_t> ToOpaqueRgba(SDL_Surface *rgb888)
{
	std::vector<uint8_t> out;
	SdlSurface converted = Own(SDL_ConvertSurfaceFormat(rgb888, SDL_PIXELFORMAT_RGBA32, 0));
	if (converted == nullptr)
		return out;
	out.resize(static_cast<size_t>(converted->w) * converted->h * 4);
	for (int y = 0; y < converted->h; ++y) {
		const uint8_t *row = static_cast<const uint8_t *>(converted->pixels) + static_cast<size_t>(y) * converted->pitch;
		uint8_t *dstRow = out.data() + static_cast<size_t>(y) * converted->w * 4;
		std::memcpy(dstRow, row, static_cast<size_t>(converted->w) * 4);
		for (int x = 0; x < converted->w; ++x)
			dstRow[x * 4 + 3] = 255;
	}
	return out;
}

// Fills an SDL RGB888 surface and a host RGBA32 buffer with the same random opaque colours.
void FillPattern(std::mt19937 &rng, SDL_Surface *sdl, host::PixelBuffer &buf)
{
	for (int y = 0; y < buf.h; ++y) {
		uint32_t *sdlRow = reinterpret_cast<uint32_t *>(static_cast<uint8_t *>(sdl->pixels) + static_cast<size_t>(y) * sdl->pitch);
		uint8_t *hostRow = buf.pixels + static_cast<size_t>(y) * buf.pitch;
		for (int x = 0; x < buf.w; ++x) {
			const uint8_t r = static_cast<uint8_t>(rng());
			const uint8_t g = static_cast<uint8_t>(rng());
			const uint8_t b = static_cast<uint8_t>(rng());
			sdlRow[x] = (static_cast<uint32_t>(r) << 16) | (static_cast<uint32_t>(g) << 8) | b;
			hostRow[x * 4 + 0] = r;
			hostRow[x * 4 + 1] = g;
			hostRow[x * 4 + 2] = b;
			hostRow[x * 4 + 3] = 255;
		}
	}
}

// ---- image_create ----

bool CreateCase(int w, int h, host::PixelFormat format)
{
	const bool indexed = format == host::PixelFormat::Indexed8;
	SdlSurface sdl = Own(SDL_CreateRGBSurfaceWithFormat(0, w, h, indexed ? 8 : 32, indexed ? SDL_PIXELFORMAT_INDEX8 : SDL_PIXELFORMAT_RGBA32));
	host::PixelBufferPtr buf = host::CreatePixelBuffer(w, h, format);
	if (sdl == nullptr || buf == nullptr || buf->pixels == nullptr)
		return false;
	if (buf->w != sdl->w || buf->h != sdl->h || buf->pitch != sdl->pitch || buf->format != format)
		return false;
	if (buf->clip.x != 0 || buf->clip.y != 0 || buf->clip.w != w || buf->clip.h != h)
		return false;
	for (size_t i = 0; i < static_cast<size_t>(buf->pitch) * buf->h; ++i) {
		if (buf->pixels[i] != 0)
			return false;
	}
	return true;
}

bool CreateFromCase(int w, int h, int pitch, host::PixelFormat format)
{
	std::vector<uint8_t> memory(static_cast<size_t>(pitch) * h, 0x5a);
	host::PixelBufferPtr buf = host::CreatePixelBufferFrom(memory.data(), w, h, pitch, format);
	if (buf == nullptr)
		return false;
	return buf->pixels == memory.data() && buf->pitch == pitch && buf->w == w && buf->h == h && buf->format == format
	    && buf->storage == nullptr && buf->clip.x == 0 && buf->clip.y == 0 && buf->clip.w == w && buf->clip.h == h;
}

// ---- image_fill ----

struct FillCase {
	int w, h;
	bool hasClip;
	host::Rect clip;
	bool hasRect;
	host::Rect rect;
	uint8_t index;
};

bool RunFill(std::mt19937 &rng, const FillCase &c)
{
	SdlSurface sdl = MakeSdl8(c.w, c.h);
	host::PixelBufferPtr buf = host::CreatePixelBuffer(c.w, c.h, host::PixelFormat::Indexed8);
	if (sdl == nullptr || buf == nullptr || buf->pitch != sdl->pitch)
		return false;
	const size_t bytes = static_cast<size_t>(sdl->pitch) * sdl->h;
	const std::vector<uint8_t> initial = RandomBytes(rng, bytes); // the padding too
	std::memcpy(sdl->pixels, initial.data(), bytes);
	std::memcpy(buf->pixels, initial.data(), bytes);

	if (c.hasClip) {
		const SDL_Rect clip = ToSdl(c.clip);
		SDL_SetClipRect(sdl.get(), &clip);
		host::SetClip(*buf, &c.clip);
	} else {
		SDL_SetClipRect(sdl.get(), nullptr);
		host::SetClip(*buf, nullptr);
	}
	const SDL_Rect sdlRect = ToSdl(c.rect);
	SDL_FillRect(sdl.get(), c.hasRect ? &sdlRect : nullptr, c.index);
	host::FillRect(*buf, c.hasRect ? &c.rect : nullptr, c.index);
	return SameBytes(static_cast<const uint8_t *>(sdl->pixels), buf->pixels, bytes);
}

// ---- image_blit ----

struct BlitCase {
	int srcW, srcH, dstW, dstH;
	bool ownPitch; // true: CreatePixelBuffer; false: CreatePixelBufferFrom over memory with an odd pitch
	bool hasSrcRect;
	host::Rect srcRect;
	bool hasDstRect;
	host::Rect dstRect;
	bool hasClip;
	host::Rect clip;
};

bool RunBlit(std::mt19937 &rng, const BlitCase &c)
{
	const PaletteSet palette = RandomPalette(rng);
	host::Palette hostPalette = palette.host;

	// Source pixels live in one memory block; SDL and host read the same indices.
	const int pitch = c.ownPitch ? (c.srcW + 3) / 4 * 4 : (c.srcW + 2 * Rand(rng, 0, 3)) | 1; // odd when not own
	std::vector<uint8_t> memory = RandomBytes(rng, static_cast<size_t>(pitch) * c.srcH);
	SdlSurface sdlSrc = Own(SDL_CreateRGBSurfaceWithFormatFrom(memory.data(), c.srcW, c.srcH, 8, pitch, SDL_PIXELFORMAT_INDEX8));
	if (sdlSrc == nullptr || sdlSrc->format->palette == nullptr)
		return false;
	SDL_SetPaletteColors(sdlSrc->format->palette, palette.sdl.data(), 0, 256);

	host::PixelBufferPtr hostSrc;
	if (c.ownPitch) {
		hostSrc = host::CreatePixelBuffer(c.srcW, c.srcH, host::PixelFormat::Indexed8);
		if (hostSrc == nullptr || hostSrc->pitch != pitch)
			return false;
		std::memcpy(hostSrc->pixels, memory.data(), memory.size());
	} else {
		hostSrc = host::CreatePixelBufferFrom(memory.data(), c.srcW, c.srcH, pitch, host::PixelFormat::Indexed8);
		if (hostSrc == nullptr)
			return false;
	}
	hostSrc->palette = &hostPalette;

	SdlSurface sdlDst = MakeSdlRgb888(c.dstW, c.dstH);
	host::PixelBufferPtr hostDst = host::CreatePixelBuffer(c.dstW, c.dstH, host::PixelFormat::RGBA32);
	if (sdlDst == nullptr || hostDst == nullptr)
		return false;
	FillPattern(rng, sdlDst.get(), *hostDst);
	if (c.hasClip) {
		const SDL_Rect clip = ToSdl(c.clip);
		SDL_SetClipRect(sdlDst.get(), &clip);
		host::SetClip(*hostDst, &c.clip);
	}

	SDL_Rect sdlSrcRect = ToSdl(c.srcRect);
	SDL_Rect sdlDstRect = ToSdl(c.dstRect);
	SDL_BlitSurface(sdlSrc.get(), c.hasSrcRect ? &sdlSrcRect : nullptr, sdlDst.get(), c.hasDstRect ? &sdlDstRect : nullptr);
	host::BlitIndexed(*hostSrc, c.hasSrcRect ? &c.srcRect : nullptr, *hostDst, c.hasDstRect ? &c.dstRect : nullptr);

	const std::vector<uint8_t> expected = ToOpaqueRgba(sdlDst.get());
	if (expected.empty())
		return false;
	return SameRgba(expected.data(), c.dstW * 4, hostDst->pixels, hostDst->pitch, c.dstW, c.dstH);
}

// ---- image_blit_scaled ----

bool RunScaled(std::mt19937 &rng, int srcW, int srcH, int dstW, int dstH, const host::Rect &dstRect)
{
	const PaletteSet palette = RandomPalette(rng);
	host::Palette hostPalette = palette.host;
	std::vector<uint8_t> memory = RandomBytes(rng, static_cast<size_t>(srcW) * srcH);

	SdlSurface sdlSrc = Own(SDL_CreateRGBSurfaceWithFormatFrom(memory.data(), srcW, srcH, 8, srcW, SDL_PIXELFORMAT_INDEX8));
	if (sdlSrc == nullptr || sdlSrc->format->palette == nullptr)
		return false;
	SDL_SetPaletteColors(sdlSrc->format->palette, palette.sdl.data(), 0, 256);
	host::PixelBufferPtr hostSrc = host::CreatePixelBufferFrom(memory.data(), srcW, srcH, srcW, host::PixelFormat::Indexed8);
	if (hostSrc == nullptr)
		return false;
	hostSrc->palette = &hostPalette;

	SdlSurface sdlDst = MakeSdlRgb888(dstW, dstH);
	host::PixelBufferPtr hostDst = host::CreatePixelBuffer(dstW, dstH, host::PixelFormat::RGBA32);
	if (sdlDst == nullptr || hostDst == nullptr)
		return false;
	FillPattern(rng, sdlDst.get(), *hostDst);

	// SDL's old chain: convert the palette picture to RGB888, then scale it.
	SdlSurface converted = Own(SDL_ConvertSurfaceFormat(sdlSrc.get(), SDL_PIXELFORMAT_RGB888, 0));
	if (converted == nullptr)
		return false;
	SDL_Rect sdlDstRect = ToSdl(dstRect);
	SDL_BlitScaled(converted.get(), nullptr, sdlDst.get(), &sdlDstRect);
	host::BlitIndexedScaled(*hostSrc, *hostDst, dstRect);

	const std::vector<uint8_t> expected = ToOpaqueRgba(sdlDst.get());
	if (expected.empty())
		return false;
	return SameRgba(expected.data(), dstW * 4, hostDst->pixels, hostDst->pitch, dstW, dstH);
}

// The largest rectangle of the source's aspect ratio that fits the destination, centred.
host::Rect CentredRect(int srcW, int srcH, int dstW, int dstH)
{
	int w;
	int h;
	if (static_cast<int64_t>(dstW) * srcH <= static_cast<int64_t>(dstH) * srcW) {
		w = dstW;
		h = static_cast<int>(static_cast<int64_t>(srcH) * dstW / srcW);
	} else {
		h = dstH;
		w = static_cast<int>(static_cast<int64_t>(srcW) * dstH / srcH);
	}
	if (w < 1)
		w = 1;
	if (h < 1)
		h = 1;
	return { (dstW - w) / 2, (dstH - h) / 2, w, h };
}

host::Rect RandomInnerRect(std::mt19937 &rng, int dstW, int dstH)
{
	const int x = Rand(rng, 0, dstW - 1);
	const int y = Rand(rng, 0, dstH - 1);
	return { x, y, Rand(rng, 1, dstW - x), Rand(rng, 1, dstH - y) };
}

} // namespace

HOST_TEST(image_create_matches_sdl)
{
	const int widths[] = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 640, 641 };
	const int heights[] = { 1, 3, 17, 480 };
	for (const host::PixelFormat format : { host::PixelFormat::Indexed8, host::PixelFormat::RGBA32 }) {
		for (const int w : widths) {
			for (const int h : heights) {
				CHECK(CreateCase(w, h, format));
				// Owned pixels are not shared with a second picture.
				CHECK(CreateFromCase(w, h, (format == host::PixelFormat::Indexed8 ? w : w * 4) + 3, format));
			}
		}
	}
}

HOST_TEST(image_fill_matches_sdl)
{
	std::mt19937 rng(0xF111u);
	int cases = 0;

	// Edge rectangles, on a few sizes, with and without a clip.
	const int sizes[][2] = { { 20, 15 }, { 1, 1 }, { 7, 9 }, { 33, 4 } };
	for (const auto &size : sizes) {
		const std::vector<host::Rect> edges = EdgeRects(size[0], size[1]);
		for (const host::Rect &rect : edges) {
			// No clip, then a clip inside, then a clip overhanging, then an empty and a fully outside clip.
			const std::vector<host::Rect> clips = { { 0, 0, 0, 0 }, { 2, 1, size[0] / 2 + 1, size[1] / 2 + 1 }, { -3, -2, size[0], size[1] }, { 1, 1, 0, 3 }, { size[0] + 4, 0, 3, 3 } };
			CHECK(RunFill(rng, { size[0], size[1], false, {}, true, rect, static_cast<uint8_t>(rng()) }));
			++cases;
			for (size_t i = 1; i < clips.size(); ++i) {
				CHECK(RunFill(rng, { size[0], size[1], true, clips[i], true, rect, static_cast<uint8_t>(rng()) }));
				++cases;
			}
		}
		// nullptr rect, with and without clips.
		CHECK(RunFill(rng, { size[0], size[1], false, {}, false, {}, 0xAB }));
		CHECK(RunFill(rng, { size[0], size[1], true, { 1, 1, size[0] - 1, size[1] }, false, {}, 0x37 }));
		CHECK(RunFill(rng, { size[0], size[1], true, { -2, -2, 3, 3 }, false, {}, 0x37 }));
		cases += 3;
	}

	// Random sizes, rects and clips.
	for (int i = 0; i < 400; ++i) {
		FillCase c {};
		c.w = Rand(rng, 1, 70);
		c.h = Rand(rng, 1, 70);
		c.hasClip = Rand(rng, 0, 1) == 0;
		if (c.hasClip)
			c.clip = RandomRect(rng, c.w, c.h);
		c.hasRect = Rand(rng, 0, 9) != 0;
		if (c.hasRect)
			c.rect = RandomRect(rng, c.w, c.h);
		c.index = static_cast<uint8_t>(rng());
		CHECK(RunFill(rng, c));
		++cases;
	}
	CHECK(cases >= 200);
}

HOST_TEST(image_blit_matches_sdl)
{
	std::mt19937 rng(0xB117u);
	int cases = 0;

	// Edge rectangles for the source rect and the destination position, odd widths, both source kinds, with and
	// without a clip on the destination.
	const std::vector<host::Rect> srcEdges = EdgeRects(17, 13);
	const std::vector<host::Rect> dstEdges = EdgeRects(21, 15);
	for (const bool ownPitch : { true, false }) {
		CHECK(RunBlit(rng, { 17, 13, 21, 15, ownPitch, false, {}, false, {}, false, {} }));
		++cases;
		for (const host::Rect &srcRect : srcEdges) {
			CHECK(RunBlit(rng, { 17, 13, 21, 15, ownPitch, true, srcRect, false, {}, false, {} }));
			CHECK(RunBlit(rng, { 17, 13, 21, 15, ownPitch, true, srcRect, true, { 3, 2, 0, 0 }, false, {} }));
			cases += 2;
		}
		for (const host::Rect &dstRect : dstEdges) {
			CHECK(RunBlit(rng, { 17, 13, 21, 15, ownPitch, false, {}, true, dstRect, false, {} }));
			CHECK(RunBlit(rng, { 17, 13, 21, 15, ownPitch, false, {}, true, dstRect, true, { 4, 3, 9, 7 } }));
			CHECK(RunBlit(rng, { 17, 13, 21, 15, ownPitch, true, { 2, 2, 9, 9 }, true, dstRect, true, { -2, -2, 12, 30 } }));
			cases += 3;
		}
		for (const host::Rect &clip : dstEdges) {
			CHECK(RunBlit(rng, { 17, 13, 21, 15, ownPitch, false, {}, true, { 1, 1, 0, 0 }, true, clip }));
			++cases;
		}
	}

	// Random sizes, rects and clips.
	for (int i = 0; i < 500; ++i) {
		BlitCase c {};
		c.srcW = Rand(rng, 1, 70);
		c.srcH = Rand(rng, 1, 70);
		c.dstW = Rand(rng, 1, 70);
		c.dstH = Rand(rng, 1, 70);
		c.ownPitch = Rand(rng, 0, 1) == 0;
		c.hasSrcRect = Rand(rng, 0, 9) < 7;
		if (c.hasSrcRect)
			c.srcRect = RandomRect(rng, c.srcW, c.srcH);
		c.hasDstRect = Rand(rng, 0, 9) < 7;
		if (c.hasDstRect)
			c.dstRect = RandomRect(rng, c.dstW, c.dstH);
		c.hasClip = Rand(rng, 0, 9) < 4;
		if (c.hasClip)
			c.clip = RandomRect(rng, c.dstW, c.dstH);
		CHECK(RunBlit(rng, c));
		++cases;
	}
	CHECK(cases >= 200);
}

HOST_TEST(image_blit_scaled_matches_sdl)
{
	std::mt19937 rng(0x5CA1Eu);
	std::vector<std::pair<int, int>> sources = { { 320, 240 }, { 640, 480 }, { 320, 156 } };
	for (int i = 0; i < 4; ++i)
		sources.push_back({ Rand(rng, 1, 200) * 2 + 1, Rand(rng, 1, 150) * 2 + 1 }); // random odd sizes
	const std::pair<int, int> destinations[] = { { 640, 480 }, { 800, 450 }, { 1920, 1080 }, { 957, 481 } };

	for (const auto &src : sources) {
		for (const auto &dst : destinations) {
			// The centred rectangle that keeps the aspect ratio, then a few random inner ones.
			CHECK(RunScaled(rng, src.first, src.second, dst.first, dst.second, CentredRect(src.first, src.second, dst.first, dst.second)));
			for (int i = 0; i < 3; ++i)
				CHECK(RunScaled(rng, src.first, src.second, dst.first, dst.second, RandomInnerRect(rng, dst.first, dst.second)));
			// Exactly the source size: SDL does a plain blit.
			if (src.first <= dst.first && src.second <= dst.second) {
				const host::Rect same { Rand(rng, 0, dst.first - src.first), Rand(rng, 0, dst.second - src.second), src.first, src.second };
				CHECK(RunScaled(rng, src.first, src.second, dst.first, dst.second, same));
			}
		}
	}
	// Tiny sources and destinations.
	CHECK(RunScaled(rng, 1, 1, 9, 7, { 0, 0, 9, 7 }));
	CHECK(RunScaled(rng, 9, 7, 1, 1, { 0, 0, 1, 1 }));
	CHECK(RunScaled(rng, 5, 3, 4, 2, { 1, 0, 3, 2 }));
}

HOST_TEST(image_clear_is_black)
{
	std::mt19937 rng(0xC1EA2u);
	const int sizes[][2] = { { 1, 1 }, { 5, 3 }, { 17, 9 }, { 64, 40 } };
	for (const auto &size : sizes) {
		const int w = size[0];
		const int h = size[1];
		for (const bool clipSet : { false, true }) {
			const host::Rect clip { 1, 1, 2, 2 };
			{
				host::PixelBufferPtr buf = host::CreatePixelBuffer(w, h, host::PixelFormat::Indexed8);
				const std::vector<uint8_t> junk = RandomBytes(rng, static_cast<size_t>(buf->pitch) * h);
				std::memcpy(buf->pixels, junk.data(), junk.size());
				if (clipSet)
					host::SetClip(*buf, &clip);
				host::ClearToBlack(*buf);
				bool allZero = true;
				for (int y = 0; y < h; ++y) {
					for (int x = 0; x < w; ++x)
						allZero = allZero && buf->pixels[static_cast<size_t>(y) * buf->pitch + x] == 0;
				}
				CHECK(allZero);
			}
			{
				host::PixelBufferPtr buf = host::CreatePixelBuffer(w, h, host::PixelFormat::RGBA32);
				const std::vector<uint8_t> junk = RandomBytes(rng, static_cast<size_t>(buf->pitch) * h);
				std::memcpy(buf->pixels, junk.data(), junk.size());
				if (clipSet)
					host::SetClip(*buf, &clip);
				host::ClearToBlack(*buf);
				bool allBlack = true;
				for (int y = 0; y < h; ++y) {
					for (int x = 0; x < w; ++x) {
						const uint8_t *p = buf->pixels + static_cast<size_t>(y) * buf->pitch + x * 4;
						allBlack = allBlack && p[0] == 0 && p[1] == 0 && p[2] == 0 && p[3] == 255;
					}
				}
				CHECK(allBlack);
			}
		}
	}
}

HOST_TEST(image_point_in_rect_matches_sdl)
{
	const host::Rect rects[] = { { 2, 3, 4, 2 }, { 0, 0, 1, 1 }, { -2, -2, 5, 5 }, { 4, 4, 0, 0 }, { 3, 3, 0, 5 }, { 3, 3, -2, -2 } };
	for (const host::Rect &rect : rects) {
		const SDL_Rect sdlRect = ToSdl(rect);
		for (int y = -5; y <= 10; ++y) {
			for (int x = -5; x <= 10; ++x) {
				const SDL_Point point { x, y };
				const bool expected = SDL_PointInRect(&point, &sdlRect) == SDL_TRUE;
				CHECK(host::PointInRect(x, y, rect) == expected);
			}
		}
	}
}
