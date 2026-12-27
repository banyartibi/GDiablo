// host/keys.hpp (plan item 87): every key code, modifier bit and mouse button equals SDL2's value.
#include "host_test.hpp"

#include <cstdint>

#include <SDL.h>

#include "host/keys.hpp"

using namespace devilution;

#define SAME(ours, sdl) CHECK(static_cast<int32_t>(host::ours) == static_cast<int32_t>(sdl))

HOST_TEST(keys_values_equal_sdl)
{
	SAME(Key::Unknown, SDLK_UNKNOWN);
	SAME(Key::Return, SDLK_RETURN);
	SAME(Key::Escape, SDLK_ESCAPE);
	SAME(Key::Backspace, SDLK_BACKSPACE);
	SAME(Key::Tab, SDLK_TAB);
	SAME(Key::Space, SDLK_SPACE);
	SAME(Key::Exclaim, SDLK_EXCLAIM);
	SAME(Key::QuoteDbl, SDLK_QUOTEDBL);
	SAME(Key::Hash, SDLK_HASH);
	SAME(Key::Percent, SDLK_PERCENT);
	SAME(Key::Dollar, SDLK_DOLLAR);
	SAME(Key::Ampersand, SDLK_AMPERSAND);
	SAME(Key::Quote, SDLK_QUOTE);
	SAME(Key::LeftParen, SDLK_LEFTPAREN);
	SAME(Key::RightParen, SDLK_RIGHTPAREN);
	SAME(Key::Asterisk, SDLK_ASTERISK);
	SAME(Key::Plus, SDLK_PLUS);
	SAME(Key::Comma, SDLK_COMMA);
	SAME(Key::Minus, SDLK_MINUS);
	SAME(Key::Period, SDLK_PERIOD);
	SAME(Key::Slash, SDLK_SLASH);
	SAME(Key::Num0, SDLK_0);
	SAME(Key::Num1, SDLK_1);
	SAME(Key::Num2, SDLK_2);
	SAME(Key::Num3, SDLK_3);
	SAME(Key::Num4, SDLK_4);
	SAME(Key::Num5, SDLK_5);
	SAME(Key::Num6, SDLK_6);
	SAME(Key::Num7, SDLK_7);
	SAME(Key::Num8, SDLK_8);
	SAME(Key::Num9, SDLK_9);
	SAME(Key::Colon, SDLK_COLON);
	SAME(Key::Semicolon, SDLK_SEMICOLON);
	SAME(Key::Less, SDLK_LESS);
	SAME(Key::Equals, SDLK_EQUALS);
	SAME(Key::Greater, SDLK_GREATER);
	SAME(Key::Question, SDLK_QUESTION);
	SAME(Key::At, SDLK_AT);
	SAME(Key::LeftBracket, SDLK_LEFTBRACKET);
	SAME(Key::Backslash, SDLK_BACKSLASH);
	SAME(Key::RightBracket, SDLK_RIGHTBRACKET);
	SAME(Key::Caret, SDLK_CARET);
	SAME(Key::Underscore, SDLK_UNDERSCORE);
	SAME(Key::Backquote, SDLK_BACKQUOTE);
	SAME(Key::A, SDLK_a);
	SAME(Key::B, SDLK_b);
	SAME(Key::C, SDLK_c);
	SAME(Key::D, SDLK_d);
	SAME(Key::E, SDLK_e);
	SAME(Key::F, SDLK_f);
	SAME(Key::G, SDLK_g);
	SAME(Key::H, SDLK_h);
	SAME(Key::I, SDLK_i);
	SAME(Key::J, SDLK_j);
	SAME(Key::K, SDLK_k);
	SAME(Key::L, SDLK_l);
	SAME(Key::M, SDLK_m);
	SAME(Key::N, SDLK_n);
	SAME(Key::O, SDLK_o);
	SAME(Key::P, SDLK_p);
	SAME(Key::Q, SDLK_q);
	SAME(Key::R, SDLK_r);
	SAME(Key::S, SDLK_s);
	SAME(Key::T, SDLK_t);
	SAME(Key::U, SDLK_u);
	SAME(Key::V, SDLK_v);
	SAME(Key::W, SDLK_w);
	SAME(Key::X, SDLK_x);
	SAME(Key::Y, SDLK_y);
	SAME(Key::Z, SDLK_z);
	SAME(Key::CapsLock, SDLK_CAPSLOCK);
	SAME(Key::F1, SDLK_F1);
	SAME(Key::F2, SDLK_F2);
	SAME(Key::F3, SDLK_F3);
	SAME(Key::F4, SDLK_F4);
	SAME(Key::F5, SDLK_F5);
	SAME(Key::F6, SDLK_F6);
	SAME(Key::F7, SDLK_F7);
	SAME(Key::F8, SDLK_F8);
	SAME(Key::F9, SDLK_F9);
	SAME(Key::F10, SDLK_F10);
	SAME(Key::F11, SDLK_F11);
	SAME(Key::F12, SDLK_F12);
	SAME(Key::PrintScreen, SDLK_PRINTSCREEN);
	SAME(Key::ScrollLock, SDLK_SCROLLLOCK);
	SAME(Key::Pause, SDLK_PAUSE);
	SAME(Key::Insert, SDLK_INSERT);
	SAME(Key::Home, SDLK_HOME);
	SAME(Key::PageUp, SDLK_PAGEUP);
	SAME(Key::Delete, SDLK_DELETE);
	SAME(Key::End, SDLK_END);
	SAME(Key::PageDown, SDLK_PAGEDOWN);
	SAME(Key::Right, SDLK_RIGHT);
	SAME(Key::Left, SDLK_LEFT);
	SAME(Key::Down, SDLK_DOWN);
	SAME(Key::Up, SDLK_UP);
	SAME(Key::NumLock, SDLK_NUMLOCKCLEAR);
	SAME(Key::KpDivide, SDLK_KP_DIVIDE);
	SAME(Key::KpMultiply, SDLK_KP_MULTIPLY);
	SAME(Key::KpMinus, SDLK_KP_MINUS);
	SAME(Key::KpPlus, SDLK_KP_PLUS);
	SAME(Key::KpEnter, SDLK_KP_ENTER);
	SAME(Key::Kp1, SDLK_KP_1);
	SAME(Key::Kp2, SDLK_KP_2);
	SAME(Key::Kp3, SDLK_KP_3);
	SAME(Key::Kp4, SDLK_KP_4);
	SAME(Key::Kp5, SDLK_KP_5);
	SAME(Key::Kp6, SDLK_KP_6);
	SAME(Key::Kp7, SDLK_KP_7);
	SAME(Key::Kp8, SDLK_KP_8);
	SAME(Key::Kp9, SDLK_KP_9);
	SAME(Key::Kp0, SDLK_KP_0);
	SAME(Key::KpPeriod, SDLK_KP_PERIOD);
	SAME(Key::Menu, SDLK_APPLICATION);
	SAME(Key::KpEquals, SDLK_KP_EQUALS);
	SAME(Key::F13, SDLK_F13);
	SAME(Key::F14, SDLK_F14);
	SAME(Key::F15, SDLK_F15);
	SAME(Key::F16, SDLK_F16);
	SAME(Key::F17, SDLK_F17);
	SAME(Key::F18, SDLK_F18);
	SAME(Key::F19, SDLK_F19);
	SAME(Key::F20, SDLK_F20);
	SAME(Key::F21, SDLK_F21);
	SAME(Key::F22, SDLK_F22);
	SAME(Key::F23, SDLK_F23);
	SAME(Key::F24, SDLK_F24);
	SAME(Key::KpComma, SDLK_KP_COMMA);
	SAME(Key::LeftCtrl, SDLK_LCTRL);
	SAME(Key::LeftShift, SDLK_LSHIFT);
	SAME(Key::LeftAlt, SDLK_LALT);
	SAME(Key::LeftMeta, SDLK_LGUI);
	SAME(Key::RightCtrl, SDLK_RCTRL);
	SAME(Key::RightShift, SDLK_RSHIFT);
	SAME(Key::RightAlt, SDLK_RALT);
	SAME(Key::RightMeta, SDLK_RGUI);
}

