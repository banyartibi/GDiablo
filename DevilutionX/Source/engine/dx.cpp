/**
 * @file dx.cpp
 *
 * Implementation of functions setting up the graphics pipeline.
 */
#include "engine/dx.h"

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <memory>

#include "controls/plrctrls.h"
#include "engine.h"
#include "host/frame_beat.hpp"
#include "host/time.hpp"
#include "options.h"
#include "utils/display.h"
#include "utils/log.hpp"
#include "engine/render_bridge.hpp"

namespace devilution {

int refreshDelay = 1000000 / 60;

/** Currently active palette */
std::unique_ptr<host::Palette> Palette;

/** 8-bit surface that we render to */
host::PixelBuffer *PalSurface;
namespace {
host::PixelBufferPtr PinnedPalSurface;
} // namespace

namespace {

/**
 * @brief Paces the engine loop: nothing else slows it down, since Godot draws the exported picture on its own thread.
 */
void LimitFrameRate()
{
	using Clock = std::chrono::steady_clock;
	// With no frame rate control the loop ran at about 500 frames per second, held back by SDL's present
	// (measured 2026-12-22); this keeps that rate without the work.
	constexpr int UncontrolledFrameDelay = 2000;
	const bool controlled = *sgOptions.Graphics.frameRateControl != FrameRateControl::None;
	const std::chrono::microseconds frame { controlled ? refreshDelay : UncontrolledFrameDelay };

	static Clock::time_point nextFrame;
	host::DelayUntil(nextFrame);
	nextFrame = std::max(nextFrame + frame, Clock::now());
}

/**
 * @brief Waits for the moment in which Godot's frame has read all it wants. False when Godot draws no frames.
 *
 * On a clock of its own the engine often made its step while a frame was reading, and the frame stood still until the
 * step was done (plan item 88: up to 2.4 ms on the PC, a multiple of that on a phone).
 */
bool WaitForGodotFrame()
{
	using Clock = std::chrono::steady_clock;
	constexpr std::chrono::milliseconds Shortest { 4 }; // Godot without a limit draws many hundred frames a second
	constexpr std::chrono::milliseconds Longest { 40 }; // a frame at 30 a second, and less than a game step
	constexpr std::chrono::milliseconds Gone { 200 };

	host::FrameBeat &godot = GodotFrames();
	if (!godot.Beats(Gone))
		return false;
	static Clock::time_point last;
	host::DelayUntil(last + Shortest);
	godot.WaitForNext(Longest);
	last = Clock::now();
	return true;
}

} // namespace

void dx_init()
{
	palette_init();
	CreateBackBuffer();
}

Surface GlobalBackBuffer()
{
	return Surface(PalSurface, MakeRect(0, 0, gnScreenWidth, gnScreenHeight));
}

void dx_cleanup()
{
	PalSurface = nullptr;
	PinnedPalSurface = nullptr;
	Palette = nullptr;
}

void CreateBackBuffer()
{
	PinnedPalSurface = host::CreatePixelBuffer(gnScreenWidth, gnScreenHeight, host::PixelFormat::Indexed8);
	PalSurface = PinnedPalSurface.get();
	PalSurface->palette = Palette.get();
}

void InitPalette()
{
	Palette = std::make_unique<host::Palette>();
	// White until the first palette is loaded.
	Palette->colors.fill({ 255, 255, 255, 255 });
}

void BltFast(const host::Rect *srcRect, const host::Rect *dstRect)
{
	if (HeadlessMode)
		return;
	host::BlitIndexed(*PalSurface, srcRect, *GetOutputSurface(), dstRect);
}

void RenderPresent()
{
	if (HeadlessMode)
		return;

	ExportGodotFrame(GetOutputSurface());
	LimitFrameRate();
}

void PresentGameFrame()
{
	if (HeadlessMode)
		return;

	ExportGodotFrame(GetOutputSurface());
	if (!WaitForGodotFrame())
		LimitFrameRate();
}

} // namespace devilution
