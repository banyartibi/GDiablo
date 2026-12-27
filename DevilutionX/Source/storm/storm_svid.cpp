#include "storm/storm_svid.h"

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <memory>
#include <vector>

#include <SmackerDecoder.h>

#include "engine/assets.hpp"
#include "engine/dx.h"
#include "engine/palette.h"
#include "engine/render_bridge.hpp"
#include "host/image.hpp"
#include "host/time.hpp"
#include "options.h"
#include "utils/display.h"
#include "utils/log.hpp"
#include "utils/stdcompat/optional.hpp"

namespace devilution {
namespace {

#ifndef NOSOUND
std::uint8_t SVidAudioDepth;
int SVidAudioChannels;
std::unique_ptr<int16_t[]> SVidAudioBuffer;
#endif

uint32_t SVidWidth, SVidHeight;
double SVidFrameEnd;
double SVidFrameLength;
bool SVidLoop;
SmackerHandle SVidHandle;
std::unique_ptr<uint8_t[]> SVidFrameBuffer;
host::Palette SVidPalette;
host::PixelBufferPtr SVidSurface;

bool IsLandscapeFit(unsigned long srcW, unsigned long srcH, unsigned long dstW, unsigned long dstH)
{
	return srcW * dstH > dstW * srcH;
}


#ifndef NOSOUND
/** Hands the sound of the current video frame to Godot. */
void PushAudio()
{
	const uint32_t bytes = Smacker_GetAudioData(SVidHandle, 0, SVidAudioBuffer.get());
	if (SVidAudioDepth == 16) {
		GetVideoPcmRing().Push(SVidAudioBuffer.get(), bytes / sizeof(int16_t) / SVidAudioChannels);
		return;
	}
	constexpr int Center = 128;
	constexpr int Scale = 256;
	const auto *samples8 = reinterpret_cast<const uint8_t *>(SVidAudioBuffer.get());
	std::vector<int16_t> samples(bytes);
	std::transform(samples8, samples8 + bytes, samples.begin(), [](uint8_t sample) { return static_cast<int16_t>((sample - Center) * Scale); });
	GetVideoPcmRing().Push(samples.data(), bytes / SVidAudioChannels);
}
#endif

bool SVidLoadNextFrame()
{
	if (Smacker_GetCurrentFrameNum(SVidHandle) >= Smacker_GetNumFrames(SVidHandle)) {
		if (!SVidLoop) {
			return false;
		}

		Smacker_Rewind(SVidHandle);
	}

	SVidFrameEnd += SVidFrameLength;

	Smacker_GetNextFrame(SVidHandle);
	Smacker_GetFrame(SVidHandle, SVidFrameBuffer.get());

	return true;
}

void UpdatePalette()
{
	constexpr size_t NumColors = 256;
	uint8_t paletteData[NumColors * 3];
	Smacker_GetPalette(SVidHandle, paletteData);

	for (size_t i = 0; i < NumColors; ++i)
		SVidPalette.colors[i] = { paletteData[i * 3], paletteData[i * 3 + 1], paletteData[i * 3 + 2], 255 };
}

bool BlitFrame()
{
	host::PixelBuffer *outputSurface = GetOutputSurface();
	if (outputSurface == nullptr)
		return false;

	host::Rect outputRect;
	if (IsLandscapeFit(SVidWidth, SVidHeight, outputSurface->w, outputSurface->h)) {
		outputRect.w = outputSurface->w;
		outputRect.h = static_cast<int>(SVidHeight * outputSurface->w / SVidWidth);
	} else {
		outputRect.w = static_cast<int>(SVidWidth * outputSurface->h / SVidHeight);
		outputRect.h = outputSurface->h;
	}
	outputRect.x = (outputSurface->w - outputRect.w) / 2;
	outputRect.y = (outputSurface->h - outputRect.h) / 2;

	host::ClearToBlack(*outputSurface);
	host::BlitIndexedScaled(*SVidSurface, *outputSurface, outputRect);
	RenderPresent();
	return true;
}

} // namespace

bool SVidPlayBegin(const char *filename, int flags)
{
	if ((flags & 0x10000) != 0 || (flags & 0x20000000) != 0) {
		return false;
	}

	SVidLoop = false;
	if ((flags & 0x40000) != 0)
		SVidLoop = true;
	// 0x8 // Non-interlaced
	// 0x200, 0x800 // Upscale video
	// 0x80000 // Center horizontally
	// 0x100000 // Disable video
	// 0x800000 // Edge detection
	// 0x200800 // Clear FB

	SVidHandle = Smacker_Open(OpenAssetAsStream(filename, /*threadsafe=*/true));
	if (!SVidHandle.isValid) {
		return false;
	}

#ifndef NOSOUND
	const bool enableAudio = (flags & 0x1000000) == 0;

	auto audioInfo = Smacker_GetAudioTrackDetails(SVidHandle, 0);
	LogVerbose(LogCategory::Audio, "SVid audio depth={} channels={} rate={}", audioInfo.bitsPerSample, audioInfo.nChannels, audioInfo.sampleRate);

	if (enableAudio && audioInfo.bitsPerSample != 0) {
		sound_stop(); // Stop in-progress music and sound effects

		SVidAudioDepth = audioInfo.bitsPerSample;
		SVidAudioBuffer = std::unique_ptr<int16_t[]> { new int16_t[audioInfo.idealBufferSize] };
		SVidAudioChannels = static_cast<int>(audioInfo.nChannels);
		BeginVideoAudio(static_cast<int>(audioInfo.sampleRate), SVidAudioChannels);
	}
#endif

	SVidFrameLength = 1000000.0 / Smacker_GetFrameRate(SVidHandle);
	Smacker_GetFrameSize(SVidHandle, SVidWidth, SVidHeight);

	// Set the background to black.
	host::ClearToBlack(*GetOutputSurface());

	// The buffer for the frame.
	SVidFrameBuffer = std::unique_ptr<uint8_t[]> { new uint8_t[static_cast<size_t>(SVidWidth * SVidHeight)] };

	// Decode first frame.
	Smacker_GetNextFrame(SVidHandle);
	Smacker_GetFrame(SVidHandle, SVidFrameBuffer.get());

	// Create the surface from the frame buffer data.
	// It will be rendered in `SVidPlayContinue`, called immediately after this function.
	// Subsequents frames will also be copied to this surface.
	SVidSurface = host::CreatePixelBufferFrom(SVidFrameBuffer.get(), static_cast<int>(SVidWidth), static_cast<int>(SVidHeight),
	    static_cast<int>(SVidWidth), host::PixelFormat::Indexed8);
	SVidSurface->palette = &SVidPalette;
	UpdatePalette();

	SVidFrameEnd = host::GetTicks() * 1000.0 + SVidFrameLength;

	return true;
}

bool SVidPlayContinue()
{
	if (Smacker_DidPaletteChange(SVidHandle)) {
		UpdatePalette();
	}

	if (host::GetTicks() * 1000.0 >= SVidFrameEnd) {
		return SVidLoadNextFrame(); // Skip video and audio if the system is to slow
	}

#ifndef NOSOUND
	if (IsVideoAudioActive())
		PushAudio();
#endif

	if (host::GetTicks() * 1000.0 >= SVidFrameEnd) {
		return SVidLoadNextFrame(); // Skip video if the system is to slow
	}

	if (!BlitFrame())
		return false;

	double now = host::GetTicks() * 1000.0;
	if (now < SVidFrameEnd) {
		host::Delay(static_cast<uint32_t>((SVidFrameEnd - now) / 1000.0)); // wait with next frame if the system is too fast
	}

	return SVidLoadNextFrame();
}

void SVidPlayEnd()
{
#ifndef NOSOUND
	EndVideoAudio();
	SVidAudioBuffer = nullptr;
#endif

	if (SVidHandle.isValid)
		Smacker_Close(SVidHandle);

	SVidSurface = nullptr;
	SVidFrameBuffer = nullptr;
}

} // namespace devilution
