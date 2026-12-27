// DiabloUI/text_input.cpp: which keys the engine's text fields (gold amount, chat, hero name) take for themselves.
#include "host_test.hpp"

#include <string>

#include "DiabloUI/text_input.hpp"
#include "host/event_queue.hpp"
#include "host/events.hpp"
#include "host/keys.hpp"

namespace devilution {
bool gbGodotBridgeActive = true; // engine/render_bridge.cpp's, not linked here
}

using namespace devilution;

namespace {

host::Event KeyDown(int32_t key, int32_t character = 0)
{
	return host::MakeKeyEvent(static_cast<uint32_t>(key), 1, character, 0);
}

struct GoldField {
	char buffer[32] = "";
	TextInputCursorState cursor {};
	NumberInputState state { NumberInputState::Options { TextInputState::Options { buffer, &cursor, 10 }, 0, 5000 } };
};

struct ChatField {
	char buffer[64] = "";
	TextInputCursorState cursor {};
	TextInputState state { TextInputState::Options { buffer, &cursor, 60 } };
};

} // namespace

HOST_TEST(text_input_takes_typed_characters)
{
	GoldField gold;
	CHECK(HandleNumberInputEvent(KeyDown(host::Key::Kp1 + 2, '3'), gold.state));
	CHECK(HandleNumberInputEvent(KeyDown('7', '7'), gold.state));
	CHECK(gold.state.value() == 37);

	ChatField chat;
	CHECK(HandleTextInputEvent(KeyDown('a', 'a'), chat.state));
	CHECK(HandleTextInputEvent(KeyDown(0x0151, 0x0151), chat.state)); // o with double acute
	CHECK(std::string(chat.state.value()) == "a\xC5\x91");
}

HOST_TEST(text_input_leaves_keys_without_a_character)
{
	// Enter on the keypad confirms like Enter; the others are the game's too.
	for (const int32_t key : { host::Key::Return, host::Key::KpEnter, host::Key::Escape, host::Key::Up, host::Key::F1 }) {
		GoldField gold;
		CHECK(!HandleNumberInputEvent(KeyDown(key), gold.state));
		ChatField chat;
		CHECK(!HandleTextInputEvent(KeyDown(key), chat.state));
		CHECK(chat.state.value().empty());
	}
}
