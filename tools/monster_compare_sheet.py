#!/usr/bin/env python3
"""Local comparison sheet of the original Cathedral monster sprites (plan 2026-12-13-remake-cathedral-monsters-spells.md,
Task 3): for each family three attack-frame directions and a stand frame, from scratch/raw_sprites (the player's own
MPQ export, ./scripts/export_raw_sprites.sh). Writes scratch/remake_monsters/originals.png. Rule #12: the output is
derived from Blizzard's art and stays on this machine, under scratch/ (gitignored); never commit or send it."""
import os
import sys

from PIL import Image

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
RAW = os.environ.get("RAW_SPRITES", os.path.join(REPO, "scratch", "raw_sprites"))   # a worktree may point at the main checkout's
BAND = os.environ.get("BAND", "cathedral")   # cathedral | catacombs (plan item 10, the next bands)
OUT = os.path.join(REPO, "scratch", "remake_monsters", "originals.png" if BAND == "cathedral" else "originals_%s.png" % BAND)
CATHEDRAL = [("zombie_zombie", 6), ("falspear_phall", 6), ("falsword_fall", 6), ("skelaxe_sklax", 6), ("skelbow_sklbw", 8),
            ("skelsd_sklsr", 6), ("scav_scav", 6), ("bat_bat", 4), ("sneak_sneak", 6), ("goatmace_goat", 6),
            ("goatbow_goatb", 8), ("fatc_fatc", 6), ("sking_sking", 8)]
# Catacombs (levels 5-8): the band's new families; Zhar the Mad (level 8) brings the Counselor (mage).
CATACOMBS = [("fat_fat", 7), ("acid_acid", 6), ("gargoyle_gargo", 7), ("magma_magma", 4), ("rhino_rhino", 6),
             ("mage_mage", 8)]
# Caves (levels 9-12): storm demons, the Slayer, the snakes, the Black Knight, the Succubus.
CAVES = [("thin_thin", 9), ("mega_mega", 8), ("snake_snake", 7), ("black_black", 8), ("succ_scbs", 10)]
FAMILIES = {"catacombs": CATACOMBS, "caves": CAVES}.get(BAND, CATHEDRAL)


def frame(folder: str, group: int, index: int) -> Image.Image:
    p = os.path.join(folder, "g%d_f%03d.png" % (group, index))
    if not os.path.exists(p):
        p = os.path.join(folder, "g%d_f000.png" % group)
    return Image.open(p).convert("RGBA")


def main() -> int:
    if not os.path.isdir(RAW):
        print("no %s: run ./scripts/export_raw_sprites.sh first" % RAW)
        return 2
    rows = []
    for fam, fr in FAMILIES:
        attack = os.path.join(RAW, "monsters_" + fam + "a")
        stand = os.path.join(RAW, "monsters_" + fam + ("s" if os.path.isdir(os.path.join(RAW, "monsters_" + fam + "s")) else "w"))
        rows.append([frame(attack, g, fr) for g in (0, 2, 6)] + [frame(stand, 0, 0)])
    cw = max(im.width for r in rows for im in r)
    ch = max(im.height for r in rows for im in r)
    sheet = Image.new("RGBA", (cw * 8 + 20, ch * ((len(rows) + 1) // 2)), (40, 40, 40, 255))
    for i, row in enumerate(rows):
        ox = (i % 2) * (cw * 4 + 20)
        oy = (i // 2) * ch
        for j, im in enumerate(row):
            sheet.alpha_composite(im, (ox + j * cw, oy + ch - im.height))
    sheet = sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    sheet.save(OUT)
    print(OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
