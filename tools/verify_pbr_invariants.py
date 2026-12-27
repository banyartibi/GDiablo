#!/usr/bin/env python3
"""
Engine-pictures-only gate for the game view (Rules #1 and #2).

Reads the source of godot_d1_3d/scripts/native_25d_view.gd (standard library only) and checks:
  1. get_piece_texture() takes the engine's own lit picture of the piece
     (diablo_bridge.get_dungeon_piece_lit_texture(piece_id)).
  2. get_special_texture() returns null unless has_special_pieces() (first statement), and
     rebuild_dungeon_tiles() builds special sprites only under
     "special_id > 0 and has_special_pieces()"; has_special_pieces() begins by saying no to Town
     and names no other kinds than Cathedral (1), Catacombs (2) and Crypt (6).
  3. The view reads no picture from a file: no Image.load_from_file, no Image.load(, no
     FileAccess.open( for reading, and no load()/preload() of res://assets/ except the allow list.

Comment lines are ignored. check(source) is a pure function that returns the list of faults.

  python3 tools/verify_pbr_invariants.py              # check the real source
  python3 tools/verify_pbr_invariants.py --self-test  # prove the gate catches two broken copies

Exit code 0 = every check holds, 1 = a fault (or the file is missing).
"""

import re
import sys
from pathlib import Path

VIEW = Path(__file__).resolve().parent.parent / "godot_d1_3d" / "scripts" / "native_25d_view.gd"

CHECK_NAMES = (
    "piece is the engine's own picture",
    "specials only in Cathedral, Catacombs and Crypt",
    "no picture read from a file",
)

# The only res://assets/ files the view loads today (fonts and HUD art made for this project).
ALLOWED_ASSETS = (
    "res://assets/fonts/Cinzel.ttf",
    "res://assets/hud/loot_beam_gradient.png",
    "res://assets/hud/loot_flare_disc.png",
)


def _strip_comment(line: str) -> str:
    """Drop a '#' comment from one GDScript line, leaving '#' inside a string alone."""
    quote = ""
    for i, ch in enumerate(line):
        if quote:
            if ch == quote and line[i - 1] != "\\":
                quote = ""
        elif ch in "\"'":
            quote = ch
        elif ch == "#":
            return line[:i]
    return line


def _code_lines(source: str) -> list[str]:
    return [_strip_comment(l).rstrip() for l in source.splitlines()]


def _body(lines: list[str], name: str) -> list[str] | None:
    """Lines of func <name> (without the header): up to the next unindented line."""
    head = re.compile(r"^(static\s+)?func\s+" + re.escape(name) + r"\s*\(")
    for i, line in enumerate(lines):
        if head.match(line):
            out = []
            for l in lines[i + 1:]:
                if l.strip() and not l[0].isspace():
                    break
                if l.strip():
                    out.append(l)
            return out
    return None


