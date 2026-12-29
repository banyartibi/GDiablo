"""letters.py <text> <out.sdf> <height of a capital in units> <weight> [spacing]: how far each point is from the letters' edge (inside < 0), 6 points a unit."""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt, zoom
text, out, cap, weight = sys.argv[1], sys.argv[2], float(sys.argv[3]), int(sys.argv[4])
space = float(sys.argv[5]) if len(sys.argv) > 5 else 0
S, F = 6, 2                                      # points a unit, and finer while drawing
f = ImageFont.truetype("godot_d1_3d/assets/fonts/Cinzel.ttf", 1000); f.set_variation_by_axes([weight])
box = f.getbbox("H", anchor="ls"); size = int(round(1000 * cap * S * F / -box[1]))
f = ImageFont.truetype("godot_d1_3d/assets/fonts/Cinzel.ttf", size); f.set_variation_by_axes([weight])
pad = 14 * S * F
adv = [f.getlength(c) + space * S * F for c in text]
b = f.getbbox(text, anchor="ls")
w, h = int(sum(adv)) + 2 * pad, int(b[3] - b[1]) + 2 * pad
im = Image.new("L", (w, h)); d = ImageDraw.Draw(im); x = pad
for c, a in zip(text, adv): d.text((x, pad - b[1]), c, 255, font=f, anchor="ls"); x += a
a = np.asarray(im) > 127
ys, xs = np.where(a); cx, cy = (xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2
sd = (distance_transform_edt(~a) - distance_transform_edt(a)).astype(np.float32)[::F, ::F] / (S * F)
hh, ww = sd.shape
with open(out, "wb") as o:
    np.array([ww, hh], np.int32).tofile(o); np.array([S, cx / F, cy / F], np.float32).tofile(o); sd.tofile(o)
print(text, "units wide", (xs.max() - xs.min()) / S / F, "high", (ys.max() - ys.min()) / S / F)
