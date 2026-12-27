#!/usr/bin/env python3
"""Checks an engine library built for Windows (plan item 22): it needs nothing but DLLs that every Windows has, Godot finds
its entry, and nothing of the machine it was built on is in it. Standard library only.

    python3 tools/check_dll.py godot_d1_3d/bin/libdiablo.windows.template_release.x86_64.dll
    python3 tools/check_dll.py --self-test
"""
import re
import struct
import sys
from pathlib import Path

WINDOWS_OWN = {"advapi32.dll", "kernel32.dll", "msvcrt.dll", "ntdll.dll", "shell32.dll", "shlwapi.dll", "user32.dll", "ole32.dll", "ws2_32.dll"}
ENTRY = "diablo_library_init"
HOME = re.compile(rb"(?:/home/|/Users/|[A-Z]:\\Users\\)[\w.-]+[/\\][\w./\\-]*")


def imports_and_exports(dll: bytes) -> tuple[list[str], list[str]]:
    """The DLLs it needs and the names it gives, read from the file's own tables."""
    pe = struct.unpack_from("<I", dll, 0x3C)[0]
    if dll[:2] != b"MZ" or dll[pe:pe + 4] != b"PE\0\0" or struct.unpack_from("<H", dll, pe + 24)[0] != 0x20B:
        raise ValueError("not a 64-bit Windows library")
    sections, optional = struct.unpack_from("<H", dll, pe + 6)[0], struct.unpack_from("<H", dll, pe + 20)[0]
    table = [struct.unpack_from("<4I", dll, pe + 24 + optional + 40 * i + 8) for i in range(sections)]

    def at(rva: int) -> int:
        for size, start, raw_size, raw in table:
            if start <= rva < start + max(size, raw_size):
                return rva - start + raw
        raise ValueError(f"nothing at {rva:#x}")

    def text(rva: int) -> str:
        start = at(rva)
        return dll[start:dll.index(b"\0", start)].decode()

    export_rva, _, import_rva, _ = struct.unpack_from("<4I", dll, pe + 24 + 112)
    imports, exports = [], []
    if import_rva:
        entry = at(import_rva)
        while name := struct.unpack_from("<I", dll, entry + 12)[0]:
            imports.append(text(name))
            entry += 20
    if export_rva:
        head = at(export_rva)
        count, names = struct.unpack_from("<I", dll, head + 24)[0], struct.unpack_from("<I", dll, head + 32)[0]
        exports = [text(struct.unpack_from("<I", dll, at(names) + 4 * i)[0]) for i in range(count)]
    return imports, exports


def problems(imports: list[str], exports: list[str], dll: bytes) -> list[str]:
    out = [f"needs {name}, which a player's Windows does not have" for name in imports if name.lower() not in WINDOWS_OWN]
    if ENTRY not in exports:
        out.append(f"Godot does not find {ENTRY} in it")
    homes = sorted(set(HOME.findall(dll)))
    if homes:
        out.append(f"{len(homes)} paths of a home folder are in it, such as {homes[0].decode()}")
    return out


def self_test() -> int:
    good = (["KERNEL32.dll", "msvcrt.dll"], [ENTRY], b"\0Source/diablo.cpp\0/home/\0")
    checks = {
        "a good one passes": problems(*good) == [],
        "GCC's own libraries are named": len(problems(["KERNEL32.dll", "libstdc++-6.dll", "libwinpthread-1.dll"], [ENTRY], b"")) == 2,
        "without its entry it is refused": len(problems(good[0], ["other"], b"")) == 1,
        "a home folder in it is refused": len(problems(*good[:2], b"x\0/home/somebody/game/Source/a.cpp\0y")) == 1,
        "and one of Windows": len(problems(*good[:2], b"x\0C:\\Users\\somebody\\a.cpp\0y")) == 1,
    }
    for name, ok in checks.items():
        if not ok:
            print("FAIL self-test:", name)
    if all(checks.values()):
        print(f"OK   self-test: {len(checks)} checks")
    return 0 if all(checks.values()) else 1


def main() -> int:
    if sys.argv[1:] == ["--self-test"]:
        return self_test()
    bad = 0
    for path in map(Path, sys.argv[1:]):
        dll = path.read_bytes()
        imports, exports = imports_and_exports(dll)
        found = problems(imports, exports, dll)
        for p in found:
            print("FAIL", p)
        print(f"{'FAIL' if found else 'OK  '} {path.name}: {len(dll) / 1e6:.1f} MB, needs {', '.join(imports)}")
        bad += len(found)
    return 1 if bad or len(sys.argv) < 2 else 0


if __name__ == "__main__":
    sys.exit(main())