def check(source: str) -> list[str]:
    """Return the faults found in the view source (an empty list = clean)."""
    faults: list[str] = []
    lines = _code_lines(source)

    # 1. A piece is the engine's own picture.
    body = _body(lines, "get_piece_texture")
    if body is None:
        faults.append("get_piece_texture() not found")
    elif not any("diablo_bridge.get_dungeon_piece_lit_texture(piece_id)" in l for l in body):
        faults.append("get_piece_texture() does not take diablo_bridge.get_dungeon_piece_lit_texture(piece_id)")

    # 2. Specials only in Cathedral, Catacombs and Crypt, never in Town.
    body = _body(lines, "get_special_texture")
    if body is None:
        faults.append("get_special_texture() not found")
    elif len(body) < 2 or body[0].strip() != "if not has_special_pieces():" or body[1].strip() != "return null":
        faults.append("get_special_texture() must start with 'if not has_special_pieces(): return null'")
    body = _body(lines, "rebuild_dungeon_tiles")
    if body is None:
        faults.append("rebuild_dungeon_tiles() not found")
    elif not any("special_id > 0 and has_special_pieces()" in l for l in body):
        faults.append("rebuild_dungeon_tiles() lacks the condition 'special_id > 0 and has_special_pieces()'")
    body = _body(lines, "has_special_pieces")
    if body is None:
        faults.append("has_special_pieces() not found")
    elif len(body) < 2 or body[0].strip() != "if last_level_idx <= 0:" or body[1].strip() != "return false":
        faults.append("has_special_pieces() must start with 'if last_level_idx <= 0: return false' (Town)")
    elif body[-1].strip() != "return kind in [1, 2, 6]":
        faults.append("has_special_pieces() must end with 'return kind in [1, 2, 6]'")

    # 3. No picture read from a file.
    for n, l in enumerate(lines, 1):
        if "Image.load_from_file" in l:
            faults.append(f"line {n}: Image.load_from_file (the view reads no picture from a file)")
        if re.search(r"\bImage\.load\(", l):
            faults.append(f"line {n}: Image.load( (the view reads no picture from a file)")
        if "FileAccess.open(" in l and "FileAccess.WRITE" not in l:
            faults.append(f"line {n}: FileAccess.open( for reading (the view reads no file)")
        for m in re.finditer(r"\b(?:pre)?load\(\s*\"(res://assets/[^\"]*)\"", l):
            if m.group(1) not in ALLOWED_ASSETS:
                faults.append(f"line {n}: loads {m.group(1)} (not on the allow list)")
    return faults


def self_test() -> int:
    if not VIEW.is_file():
        print(f"FAIL: {VIEW} is missing")
        return 1
    original = VIEW.read_text(encoding="utf-8")
    ok = True

    faults = check(original)
    if faults:
        ok = False
        print("FAIL self-test: the real source is not clean:")
        for f in faults:
            print("    " + f)
    else:
        print("OK   self-test: the real source is clean")

    # (a) get_special_texture() without its guard.
    guard = re.compile(r"(func get_special_texture\([^)]*\)[^\n]*\n)[ \t]+if not has_special_pieces\(\):\n[ \t]+return null\n")
    broken_a = guard.sub(r"\1", original, count=1)
    # (b) a piece read from a file.
    marker = "diablo_bridge.get_dungeon_piece_lit_texture(piece_id)"
    broken_b = original.replace(
        marker, 'Image.load_from_file("res://assets/dungeon_pbr_town_4x/albedo/piece_1.png")', 1)

    # (c) Town gets them.
    broken_c = original.replace("	if last_level_idx <= 0:\n		return false\n", "", 1)

    cases = (
        ("(a) no guard", broken_a, "get_special_texture"),
        ("(b) piece read from a file", broken_b, "load_from_file"),
        ("(c) specials in Town", broken_c, "has_special_pieces"),
    )
    for name, broken, expect in cases:
        if broken == original:
            ok = False
            print(f"FAIL self-test {name}: the broken copy does not differ from the original")
            continue
        found = check(broken)
        if any(expect in f for f in found):
            print(f"OK   self-test {name}: reported ({len(found)} fault(s))")
        else:
            ok = False
            print(f"FAIL self-test {name}: not reported; faults were {found}")
    return 0 if ok else 1


def main(argv: list[str]) -> int:
    if "--self-test" in argv:
        return self_test()
    if not VIEW.is_file():
        print(f"FAIL: {VIEW} is missing")
        return 1
    faults = check(VIEW.read_text(encoding="utf-8"))
    # One line per check: a fault belongs to the check named by its wording.
    groups = (
        (CHECK_NAMES[0], ("get_piece_texture",)),
        (CHECK_NAMES[1], ("get_special_texture", "rebuild_dungeon_tiles", "has_special_pieces")),
        (CHECK_NAMES[2], ("line ",)),
    )
    for name, keys in groups:
        mine = [f for f in faults if any(k in f for k in keys)]
        print(("OK   " if not mine else "FAIL ") + name)
        for f in mine:
            print("       " + f)
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
