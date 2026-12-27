#!/usr/bin/env python3
"""The item pictures of the HUD and the bag, from the rendered item models (plan item 93). Run by
scripts/render_item_icons.sh, which renders every model first (godot_d1_3d/scripts/tools/render_item_icons.gd).

    .venv/bin/python tools/item_icons.py <folder with <curs_id>.png>

Writes (all committed, project-made art, Rule #12):
  assets/icons/items/<curs_id>.png        one per inventory graphic, 112 px per inventory cell
  assets/icons/items/unique/<uid>.png     one per unique item (Diablo + Hellfire, uid = UniqueItems[] index)
  assets/icons/items/unique/uniques.json  uid, name and graphic (curs_id) of each unique, for the provider

A unique is the picture of its graphic, a little coloured by its power, with a rim and a soft aura of that colour (fire,
lightning, life steal, magic, resistances, a curse, ...) and a small gold-set jewel in the top-left corner. The list of
uniques comes from the engine source tables (DevilutionX/Source/itemdat.{h,cpp}), parsed as text.
"""
import json
import os
import re
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CURSOR_FIRSTITEM = 12

AURA = {
    'fire': (255, 122, 38), 'light': (143, 208, 255), 'blood': (255, 46, 62), 'arcane': (180, 107, 255),
    'mana': (74, 139, 255), 'ward': (92, 240, 224), 'curse': (155, 212, 58), 'holy': (255, 242, 176),
    'might': (255, 176, 46),
}


def _icurs_enum(hdr):
    m = re.search(r'enum item_cursor_graphic[^{]*\{(.*?)\};', hdr, re.S)
    out, v = {}, -1
    for part in re.sub(r'//.*', '', m.group(1)).split(','):
        part = part.strip()
        if not part:
            continue
        if '=' in part:
            n, x = [t.strip() for t in part.split('=')]
            v = int(x, 0)
        else:
            n, v = part, v + 1
        out[n] = v
    return out


def load_uniques():
    """[(uid, name, icurs, powers)] in UniqueItems[] order (uid = the engine's _iUid)."""
    src_dir = os.path.join(ROOT, 'DevilutionX', 'Source')
    src = open(os.path.join(src_dir, 'itemdat.cpp'), encoding='utf-8').read()
    curs = _icurs_enum(open(os.path.join(src_dir, 'itemdat.h'), encoding='utf-8').read())
    ai = src[src.index('const ItemData AllItemsList[]'):]
    ai = ai[:ai.index('\n};')]
    base = {}
    for line in ai.splitlines():
        m = re.match(r'/\*\s*(\w*)\s*\*/\s*\{([^}]*)', line)
        if m:
            f = [t.strip() for t in m.group(2).split(',')]
            base.setdefault(f[5], curs[f[3]])  # iItemId -> first base item's iCurs
    ui = src[src.index('const UniqueItem UniqueItems[]'):]
    ui = ui[:ui.index('\n};')]
    out = []
    for line in ui.splitlines():
        m = re.match(r'\{ N_\("(.*?)"\),\s*(\w+),', line)
        if not m:
            continue
        powers = re.findall(r'\{\s*(IPL_\w+)', line)
        inv = re.search(r'IPL_INVCURS,\s*(\d+)', line)
        out.append((len(out), m.group(1), int(inv.group(1)) if inv else base[m.group(2)], powers))
    return out


def aura_for(powers):
    p = set(powers)
    if p & {'IPL_FIREDAM', 'IPL_FIREBALL', 'IPL_FIRE_ARROWS'}:
        return 'fire'
    if 'IPL_LIGHTDAM' in p:
        return 'light'
    if p & {'IPL_STEALLIFE', 'IPL_RNDSTEALLIFE', 'IPL_DRAINLIFE', 'IPL_THORNS'}:
        return 'blood'
    if p & {'IPL_SPELL', 'IPL_SPLLVLADD', 'IPL_STEALMANA', 'IPL_MANATOLIFE', 'IPL_LIFETOMANA'}:
        return 'arcane'
    if sum(1 for x in powers if x.endswith('_CURSE') or x == 'IPL_ALLRESZERO') >= 3:
        return 'curse'
    if p & {'IPL_ALLRES', 'IPL_FIRERES', 'IPL_LIGHTRES', 'IPL_MAGICRES'}:
        return 'ward'
    if p & {'IPL_MANA', 'IPL_MAG'}:
        return 'mana'
    if p & {'IPL_ACUNDEAD', 'IPL_ACDEMON', 'IPL_LIGHT'}:
        return 'holy'
    return 'might'