HOST_TEST(key_modifiers_equal_sdl)
{
	SAME(KeyMod::None, KMOD_NONE);
	SAME(KeyMod::LeftShift, KMOD_LSHIFT);
	SAME(KeyMod::RightShift, KMOD_RSHIFT);
	SAME(KeyMod::LeftCtrl, KMOD_LCTRL);
	SAME(KeyMod::RightCtrl, KMOD_RCTRL);
	SAME(KeyMod::LeftAlt, KMOD_LALT);
	SAME(KeyMod::RightAlt, KMOD_RALT);
	SAME(KeyMod::LeftMeta, KMOD_LGUI);
	SAME(KeyMod::RightMeta, KMOD_RGUI);
	SAME(KeyMod::NumLock, KMOD_NUM);
	SAME(KeyMod::CapsLock, KMOD_CAPS);
	SAME(KeyMod::Mode, KMOD_MODE);
	SAME(KeyMod::ScrollLock, KMOD_SCROLL);
	SAME(KeyMod::Ctrl, KMOD_CTRL);
	SAME(KeyMod::Shift, KMOD_SHIFT);
	SAME(KeyMod::Alt, KMOD_ALT);
	SAME(KeyMod::Meta, KMOD_GUI);
}

HOST_TEST(mouse_buttons_equal_sdl)
{
	SAME(MouseButton::Left, SDL_BUTTON_LEFT);
	SAME(MouseButton::Middle, SDL_BUTTON_MIDDLE);
	SAME(MouseButton::Right, SDL_BUTTON_RIGHT);
	SAME(MouseButton::X1, SDL_BUTTON_X1);
	SAME(MouseButton::X2, SDL_BUTTON_X2);
}
