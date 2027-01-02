#!/usr/bin/env python3
"""Checks that a phone package holds nothing but this project's own files (Rule #12, plan item 88).

Every file inside must come from a file tracked by git, or be one of the few that Godot and Android make themselves. The
owner's folders hold gigabytes made from the original game's data next to the project's art, so the check says what may
be inside, not what may not. Standard library only; the Vulkan check needs aapt2 from the Android SDK.

    python3 tools/check_apk.py build/<version>/DiabloDefinitiveEdition-<version>-android.apk [--aapt2 <path>]
    python3 tools/check_apk.py --self-test
"""
import hashlib
import io
import re
import subprocess
import sys
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
PROJECT = "godot_d1_3d/"
ENGINE = "lib/arm64-v8a/libdiablo.android.template_release.arm64.so"
BRIDGE = REPO / "godot_d1_extension/src/diablo_bridge.cpp"
LIBS = {"lib/arm64-v8a/libgodot_android.so", "lib/arm64-v8a/libc++_shared.so", ENGINE}
# made by Godot's exporter
MADE = {"assets/project.binary", "assets/_cl_", "assets/assets.sparsepck", "assets/.godot/uid_cache.bin",
        "assets/.godot/global_script_class_cache.cfg", "assets/.godot/extension_list.cfg"}
# the Android shell around the game: Godot's own template
SHELL = re.compile(r"^(AndroidManifest\.xml|resources\.arsc|classes\d*\.dex|DebugProbesKt\.bin|res/.+|META-INF/.+|kotlin/.+"
                   r"|kotlin-tooling-metadata\.json|assets/dexopt/.+)$")
HASHED = re.compile(r"^assets/\.godot/imported/.+-([0-9a-f]{32})\.[^/]+$|^assets/\.godot/exported/\d+/export-([0-9a-f]{32})-[^/]+$")
CORE_ZIP = "assets/core_assets.zip"
# written by build_android.sh: the version, the commit and the day, nothing else
BUILD_ID = "assets/build_id.txt"
SETTINGS = "assets/project.binary"
# Three numbers for a public version, a fourth (internal) one while the build is internal-only.
BUILD_ID_TEXT = re.compile(rb"^\d+\.\d+\.\d+(?:\.\d+)?, [0-9a-f]{7,40}, \d{4}-\d\d-\d\d\n$")


def res_path(tracked: str) -> str:
    """Where Godot sees a tracked file; "" outside the project. godot_d1_3d/assets is a link to the assets folder."""
    if tracked.startswith("assets/"):
        return tracked
    return tracked.removeprefix(PROJECT) if tracked.startswith(PROJECT) else ""


def check(names: list[str], tracked: set[str]) -> list[str]:
    """The names that do not belong into the package."""
    own = {res_path(t) for t in tracked} - {""}
    hashes = {hashlib.md5(f"res://{p}".encode()).hexdigest() for p in own}
    bad = []
    for name in names:
        if name.endswith("/") or name in LIBS or name in MADE or name in (CORE_ZIP, BUILD_ID) or SHELL.match(name):
            continue
        hashed = HASHED.match(name)
        if hashed:
            if (hashed.group(1) or hashed.group(2)) not in hashes:
                bad.append(name)
            continue
        path = name.removeprefix("assets/") if name.startswith("assets/") else ""
        for ending in (".import", ".remap", ".uid"):
            path = path.removesuffix(ending)
        if path not in own and not (path.endswith(".gdc") and path.removesuffix("c") in own):
            bad.append(name)
    return bad


def check_core(names: list[str], tracked: set[str]) -> list[str]:
    return [f"core_assets.zip: {n}" for n in names if f"assets/{n}" not in tracked]


def check_build_id(text: bytes) -> list[str]:
    return [] if BUILD_ID_TEXT.match(text) else ["build_id.txt holds something else than a version, a commit and a day"]


def check_settings(binary: bytes) -> list[str]:
    """The screen reader's bridge is off on the phone: its two threads end the game (godot_d1_3d/test_android_settings.gd)."""
    off = re.search(rb"accessibility/general/accessibility_driver\.android\0?.{0,16}?\x05\0\0\0dummy", binary, re.S)
    return [] if off else ["the project's settings leave Android's screen reader bridge (AccessKit) on"]


def check_engine(lib: bytes, source: str) -> list[str]:
    """What the game can call by the source but the engine in the package does not know: an engine left from before."""
    methods = re.findall(r'D_METHOD\("(\w+)"', source)
    missing = [m for m in methods if m.encode() + b"\0" not in lib]
    return [f"the engine is older than the source, it has no {', '.join(missing[:5])} ({len(missing)} of {len(methods)} missing)"] if missing else []


def tracked_files() -> set[str]:
    out = subprocess.run(["git", "-C", str(REPO), "ls-files", "-z"], check=True, capture_output=True).stdout
    return {p for p in out.decode().split("\0") if p}