def _layer(mask, col, strength):
    im = Image.new('RGBA', mask.size, col + (255,))
    im.putalpha(mask.point(lambda v: int(min(v * strength, 255))))
    return im


def _inside(mask, soft=7):
    """Fades a glow out before the edge of the picture, so it does not end in a straight line."""
    w, h = mask.size
    x = np.minimum(np.arange(w), np.arange(w)[::-1])[None, :]
    y = np.minimum(np.arange(h), np.arange(h)[::-1])[:, None]
    ramp = np.clip(np.minimum(x, y) / float(soft), 0, 1)
    return Image.fromarray((np.asarray(mask) * ramp).astype(np.uint8), 'L')


def seal(im, col):
    """The unique seal: a small faceted jewel in a gold setting, top-left corner."""
    k = 4
    s = Image.new('RGBA', (26 * k, 26 * k), (0, 0, 0, 0))
    d = ImageDraw.Draw(s)

    def rhomb(r):
        return [(13 * k - r * k, 13 * k), (13 * k, 13 * k - r * k), (13 * k + r * k, 13 * k), (13 * k, 13 * k + r * k)]
    d.polygon(rhomb(12), fill=(28, 18, 8, 255))
    d.polygon(rhomb(10.4), fill=(190, 146, 60, 255))
    d.polygon(rhomb(10.4)[:3], fill=(240, 206, 120, 255))
    d.polygon(rhomb(7), fill=(40, 26, 12, 255))
    dark = tuple(int(c * 0.55) for c in col)
    d.polygon(rhomb(6), fill=dark + (255,))
    d.polygon(rhomb(6)[:3], fill=col + (255,))
    d.line([(10 * k, 11.6 * k), (13 * k, 8.6 * k)], fill=(255, 255, 255, 230), width=k)
    im.alpha_composite(s.resize((26, 26), Image.LANCZOS), (0, 0))


def unique_picture(base, col):
    a = np.asarray(base).astype(np.float32)
    lum = a[..., :3] @ np.array([0.30, 0.59, 0.11], np.float32)
    tinted = np.clip(lum[..., None] * np.array(col, np.float32) / 190.0, 0, 255)
    a[..., :3] = a[..., :3] * 0.88 + tinted * 0.12
    im = Image.fromarray(a.astype(np.uint8), 'RGBA')
    alpha = base.getchannel('A')
    out = Image.new('RGBA', base.size, (0, 0, 0, 0))
    out.alpha_composite(_layer(_inside(alpha.filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(5))), col, 0.75))
    out.alpha_composite(_layer(_inside(alpha.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(0.8)), 2), col, 0.85))
    out.alpha_composite(im)
    seal(out, col)
    return out


def main():
    src = sys.argv[1]
    known = json.load(open(os.path.join(ROOT, 'assets', 'icons', 'known_ids.json')))
    out = os.path.join(ROOT, 'assets', 'icons', 'items')
    missing = [c for c in known['items'] if not os.path.exists(os.path.join(src, '%d.png' % c))]
    if missing:
        sys.exit('no picture for the graphics %s' % missing)
    pics = {}
    for c in known['items']:
        pics[c] = Image.open(os.path.join(src, '%d.png' % c)).convert('RGBA')
        pics[c].save(os.path.join(out, '%d.png' % c), optimize=True)
    uniq = load_uniques()
    for uid, _name, icurs, powers in uniq:
        unique_picture(pics[icurs + CURSOR_FIRSTITEM], AURA[aura_for(powers)]).save(os.path.join(out, 'unique', '%d.png' % uid), optimize=True)
    json.dump([{'uid': u[0], 'name': u[1], 'curs_id': u[2] + CURSOR_FIRSTITEM} for u in uniq],
              open(os.path.join(out, 'unique', 'uniques.json'), 'w'), indent=0)
    print('items', len(pics), 'uniques', len(uniq))


if __name__ == '__main__':
    main()
