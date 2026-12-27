#!/usr/bin/env python3
"""Per-file inventory of SDL use in the in-process core and the GDExtension (SDL-free core, plan item 87).

Prints a markdown table, one row per file that names SDL, most uses first:
| file | uses | kinds | compiled | what for |
"kinds" counts each use by area (keyboard, events, surface, ...). "compiled" says whether the GDExtension build
compiles the file: a .cpp is compiled when DevilutionX/build/build.ninja has an object rule for it (the list
godot_d1_extension/CMakeLists.txt links); a header is "header"; the extension's own sources are always compiled.
The "what for" column is left empty to be filled by hand.

    tools/sdl_inventory.py [-o docs/superpowers/plans/2026-12-21-sdl-inventory.md]

It ends with "Live surface operations": every call of an SDL surface, palette or pixel-format function in a
compiled file or a header, with file:line and the source line. That list is the specification of host/image.
"""

from __future__ import annotations

import argparse
import re
import sys
from collections import Counter
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
ROOTS = [REPO / "DevilutionX" / "Source", REPO / "godot_d1_extension" / "src"]
NINJA = REPO / "DevilutionX" / "build" / "build.ninja"
SYMBOL = re.compile(r"\b(?:SDL_[A-Za-z0-9_]+|SDLK_[A-Za-z0-9_]+|KMOD_[A-Z_]+|IMG_[A-Za-z_]+|Aulib\b|[US]int(?:8|16|32|64)\b)")

# Checked in order; the first match decides the kind.
KINDS: list[tuple[str, re.Pattern[str]]] = [
    ("integer", re.compile(r"^[US]int(8|16|32|64)$|^SDL_(TRUE|FALSE|bool)$")),
    ("byteorder", re.compile(r"^SDL_(Swap|BYTEORDER|BIG_ENDIAN|LIL_ENDIAN|Read[LB]E|Write[LB]E)")),
    ("keyboard", re.compile(r"^SDLK_|^KMOD_|^SDL_(Keycode|Scancode|SCANCODE|Keymod|GetModState|SetModState|Keysym|KEYDOWN|KEYUP|TEXTINPUT|TEXTEDITING|StartTextInput|StopTextInput|IsTextInputActive|SetTextInputRect|GetKeyName|GetKeyFromName|GetKeyboardState|GetKeyboardFocus)")),
    ("mouse", re.compile(r"^SDL_(MOUSE|BUTTON|GetMouse|WarpMouse|ShowCursor|SetRelativeMouse|SetCursor|CreateCursor|FreeCursor|CreateColorCursor|CreateSystemCursor|Cursor|SYSTEM_CURSOR|GetRelativeMouse|CaptureMouse)")),
    ("touch", re.compile(r"^SDL_(TOUCH|FINGER|Finger|Touch|GetTouch|GetNumTouch)")),
    ("gamepad", re.compile(r"^SDL_(GameController|CONTROLLER|Joystick|JOY|HAT|NumJoysticks|IsGameController|Haptic|INIT_GAMECONTROLLER|INIT_JOYSTICK)")),
    ("events", re.compile(r"^SDL_(Event|PollEvent|PushEvent|WaitEvent|QUIT|USEREVENT|RegisterEvents|WINDOWEVENT|PeepEvents|FlushEvent|PumpEvents|APP_|SYSWM|EventState|PRESSED|RELEASED|QuitEvent|UserEvent)")),
    ("surface", re.compile(r"^SDL_(Surface|CreateRGBSurface|FreeSurface|BlitSurface|BlitScaled|LockSurface|UnlockSurface|FillRect|SetSurface|GetSurface|ConvertSurface|Palette|Color|SetPalette|AllocPalette|FreePalette|PIXELFORMAT|PixelFormat|MapRGB|LowerBlit|SoftStretch|MUSTLOCK|SetColorKey|GetColorKey|SWSURFACE|AllocFormat|FreeFormat|GetRGB|UpperBlit|SetClipRect|GetClipRect|BITSPERPIXEL|BYTESPERPIXEL|ISPIXELFORMAT|DuplicateSurface|SIMD|PREALLOC|DONTFREE|RLEACCEL|BlendMode|BLENDMODE|SetSurfaceBlendMode|ConvertPixels|PixelFormatEnumToMasks|MasksToPixelFormatEnum)")),
    ("rect", re.compile(r"^SDL_(Rect|Point|FRect|FPoint|IntersectRect|HasIntersection|UnionRect|EnclosePoints|PointInRect|RectEmpty|RectEquals)")),
    ("window/render", re.compile(r"^SDL_(Window|CreateWindow|DestroyWindow|GetWindow|SetWindow|Renderer|CreateRenderer|DestroyRenderer|Render|Texture|CreateTexture|DestroyTexture|UpdateTexture|LockTexture|UnlockTexture|QueryTexture|SetTexture|DisplayMode|GetDisplay|GetCurrentDisplay|WINDOW|RENDERER|TEXTURE|GL_|ShowWindow|HideWindow|MinimizeWindow|MaximizeWindow|RestoreWindow|RaiseWindow|GetDesktopDisplayMode|GetNumVideoDisplays|GetClosestDisplayMode|VideoInit|GetVideoDriver|DisableScreenSaver|EnableScreenSaver|GetNumDisplayModes|Vulkan_|SetHint|HINT|GetHint|WINDOWPOS)")),
    ("files", re.compile(r"^SDL_(RWops|RWFromFile|RWFromMem|RWFromConstMem|RWFromFP|RWread|RWwrite|RWseek|RWtell|RWclose|RWsize|AllocRW|FreeRW|RW_SEEK|RW_)|^SDL_(GetPrefPath|GetBasePath)$")),
    ("time", re.compile(r"^SDL_(GetTicks|Delay|GetPerformance|TICKS|AddTimer|RemoveTimer|TimerID)")),
    ("threads", re.compile(r"^SDL_(Thread|CreateThread|WaitThread|DetachThread|mutex|CreateMutex|DestroyMutex|LockMutex|UnlockMutex|TryLockMutex|cond|CreateCond|CondWait|CondSignal|DestroyCond|sem|SemWait|SemPost|CreateSemaphore|DestroySemaphore|ThreadID|threadID|GetThreadID|ThreadFunction|atomic|AtomicGet|AtomicSet|AtomicAdd|AtomicIncRef|AtomicDecRef|MUTEX)")),
    ("log/errors", re.compile(r"^SDL_(Log|LOG|ShowSimpleMessageBox|ShowMessageBox|MESSAGEBOX|MessageBox|GetError|SetError|ClearError|OutOfMemory|assert|Assert|TriggerBreakpoint)")),
    ("audio", re.compile(r"^SDL_(Audio|AUDIO|OpenAudio|PauseAudio|CloseAudio|LockAudio|UnlockAudio|MixAudio|INIT_AUDIO|GetNumAudio|GetAudio|QueueAudio|DequeueAudio)|^Aulib$")),
    ("png", re.compile(r"^IMG_")),
    ("init/version", re.compile(r"^SDL_(Init|INIT|Quit|InitSubSystem|QuitSubSystem|WasInit|SetMainReady|main|VERSION|version|GetVersion|GetRevision|COMPILEDVERSION|MAJOR|MINOR|PATCH|GetPlatform)")),
    ("stdlib/misc", re.compile(r"^SDL_")),
]


