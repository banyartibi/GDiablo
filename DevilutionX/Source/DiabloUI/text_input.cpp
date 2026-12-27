#include "DiabloUI/text_input.hpp"

#include <string>

#include <function_ref.hpp>


#include "host/event_queue.hpp"
#include "host/events.hpp"
#include "utils/parse_int.hpp"
#include "utils/stdcompat/string_view.hpp"
#include "utils/str_cat.hpp"
#include "engine/render_bridge.hpp"

namespace devilution {

namespace {

/** What Ctrl+C and Ctrl+X took, for Ctrl+V in the engine's own text fields. */
std::string Clipboard;

bool HandleInputEvent(const host::Event &event, TextInputState &state,
    tl::function_ref<bool(string_view)> typeFn,
    [[maybe_unused]] tl::function_ref<bool(string_view)> assignFn)
{
	const auto modState = host::GetModState();
	const bool isCtrl = (modState & host::KeyMod::Ctrl) != 0;
	const bool isAlt = (modState & host::KeyMod::Alt) != 0;
	const bool isShift = (modState & host::KeyMod::Shift) != 0;
	switch (event.type) {
	case host::EventType::KeyDown: {
		switch (event.key.keysym.sym) {
		case host::Key::A:
			if (isCtrl) {
				state.setCursorToStart();
				state.setSelectCursorToEnd();
				return true;
			}
			break;
		case host::Key::C:
			if (isCtrl) {
				Clipboard = std::string { state.selectedText() };
				return true;
			}
			break;
		case host::Key::X:
			if (isCtrl) {
				Clipboard = std::string { state.selectedText() };
				state.eraseSelection();
				return true;
			}
			break;
		case host::Key::V:
			if (isCtrl) {
				if (!Clipboard.empty())
					typeFn(Clipboard);
				return true;
			}
			break;
		case host::Key::Backspace:
			state.backspace(/*word=*/isCtrl || isAlt);
			return true;
		case host::Key::Delete:
			state.del(/*word=*/isCtrl || isAlt);
			return true;
		case host::Key::Left:
			isShift ? state.moveSelectCursorLeft(/*word=*/isCtrl || isAlt) : state.moveCursorLeft(/*word=*/isCtrl || isAlt);
			return true;
		case host::Key::Right:
			isShift ? state.moveSelectCursorRight(/*word=*/isCtrl || isAlt) : state.moveCursorRight(/*word=*/isCtrl || isAlt);
			return true;
		case host::Key::Home:
			isShift ? state.setSelectCursorToStart() : state.setCursorToStart();
			return true;
		case host::Key::End:
			isShift ? state.setSelectCursorToEnd() : state.setCursorToEnd();
			return true;
		default:
			break;
		}
		if (gbGodotBridgeActive) {
			if (!isCtrl && !isAlt && event.key.keysym.sym >= host::Key::Space && !host::IsScancodeKey(event.key.keysym.sym)) {
				std::string utf8;
				AppendUtf8(static_cast<uint32_t>(event.key.keysym.sym), utf8);
				if (!utf8.empty()) {
					if (isShift && utf8.size() == 1 && utf8[0] >= 'a' && utf8[0] <= 'z') {
						utf8[0] = static_cast<char>(utf8[0] - 'a' + 'A');
					}
					typeFn(utf8);
					return true;
				}
			}
		}
		// Mark events that will also trigger TextInput as handled.
		return !isCtrl && !isAlt
		    && event.key.keysym.sym >= host::Key::Space && event.key.keysym.sym <= host::Key::Z;
	} break;
	case host::EventType::TextInput:
		typeFn(event.text.text);
		return true;
	default:
		return false;
	}
	return false;
}

} // namespace

bool HandleTextInputEvent(const host::Event &event, TextInputState &state)
{
	return HandleInputEvent(
	    event, state, [&](string_view str) {
				state.type(str);
				return true; },
	    [&](string_view str) {
		    state.assign(str);
		    return true;
	    });
}

[[nodiscard]] int NumberInputState::value(int defaultValue) const
{
	return ParseInt<int>(textInput_.value()).value_or(defaultValue);
}

std::string NumberInputState::filterStr(string_view str, bool allowMinus)
{
	std::string result;
	if (allowMinus && !str.empty() && str[0] == '-') {
		str.remove_prefix(1);
		result += '-';
	}
	for (const char c : str) {
		if (c >= '0' && c <= '9') {
			result += c;
		}
	}
	return result;
}

void NumberInputState::type(string_view str)
{
	const std::string filtered = filterStr(
	    str, /*allowMinus=*/min_ < 0 && textInput_.cursorPosition() == 0);
	if (filtered.empty())
		return;
	textInput_.type(filtered);
	enforceRange();
}

void NumberInputState::assign(string_view str)
{
	const std::string filtered = filterStr(str, /*allowMinus=*/min_ < 0);
	if (filtered.empty()) {
		textInput_.clear();
		return;
	}
	textInput_.assign(filtered);
	enforceRange();
}

void NumberInputState::enforceRange()
{
	if (textInput_.empty())
		return;
	ParseIntResult<int> parsed = ParseInt<int>(textInput_.value());
	if (parsed.has_value()) {
		if (*parsed > max_) {
			textInput_.assign(StrCat(max_));
		} else if (*parsed < min_) {
			textInput_.assign(StrCat(min_));
		}
	}
}

bool HandleNumberInputEvent(const host::Event &event, NumberInputState &state)
{
	return HandleInputEvent(
	    event, state.textInput(), [&](string_view str) {
				state.type(str);
				return true; },
	    [&](string_view str) {
		    state.assign(str);
		    return true;
	    });
}

} // namespace devilution
