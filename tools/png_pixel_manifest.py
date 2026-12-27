#!/usr/bin/env python3
"""Print a per-PNG manifest (path, size, sha256 of decoded RGBA pixels) for a
folder tree, to compare two sprite exports by decoded pixels, not by file
bytes (SDL-free core plan, item 87)."""

from __future__ import annotations

import argparse
import hashlib
import sys
from pathlib import Path

from PIL import Image


def main() -> int:
    parser = argparse.ArgumentParser(
        description='Print "<relative path> <width>x<height> <sha256 of decoded RGBA pixels>" '
        'for every PNG under <folder>, sorted by relative path.')
    parser.add_argument('folder', help='folder to walk recursively for *.png files')
    parser.add_argument('-o', metavar='FILE', default=None,
                        help='write the lines to FILE instead of stdout')
    args = parser.parse_args()

    root = Path(args.folder)
    if not root.exists():
        print(f'folder does not exist: {args.folder}', file=sys.stderr)
        return 2

    paths = sorted((p for p in root.rglob('*.png') if p.is_file()),
                   key=lambda p: p.relative_to(root).as_posix())
    lines: list[str] = []
    failed = False
    for path in paths:
        try:
            with Image.open(path) as img:
                img.load()
                width, height = img.size
                pixels = img.convert('RGBA').tobytes()
        except Exception as exc:  # undecodable PNG: report and keep going
            print(f'{path}: cannot decode ({exc})', file=sys.stderr)
            failed = True
            continue
        digest = hashlib.sha256(pixels).hexdigest()
        lines.append(f'{path.relative_to(root).as_posix()} {width}x{height} {digest}')

    if args.o:
        Path(args.o).write_text('\n'.join(lines) + '\n', encoding='utf-8')
    else:
        for line in lines:
            print(line)

    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())