def kind_of(symbol: str) -> str:
    for name, pattern in KINDS:
        if pattern.search(symbol):
            return name
    return "stdlib/misc"


def compiled_sources() -> set[str]:
    """Repo-relative paths of the core .cpp files the GDExtension build compiles (from build.ninja)."""
    if not NINJA.is_file():
        return set()
    rule = re.compile(r"^build Source/CMakeFiles/libdevilutionx\.dir/(\S+?)\.o:")
    found: set[str] = set()
    for line in NINJA.read_text(encoding="utf-8", errors="replace").splitlines():
        m = rule.match(line)
        if m:
            found.add("DevilutionX/Source/" + m.group(1))
    return found


def main() -> int:
    parser = argparse.ArgumentParser(description="Per-file SDL inventory (markdown).")
    parser.add_argument("-o", metavar="FILE", default=None, help="write to FILE instead of stdout")
    args = parser.parse_args()

    compiled = compiled_sources()
    if not compiled:
        print(f"warning: no object rules in {NINJA}; every .cpp shows as 'no'", file=sys.stderr)
    rows: list[tuple[int, str, Counter[str], str]] = []
    total = 0
    for root in ROOTS:
        for path in sorted(root.rglob("*")):
            if path.suffix not in {".cpp", ".h", ".hpp"} or not path.is_file():
                continue
            text = path.read_text(encoding="utf-8", errors="replace")
            kinds: Counter[str] = Counter(kind_of(m.group(0)) for m in SYMBOL.finditer(text))
            uses = sum(kinds.values())
            if uses == 0:
                continue
            rel = path.relative_to(REPO).as_posix()
            if rel.startswith("godot_d1_extension/"):
                state = "yes"
            elif path.suffix == ".cpp":
                state = "yes" if rel in compiled else "no"
            else:
                state = "header"
            rows.append((uses, rel, kinds, state))
            total += uses
    rows.sort(key=lambda r: (-r[0], r[1]))

    call = re.compile(r"\b(SDL_[A-Za-z0-9_]+)\s*\(")
    surface_ops: list[str] = []
    for _, rel, _, state in sorted(rows, key=lambda r: r[1]):
        if state == "no":
            continue
        for number, source in enumerate((REPO / rel).read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            for m in call.finditer(source):
                if kind_of(m.group(1)) == "surface":
                    surface_ops.append(f"- `{rel}:{number}` `{m.group(1)}` — `{source.strip()[:140]}`")

    lines = [
        "# SDL inventory (generated by tools/sdl_inventory.py; plan item 87)",
        "",
        f"{len(rows)} files, {total} uses. 'compiled': the GDExtension build compiles the file (header = included).",
        "",
        "| file | uses | kinds | compiled | what for |",
        "|---|---|---|---|---|",
    ]
    for uses, rel, kinds, state in rows:
        kinds_text = ", ".join(f"{k} {n}" for k, n in kinds.most_common())
        lines.append(f"| `{rel}` | {uses} | {kinds_text} | {state} |  |")
    lines += ["", f"## Live surface operations ({len(surface_ops)} calls)", ""] + surface_ops
    out = "\n".join(lines) + "\n"
    if args.o:
        Path(args.o).write_text(out, encoding="utf-8")
    else:
        sys.stdout.write(out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
