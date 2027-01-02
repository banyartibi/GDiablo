"""Flat placeholder maps at the contract paths (scratch/pbr/pipeline/contract.md §1, §6), for verifying the
full-PBR chain before the real Blender bakes exist. Writes only files that are missing (existing maps are
never overwritten unless --force): white armour albedo (identity multiplier), flat normal, mid-grey roughness.
The roughness placeholder is the one non-identity flat (roughness is absolute in the contract).

  .venv/bin/python tools/figures/make_pbr_placeholders.py [name ...]   # name = vigil_armour_l etc.; no name = all Vigil tiers
"""
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, '..', '..', 'godot_d1_3d', 'assets', 'figures'))

MAPS = {}
for tier in 'lmh':
    MAPS['vigil_armour_' + tier] = ('vigil_armour_%s.png' % tier, 2048, (255, 255, 255))
    MAPS['vigil_armour_%s_normal' % tier] = ('vigil_armour_%s_normal.png' % tier, 1024, (128, 128, 255))
    MAPS['vigil_armour_%s_rough' % tier] = ('vigil_armour_%s_rough.png' % tier, 1024, (128, 128, 128))


def main():
    args = [a for a in sys.argv[1:] if a != '--force']
    force = '--force' in sys.argv
    names = args or list(MAPS)
    unknown = [n for n in names if n not in MAPS]
    if unknown:
        sys.exit('no such placeholder map: ' + ' '.join(unknown))
    os.makedirs(OUT, exist_ok=True)
    for name in names:
        file, size, col = MAPS[name]
        path = os.path.join(OUT, file)
        if os.path.exists(path) and not force:
            print('kept      %s (exists)' % file)
            continue
        Image.new('RGB', (size, size), col).save(path)
        print('wrote     %s (%dx%d flat placeholder)' % (file, size, size))


if __name__ == '__main__':
    main()
