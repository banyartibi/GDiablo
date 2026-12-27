#!/usr/bin/env python3
"""Checks a package for Windows or Linux (plan item 22): one folder with the program, its data, the engine's library, a
README and what it was made from, and in the data nothing but this project's own files, by the same rule as the phone's
package (check_apk.py, Rule #12). Standard library only; for Linux it needs objdump.

    python3 tools/check_desktop.py build/<version>/DiabloDefinitiveEdition-<version>-windows.zip
    python3 tools/check_desktop.py --self-test
"""
import io
import re
import struct
import subprocess
import sys
import tarfile
import tempfile
import zipfile
from pathlib import Path

import check_apk
import check_dll

NAME = "DiabloDefinitiveEdition"
CORE_ZIP = "core_assets.zip"
OUTER = {
    "windows": {f"{NAME}.exe", f"{NAME}.pck", "libdiablo.windows.template_release.x86_64.dll", "README.txt", "LICENSES.txt", "version.txt"},
    "linux": {f"{NAME}.x86_64", f"{NAME}.pck", "libdiablo.linux.template_release.x86_64.so", "README.txt", "LICENSES.txt", "version.txt"},
}
GLIBC = (2, 35)                          # Ubuntu 22.04; older_linux.c keeps the library there
LINUX_OWN = {"libc.so.6", "libm.so.6", "libz.so.1", "ld-linux-x86-64.so.2"}


def read_pck(data: bytes) -> dict[str, bytes]:
    """The files of a Godot 4.8 pack, by their paths in the project."""
    version, _, _, _, flags, base, listed = struct.unpack_from("<5IQQ", data, 4)
    if data[:4] != b"GDPC" or version not in (3, 4) or flags & 1:
        raise ValueError(f"not a plain pack of version 3 or 4 but {data[:4]!r}, version {version}, flags {flags}")
    at, out = listed + 4, {}
    for _ in range(struct.unpack_from("<I", data, listed)[0]):
        size = struct.unpack_from("<I", data, at)[0]
        name = data[at + 4:at + 4 + size].rstrip(b"\0").decode().removeprefix("res://")
        start, length = struct.unpack_from("<QQ", data, at + 4 + size)
        out[name] = data[base + start:base + start + length]
        at += 4 + size + 36
    return out


def check_outer(system: str, names: list[str]) -> list[str]:
    folders = {n.split("/")[0] for n in names}
    if len(folders) != 1:
        return [f"not one folder but {len(folders)}"]
    inside = {n.split("/", 1)[-1] for n in names}
    return ([f"does not belong inside: {n}" for n in names if n.split("/", 1)[-1] not in OUTER[system]]
            + [f"missing: {n}" for n in sorted(OUTER[system] - inside)])


def check_data(files: dict[str, bytes], tracked: set[str]) -> list[str]:
    """In the phone's package the same files are in a folder "assets"."""
    bad = [f"does not belong inside: {n.removeprefix('assets/')}" for n in check_apk.check([f"assets/{n}" for n in files], tracked)]
    if CORE_ZIP not in files:
        return [*bad, f"missing: {CORE_ZIP}"]
    with zipfile.ZipFile(io.BytesIO(files[CORE_ZIP])) as core:
        return bad + check_apk.check_core(core.namelist(), tracked)


def newest_c_library(symbols: str) -> tuple[int, ...]:
    versions = {tuple(map(int, v.split("."))) for v in re.findall(r"GLIBC_(\d+(?:\.\d+)+)", symbols)}
    return max(versions)


def made_up_pck(files: dict[str, bytes]) -> bytes:
    """As Godot 4.8 writes it: the head, the files, then their list."""
    body, entries, base = b"", b"", 112
    for name, text in files.items():
        raw = name.encode() + b"\0" * (-len(name.encode()) % 4)
        entries += struct.pack("<I", len(raw)) + raw + struct.pack("<QQ16sI", len(body), len(text), b"", 0)
        body += text
    head = b"GDPC" + struct.pack("<5IQQ", 4, 4, 8, 0, 2, base, base + len(body))
    return head.ljust(base, b"\0") + body + struct.pack("<I", len(files)) + entries


