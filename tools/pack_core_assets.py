#!/usr/bin/env python3
"""Packs the files the engine reads from assets/ into one zip for the phone package (plan item 88).

Only files tracked by git go in, so nothing made from the game's own data can (Rule #12). Standard library only.

    python3 tools/pack_core_assets.py godot_d1_3d/core_assets.zip
"""
import subprocess
import sys
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
FOLDERS = ("arena", "data", "fonts", "gendata", "levels", "nlevels", "ui_art")


def core_files():
    paths = [f"assets/{f}" for f in FOLDERS] + ["assets/*.gmo"]
    out = subprocess.run(["git", "-C", str(REPO), "ls-files", "-z", "--", *paths], check=True, capture_output=True).stdout
    return sorted(p for p in out.decode().split("\0") if p and not p.endswith(".gdignore"))


def main():
    target = Path(sys.argv[1])
    files = core_files()
    if not files:
        sys.exit("no core files found: not a git checkout?")
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for name in files:
            # a fixed date: the same files give the same zip, and the phone unpacks only a changed one
            info = zipfile.ZipInfo(name.removeprefix("assets/"), (1980, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(info, (REPO / name).read_bytes())
    print(f"{target}: {len(files)} files, {target.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
