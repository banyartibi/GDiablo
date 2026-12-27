#!/usr/bin/env python3
"""Generate every spell and skill icon and the town portal picture by code (Rule #12: project-made art, nothing read from
the MPQs). The item pictures are rendered from the item models: scripts/render_item_icons.sh.

Writes (all committed):
  assets/icons/spells/<spell_id>.png    0..56, 256x256 (Diablo + Hellfire + the Warlock's)
  assets/icons/hud/portal_icon.png
Writes (local only, never committed): scratch/hud_icons_contact_sheet.png

The original game's icons are a visual reference only (subject, colour scheme); no pixel of them is used.

    .venv/bin/python tools/generate_hud_icons.py [--sheet-only]
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'tools'))
from hud_icon_art import spells as SP  # noqa: E402
from hud_icon_art.canvas import Cv, rgb  # noqa: E402


def build_hud():
    out = {}
    c = Cv(1, 1, 112)
    c.glow(50, 54, 46, rgb('#4aa3ff'), .8)
    c.ellipse(50, 54, 24, 38, rgb('#bfe8ff'), rgb('#2a56d0'), ol=rgb('#0e2a70'), olw=2.4)
    c.ellipse(50, 54, 15, 27, rgb('#60b0ff'), rgb('#1a3aa0'), ol=None)
    c.ellipse(50, 54, 7, 15, rgb('#ffffff'), rgb('#7ad0ff'), ol=None)
    out['portal_icon'] = c.finish()
    return out


def contact_sheet(spell_imgs, path):
    pad, lab, sp, cols = 6, 11, 96, 13
    font = ImageFont.load_default()
    rows = (len(spell_imgs) + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * (sp + pad) + pad, rows * (sp + pad + lab) + 30), (34, 30, 28, 255))
    d = ImageDraw.Draw(sheet)
    d.text((pad, 8), 'SPELLS / SKILLS (id)', fill=(230, 220, 200, 255), font=font)
    for i, k in enumerate(sorted(spell_imgs)):
        cx, cy = pad + (i % cols) * (sp + pad), 24 + (i // cols) * (sp + pad + lab)
        sheet.alpha_composite(spell_imgs[k].resize((sp, sp), Image.LANCZOS), (cx, cy))
        d.text((cx, cy + sp), str(k), fill=(200, 190, 170, 255), font=font)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sheet.convert('RGB').save(path)


def main():
    base = os.path.join(ROOT, 'assets', 'icons')
    for sub in ('spells', 'hud'):
        os.makedirs(os.path.join(base, sub), exist_ok=True)
    spells = {sid: SP.draw_spell(sid) for sid in sorted(SP.GLYPHS)}
    hud = build_hud()
    if '--sheet-only' not in sys.argv:
        for sid, im in spells.items():
            im.save(os.path.join(base, 'spells', '%d.png' % sid), optimize=True)
        for n, im in hud.items():
            im.save(os.path.join(base, 'hud', n + '.png'), optimize=True)
    contact_sheet(spells, os.path.join(ROOT, 'scratch', 'hud_icons_contact_sheet.png'))
    print('spells', len(spells), 'hud', len(hud))


if __name__ == '__main__':
    main()