def self_test() -> int:
    tracked = {"godot_d1_3d/scripts/game.gd", "assets/hu.gmo"}
    core = io.BytesIO()
    with zipfile.ZipFile(core, "w") as z:
        z.writestr("hu.gmo", "x")
    good = {"project.binary": b"p", "scripts/game.gdc": b"code", CORE_ZIP: core.getvalue()}
    folder = f"{NAME}-0.1.0"
    outer = [f"{folder}/{n}" for n in OUTER["windows"]]
    checks = {
        "a pack is read": read_pck(made_up_pck(good)) == good,
        "own files pass": check_data(good, tracked) == [],
        "a game file in it is refused": check_data(good | {"DIABDAT.MPQ": b"MPQ"}, tracked) == ["does not belong inside: DIABDAT.MPQ"],
        "without the engine's own files it is refused": check_data({"project.binary": b"p"}, tracked) == [f"missing: {CORE_ZIP}"],
        "the six files are enough": check_outer("windows", outer) == [],
        "one too many is named": check_outer("windows", [*outer, f"{folder}/DIABDAT.MPQ"]) == [f"does not belong inside: {folder}/DIABDAT.MPQ"],
        "one that is missing too": check_outer("windows", outer[1:]) == [f"missing: {Path(outer[0]).name}"],
        "two folders are refused": check_outer("windows", [*outer, "other/README.txt"]) != [],
        "the newest C library is found": newest_c_library("x (GLIBC_2.2.5) y\nz (GLIBC_2.38) w\nq (GLIBC_2.4) e") == (2, 38),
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
    package = Path(sys.argv[1])
    system = "windows" if package.suffix == ".zip" else "linux"
    if system == "windows":
        with zipfile.ZipFile(package) as z:
            files = {n: z.read(n) for n in z.namelist() if not n.endswith("/")}
    else:
        with tarfile.open(package) as t:
            files = {m.name: t.extractfile(m).read() for m in t.getmembers() if m.isfile()}
    problems = check_outer(system, list(files))
    by_name = {Path(n).name: data for n, data in files.items()}
    note = ""
    if not problems:
        problems += check_data(read_pck(by_name[f"{NAME}.pck"]), check_apk.tracked_files())
        problems += check_apk.check_build_id(by_name["version.txt"])
        library = next(data for n, data in by_name.items() if n.startswith("libdiablo."))
        problems += check_apk.check_engine(library, check_apk.BRIDGE.read_text())
        homes = sorted(set(check_dll.HOME.findall(library)))
        if homes:
            problems.append(f"a path of a home folder is in the library: {homes[0].decode()}")
        if system == "windows":
            problems += check_dll.problems(*check_dll.imports_and_exports(library), library)
        else:
            with tempfile.NamedTemporaryFile(suffix=".so") as f:
                f.write(library)
                f.flush()
                needs = re.findall(r"NEEDED\s+(\S+)", subprocess.run(["objdump", "-p", f.name], check=True, capture_output=True, text=True).stdout)
                symbols = subprocess.run(["objdump", "-T", f.name], check=True, capture_output=True, text=True).stdout
            problems += [f"needs {n}, which a player's Linux may not have" for n in needs if n not in LINUX_OWN]
            newest = newest_c_library(symbols)
            note = f", needs glibc {'.'.join(map(str, newest))}"
            if newest > GLIBC:
                problems.append(f"it needs a newer C library than {'.'.join(map(str, GLIBC))}")
    for p in problems[:40]:
        print("FAIL", p)
    print(f"{'FAIL' if problems else 'OK  '} {package.name}: {package.stat().st_size / 1e6:.0f} MB{note}, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
