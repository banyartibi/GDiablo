/**
 * @file movie.cpp
 *
 * Implementation of video playback.
 */

#include <cstdint>

#include "controls/plrctrls.h"
#include "diablo.h"
#include "effects.h"
#include "engine/backbuffer_state.hpp"
#include "engine/events.hpp"
#include "engine/render_bridge.hpp"
#include "engine/sound.h"
#include "host/events.hpp"
#include "hwcursor.hpp"
#include "qol/itemlabels.h"
#include "storm/storm_svid.h"
#include "utils/display.h"

namespace devilution {

/** Should the movie continue playing. */
std::atomic<bool> movie_playing;
/** Should the movie play in a loop. */
bool loop_movie;

void play_movie(const char *pszMovie, bool userCanClose)
{
	const ScopedBridgeStateRelease bridgeRelease;

	movie_playing = true;

	sound_disable_music(true);
	stream_stop();
	HighlightKeyPressed(false); // the loop below takes the key's release for itself, and the labels would stay on

	if (IsHardwareCursorEnabled() && ControlDevice == ControlTypes::KeyboardAndMouse) {
		SetHardwareCursorVisible(false);
	}

	if (SVidPlayBegin(pszMovie, loop_movie ? 0x100C0808 : 0x10280808)) {
		host::Event event;
		uint16_t modState;
		while (movie_playing) {
			while (movie_playing && FetchMessage(&event, &modState)) {
				if (userCanClose) {
					for (ControllerButtonEvent ctrlEvent : ToControllerButtonEvents(event)) {
						if (!SkipsMovie(ctrlEvent))
							continue;
						movie_playing = false;
						break;
					}
				}
				switch (event.type) {
				case host::EventType::KeyDown:
				case host::EventType::MouseButtonUp:
					if (userCanClose || (event.type == host::EventType::KeyDown && event.key.keysym.sym == host::Key::Escape))
						movie_playing = false;
					break;
				case host::EventType::Window:
					if (event.window.event == host::WindowEvent::FocusLost)
						diablo_focus_pause();
					else if (event.window.event == host::WindowEvent::FocusGained)
						diablo_focus_unpause();
					break;
				case host::EventType::Quit:
					SVidPlayEnd();
					diablo_quit(0);
				}
			}
			if (!SVidPlayContinue())
				break;
		}
		SVidPlayEnd();
	}

	sound_disable_music(false);

	movie_playing = false;

	InitBackbufferState();
}

void PlayInGameMovie(const char *pszMovie)
{
	PaletteFadeOut(8);
	play_movie(pszMovie, false);
	ClearScreenBuffer();
	RedrawEverything();
	scrollrt_draw_game_screen();
	PaletteFadeIn(8);
	RedrawEverything();
}

} // namespace devilution
