#!/usr/bin/env python3
import os
import re
import json

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Load itemdat.h, itemdat.cpp, cursor.cpp
with open(os.path.join(BASE_DIR, 'DevilutionX/Source/itemdat.h')) as f:
    text_h = f.read()

with open(os.path.join(BASE_DIR, 'DevilutionX/Source/itemdat.cpp')) as f:
    text_cpp = f.read()

with open(os.path.join(BASE_DIR, 'DevilutionX/Source/cursor.cpp')) as f:
    text_c = f.read()

def parse_entries(block):
    entries = []
    lines = block.split('{')[1].splitlines()
    for l in lines:
        l = l.split('//')[0].strip()
        if not l: continue
        for part in l.split(','):
            part = part.strip()
            if not part: continue
            entries.append(eval(part))
    return entries

w1 = parse_entries(text_c[text_c.find('InvItemWidth1[] = {'):text_c.find('};', text_c.find('InvItemWidth1[] = {'))])
h1 = parse_entries(text_c[text_c.find('InvItemHeight1[InvItems1Size] = {'):text_c.find('};', text_c.find('InvItemHeight1[InvItems1Size] = {'))])
w2 = parse_entries(text_c[text_c.find('InvItemWidth2[] = {'):text_c.find('};', text_c.find('InvItemWidth2[] = {'))])
h2 = parse_entries(text_c[text_c.find('InvItemHeight2[InvItems2Size] = {'):text_c.find('};', text_c.find('InvItemHeight2[InvItems2Size] = {'))])

inv1_size = len(w1)

def get_item_size(curs_id):
    i = curs_id - 1
    if i >= inv1_size:
        return w2[i - inv1_size], h2[i - inv1_size]
    return w1[i], h1[i]

icurs_matches = dict(re.findall(r'ICURS_([A-Z0-9_]+)\s*=\s*(\d+)', text_h))

items_by_id = {}
pattern = r'\{\s*IDROP_[^,]+,\s*ICLASS_[^,]+,\s*ILOC_[^,]+,\s*ICURS_([A-Z0-9_]+),\s*ItemType::([A-Za-z]+),\s*[^,]+,\s*N_\(\"([^\"]+)\"\)'
for m in re.finditer(pattern, text_cpp):
    icurs_name, itype, name = m.group(1), m.group(2), m.group(3)
    if icurs_name in icurs_matches:
        icurs_val = int(icurs_matches[icurs_name])
        cid = icurs_val + 12
        w, h = get_item_size(cid)
        items_by_id[cid] = {'curs_id': cid, 'icurs_name': icurs_name, 'itype': itype, 'name': name, 'cells': (w//28, h//28), 'target_size': (w//28*112, h//28*112)}

for icurs_name, val_str in icurs_matches.items():
    val = int(val_str)
    cid = val + 12
    if cid not in items_by_id:
        w, h = get_item_size(cid)
        items_by_id[cid] = {'curs_id': cid, 'icurs_name': icurs_name, 'itype': 'Misc', 'name': icurs_name.replace('_', ' ').title(), 'cells': (w//28, h//28), 'target_size': (w//28*112, h//28*112)}

print(f'Total items extracted: {len(items_by_id)}')