def vulkan_required(apk: Path, aapt2: str) -> bool:
    tree = subprocess.run([aapt2, "dump", "xmltree", "--file", "AndroidManifest.xml", str(apk)], check=True,
                          capture_output=True, text=True).stdout
    feature = tree.split('"android.hardware.vulkan.version"', 1)
    return len(feature) == 2 and re.search(r':required\([^)]*\)="?(\w+)', feature[1]).group(1) == "true"


def self_test() -> int:
    tracked = {"assets/icons/hud/orb.png", "godot_d1_3d/scripts/game.gd", "godot_d1_3d/scenes/main.tscn", "assets/hu.gmo",
               "assets/figures/hero.res", "README.md", "DevilutionX/Source/diablo.cpp"}
    orb = hashlib.md5(b"res://assets/icons/hud/orb.png").hexdigest()
    scene = hashlib.md5(b"res://scenes/main.tscn").hexdigest()
    alien = hashlib.md5(b"res://assets/hd_sprites/x.png").hexdigest()
    good = ["AndroidManifest.xml", "classes2.dex", "res/mipmap/icon.png", "lib/arm64-v8a/libgodot_android.so",
            "assets/project.binary", "assets/assets/icons/hud/orb.png.import", f"assets/.godot/imported/orb.png-{orb}.ctex",
            "assets/scripts/game.gdc", "assets/scripts/game.gd.remap", "assets/scenes/main.tscn.remap",
            f"assets/.godot/exported/133200997/export-{scene}-main.scn", "assets/assets/figures/hero.res", CORE_ZIP, BUILD_ID]
    wrong = ["assets/DIABDAT.MPQ", "assets/saves/single_0.hsv", "assets/assets/models/aaa/x.glb", "assets/assets/hd_sprites/x.png",
             f"assets/.godot/imported/x.png-{alien}.ctex", "assets/README.md", "lib/armeabi-v7a/libgodot_android.so", "notes.txt"]
    fails = []
    if check(good, tracked):
        fails.append(f"refused what belongs inside: {check(good, tracked)}")
    if check(wrong, tracked) != wrong:
        fails.append(f"let through: {sorted(set(wrong) - set(check(wrong, tracked)))}")
    if check_core(["hu.gmo", "diabdat.mpq"], tracked) != ["core_assets.zip: diabdat.mpq"]:
        fails.append("the engine's own zip is not looked into")
    if (check_build_id(b"0.1.0, 97335ed, 2026-12-24\n") or check_build_id(b"0.1.0.1, 97335ed, 2026-12-24\n")
            or not check_build_id(b"MPQ\x1a") or not check_build_id(b"97335ed, 2026-12-24\n")
            or not check_build_id(b"0.1.0, 97335ed, 2026-12-24\nmore\n")
            or not check_build_id(b"0.1.0.1.2, 97335ed, 2026-12-24\n")):
        fails.append("the package's id is not looked into")
    source = 'bind_method(D_METHOD("tick"), &B::tick); bind_method(D_METHOD("frame_read", "n"), &B::frame_read);'
    if check_engine(b"\0tick\0frame_read\0", source) or len(check_engine(b"\0tick\0frame_reader\0", source)) != 1:
        fails.append("an engine older than the source is not noticed")
    key, driver = b"accessibility/general/accessibility_driver.android", b"\x0c\0\0\0\x04\0\0\0"
    if (check_settings(b"ECFG" + key + driver + b"\x05\0\0\0dummy\0\0\0") or not check_settings(key + driver + b"\x09\0\0\0accesskit")
            or not check_settings(b"ECFG")):
        fails.append("a package with the screen reader's bridge on is not noticed")
    for f in fails:
        print("FAIL self-test:", f)
    if not fails:
        print("OK   self-test: own files pass, eight foreign ones are named")
    return 1 if fails else 0


def main() -> int:
    args = sys.argv[1:]
    if args == ["--self-test"]:
        return self_test()
    aapt2 = args[args.index("--aapt2") + 1] if "--aapt2" in args else ""
    apk = Path(args[0])
    tracked = tracked_files()
    with zipfile.ZipFile(apk) as z:
        names = z.namelist()
        bad = check(names, tracked)
        missing = [n for n in (*sorted(LIBS - {"lib/arm64-v8a/libc++_shared.so"}), CORE_ZIP) if n not in names]
        if CORE_ZIP in names:
            with zipfile.ZipFile(io.BytesIO(z.read(CORE_ZIP))) as core:
                bad += check_core(core.namelist(), tracked)
        odd = check_build_id(z.read(BUILD_ID)) if BUILD_ID in names else []
        odd += check_settings(z.read(SETTINGS)) if SETTINGS in names else [f"missing: {SETTINGS}"]
        if ENGINE in names:
            odd += check_engine(z.read(ENGINE), BRIDGE.read_text())
    problems = odd + [f"does not belong inside: {n}" for n in bad] + [f"missing: {n}" for n in missing]
    if aapt2 and not vulkan_required(apk, aapt2):
        problems.append("the manifest does not require Vulkan")
    for p in problems[:40]:
        print("FAIL", p)
    print(f"{'FAIL' if problems else 'OK  '} {apk.name}: {len(names)} files, {apk.stat().st_size / 1e6:.0f} MB, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
