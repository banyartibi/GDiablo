#!/usr/bin/env python3
"""
MPQ Extraction tool for Diablo 1 / DevilutionX
Extracts CEL, CL2, PAL, PCX, and MIN/TIL assets from DIABDAT.MPQ.
"""

import os
import sys
from pathlib import Path
from mpyq import MPQArchive

def main():
    mpq_path = os.path.expanduser("~/.local/share/diasurgical/devilution/DIABDAT.MPQ")
    if not os.path.exists(mpq_path):
        print(f"Error: {mpq_path} not found!")
        sys.exit(1)

    print(f"Opening Diablo 1 MPQ: {mpq_path}...")
    # Open with listfile=False to support classic 1996 MPQ format
    archive = MPQArchive(mpq_path, listfile=False)

    out_dir = Path(__file__).resolve().parent.parent / "extracted_assets"
    out_dir.mkdir(parents=True, exist_ok=True)

    # Core palettes, character sprites, monster sprites, levels, and UI
    sample_files = [
        "levels/l1data/l1_1.pal",
        "towners/towners.pal",
        "levels/towndata/town.pal",
        "gendata/palette.dat",
        "char/warrior/warrior.pal",
        "char/warrior/wlas.cl2",
        "char/warrior/wlms.cl2",
        "char/rogue/rogue.pal",
        "char/rogue/rwas.cl2",
        "char/sorceror/sorceror.pal",
        "char/sorceror/stms.cl2",
        "monsters/skel/skel.pal",
        "monsters/skel/skas.cl2",
        "monsters/skel/skla.cl2",
        "monsters/butcher/butcher.pal",
        "monsters/butcher/btas.cl2",
        "monsters/diablo/diablo.pal",
        "ctrlpan/panel8.pcx",
        "ctrlpan/pmsgbox.pcx",
        "ctrlpan/talkpanl.pcx",
        "levels/towndata/town.cel",
        "levels/towndata/town.til",
        "levels/towndata/town.min",
        "levels/l1data/l1.cel",
        "levels/l1data/l1.til",
        "levels/l1data/l1.min",
        "objects/torch.cel",
        "objects/l1torcho.cel",
        "objects/l1torchw.cel",
    ]

    extracted_count = 0
    for fname in sample_files:
        try:
            data = archive.read_file(fname)
            if data:
                dest = out_dir / fname
                dest.parent.mkdir(parents=True, exist_ok=True)
                with open(dest, "wb") as f:
                    f.write(data)
                print(f"Extracted: {fname} ({len(data)} bytes)")
                extracted_count += 1
            else:
                print(f"File not found in MPQ: {fname}")
        except Exception as e:
            print(f"Error reading {fname}: {e}")

    print(f"\nExtracted {extracted_count}/{len(sample_files)} sample assets to {out_dir}")

if __name__ == "__main__":
    main()
