/**
 * @file host/keys.hpp
 *
 * Key codes, modifier bits and mouse buttons of the SDL-free core (plan item 87). The values are SDL2's, on purpose:
 * key bindings in diablo.ini and the Godot front end use them, so they must not change
 * (tools/host_tests/test_keys.cpp compares every name with SDL).
 */
#pragma once

#include <cstdint>

namespace devilution::host {

using KeyCode = int32_t;

/** A key without a character: its scancode with bit 30 set. */
constexpr int32_t FromScancode(int32_t scancode)
{
	return scancode | (1 << 30);
}

/** True for the keys FromScancode() makes: arrows, function keys, the keypad and so on. They type nothing. */
constexpr bool IsScancodeKey(int32_t key)
{
	return (key & (1 << 30)) != 0;
}

/** Key codes: ASCII for printable keys, FromScancode() for the rest. */
namespace Key {
enum : int32_t {
	Unknown = 0,
	Return = '\r',
	Escape = '\x1B',
	Backspace = '\b',
	Tab = '\t',
	Space = ' ',
	Exclaim = '!',
	QuoteDbl = '"',
	Hash = '#',
	Percent = '%',
	Dollar = '$',
	Ampersand = '&',
	Quote = '\'',
	LeftParen = '(',
	RightParen = ')',
	Asterisk = '*',
	Plus = '+',
	Comma = ',',
	Minus = '-',
	Period = '.',
	Slash = '/',
	Num0 = '0',
	Num1 = '1',
	Num2 = '2',
	Num3 = '3',
	Num4 = '4',
	Num5 = '5',
	Num6 = '6',
	Num7 = '7',
	Num8 = '8',
	Num9 = '9',
	Colon = ':',
	Semicolon = ';',
	Less = '<',
	Equals = '=',
	Greater = '>',
	Question = '?',
	At = '@',
	LeftBracket = '[',
	Backslash = '\\',
	RightBracket = ']',
	Caret = '^',
	Underscore = '_',
	Backquote = '`',
	A = 'a',
	B = 'b',
	C = 'c',
	D = 'd',
	E = 'e',
	F = 'f',
	G = 'g',
	H = 'h',
	I = 'i',
	J = 'j',
	K = 'k',
	L = 'l',
	M = 'm',
	N = 'n',
	O = 'o',
	P = 'p',
	Q = 'q',
	R = 'r',
	S = 's',
	T = 't',
	U = 'u',
	V = 'v',
	W = 'w',
	X = 'x',
	Y = 'y',
	Z = 'z',
	CapsLock = FromScancode(57),
	F1 = FromScancode(58),
	F2 = FromScancode(59),
	F3 = FromScancode(60),
	F4 = FromScancode(61),
	F5 = FromScancode(62),
	F6 = FromScancode(63),
	F7 = FromScancode(64),
	F8 = FromScancode(65),
	F9 = FromScancode(66),
	F10 = FromScancode(67),
	F11 = FromScancode(68),
	F12 = FromScancode(69),
	PrintScreen = FromScancode(70),
	ScrollLock = FromScancode(71),
	Pause = FromScancode(72),
	Insert = FromScancode(73),
	Home = FromScancode(74),
	PageUp = FromScancode(75),
	Delete = 127,
	End = FromScancode(77),
	PageDown = FromScancode(78),
	Right = FromScancode(79),
	Left = FromScancode(80),
	Down = FromScancode(81),
	Up = FromScancode(82),
	NumLock = FromScancode(83),
	KpDivide = FromScancode(84),
	KpMultiply = FromScancode(85),
	KpMinus = FromScancode(86),
	KpPlus = FromScancode(87),
	KpEnter = FromScancode(88),
	Kp1 = FromScancode(89),
	Kp2 = FromScancode(90),
	Kp3 = FromScancode(91),
	Kp4 = FromScancode(92),
	Kp5 = FromScancode(93),
	Kp6 = FromScancode(94),
	Kp7 = FromScancode(95),
	Kp8 = FromScancode(96),
	Kp9 = FromScancode(97),
	Kp0 = FromScancode(98),
	KpPeriod = FromScancode(99),
	Menu = FromScancode(101),
	KpEquals = FromScancode(103),
	F13 = FromScancode(104),
	F14 = FromScancode(105),
	F15 = FromScancode(106),
	F16 = FromScancode(107),
	F17 = FromScancode(108),
	F18 = FromScancode(109),
	F19 = FromScancode(110),
	F20 = FromScancode(111),
	F21 = FromScancode(112),
	F22 = FromScancode(113),
	F23 = FromScancode(114),
	F24 = FromScancode(115),
	KpComma = FromScancode(133),
	LeftCtrl = FromScancode(224),
	LeftShift = FromScancode(225),
	LeftAlt = FromScancode(226),
	LeftMeta = FromScancode(227),
	RightCtrl = FromScancode(228),
	RightShift = FromScancode(229),
	RightAlt = FromScancode(230),
	RightMeta = FromScancode(231),
};
} // namespace Key

/** Modifier bits of a key event. */
namespace KeyMod {
enum : uint16_t {
	None = 0x0000,
	LeftShift = 0x0001,
	RightShift = 0x0002,
	LeftCtrl = 0x0040,
	RightCtrl = 0x0080,
	LeftAlt = 0x0100,
	RightAlt = 0x0200,
	LeftMeta = 0x0400,
	RightMeta = 0x0800,
	NumLock = 0x1000,
	CapsLock = 0x2000,
	Mode = 0x4000,
	ScrollLock = 0x8000,
	Ctrl = LeftCtrl | RightCtrl,
	Shift = LeftShift | RightShift,
	Alt = LeftAlt | RightAlt,
	Meta = LeftMeta | RightMeta,
};
} // namespace KeyMod

/** Mouse button numbers of a button event. */
namespace MouseButton {
enum : uint8_t {
	Left = 1,
	Middle = 2,
	Right = 3,
	X1 = 4,
	X2 = 5,
};
} // namespace MouseButton

} // namespace devilution::host
