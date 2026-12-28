"""What tools/hud/hud.cpp traced (light as it is, float) as the pictures the game shows. Called by scripts/render_hud_art.sh.
    pictures.py <folder of the .raw files> <folder for the .png files>"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter


def load(path):
    w, h = np.fromfile(path, np.int32, 2)
    return np.fromfile(path, np.float32, offset=8).reshape(h, w, 4)


def tone(c):
    """Film's curve: bright metal stays metal instead of turning white."""
    return np.clip((c * (2.51 * c + .03)) / (c * (2.43 * c + .59) + .14), 0, 1) ** (1 / 2.2)


ORB = 655, 113                                       # as in hud.cpp


def with_light(raw, wings, hood):
    """The bar with the light of the angel's wings. Both were traced alone: `wings` gives it, `hood` stands before it."""
    h, w = raw.shape[:2]
    k = h / 310
    x0 = int((820 + ORB[0] - 166) * k)
    y, x = np.mgrid[0:h, x0:w]
    r = np.hypot((x + .5) / k - 820 - ORB[0], 310 - (y + .5) / k - ORB[1])
    behind = 1 - np.clip(hood[:, x0:, 3], 0, 1)
    much = np.clip(wings[:, x0:, 3], 0, 1) * behind
    halo = sum(gaussian_filter(much, s * k) * f for s, f in ((3, .30), (9, .45), (18, .35))) * np.clip((r - 84) / 5, 0, 1)
    light = (1 - np.exp(-halo * (.05 + .95 * behind) * (1 - .82 * much)))[..., None]       # the feathers keep their own drawing
    out = raw.copy()
    out[:, x0:, :3] = raw[:, x0:, :3] * (1 - light) + np.array([.09, .30, .85]) * light
    out[:, x0:, 3:] = raw[:, x0:, 3:] * (1 - light) + light
    return out


def picture(path):
    raw = load(path)
    if path.stem == "bar":
        raw = with_light(raw, load(path.with_name("wings.raw")), load(path.with_name("hood.raw")))
    alpha = np.clip(raw[..., 3:], 0, 1)
    color = tone(raw[..., :3] / np.maximum(alpha, 1e-3))
    if path.stem == "window":                        # its stone gets darker towards the frame
        h, w = alpha.shape[:2]
        y, x = np.mgrid[0:h, 0:w]
        d = np.minimum(np.minimum(x, w - 1 - x), np.minimum(y, h - 1 - y)) / (w / 400) - 19
        dark = (.45 * np.clip(1 - d / 38, 0, 1) ** 2 * (d > -4))[..., None]
        under = dark * (1 - alpha)
        color = color * alpha / np.maximum(alpha + under, 1e-4)
        alpha = alpha + under
    empty = alpha[..., 0] < .004                     # what lies beside an edge takes its colour, or it would show black when made smaller
    if empty.any():
        far, (y, x) = distance_transform_edt(empty, return_indices=True)
        beside = empty & (far < 8)
        color[beside] = color[y[beside], x[beside]]
    return Image.fromarray((np.dstack([color, alpha]) * 255 + .5).astype(np.uint8), "RGBA")


if __name__ == "__main__":
    for path in sorted(Path(sys.argv[1]).glob("*.raw")):
        if path.stem in ("hood", "wings"):
            continue
        out = picture(path)
        (out.convert("RGB") if path.stem == "slab" else out).save(Path(sys.argv[2]) / (path.stem + ".png"), optimize=True)
        print(path.stem, out.size)
