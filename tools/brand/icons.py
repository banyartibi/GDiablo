"""The app's icon from the traced emblem: icons.py <emblem.raw> <folder>. Called by scripts/render_brand.sh.
Writes app_icon.png (whole), app_icon_front.png and app_icon_back.png (Android's two layers), 432 x 432 each."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
from stage import *
SIZE, OVER = 432, 3
WHOLE, SAFE = .94, .58                               # of the picture; Android may cut the front layer to a circle of 61 %


def ground(s):
    img = land(s, s, 8, .90); y, x = np.mgrid[0:s, 0:s].astype(np.float32); side = np.clip((x / s - .5) * .95 + .5, 0, 1)[..., None]
    return img + np.exp(-(np.hypot(x / s - .5, y / s - .52) / .42) ** 2)[..., None] * .16 * (RED * np.array([1, 1.3, 1]) * (1 - side) + BLUE * side)


def main():
    e, out, s = load(sys.argv[1]), Path(sys.argv[2]), SIZE * OVER; y, x = np.where(e[..., 3] > .02); e = e[y.min():y.max() + 1, x.min():x.max() + 1]
    small = lambda a, mode: Image.fromarray(a, mode).resize((SIZE, SIZE), Image.LANCZOS)
    back = ground(s); img = back.copy(); put(img, e, s / 2, s * .495, s * WHOLE / max(e.shape[:2]), 1.2)
    small(finish(bloom(img, 1.6, .14), 1, 0), "RGB").save(out / "app_icon.png", optimize=True); small(finish(back, 1, 0), "RGB").save(out / "app_icon_back.png", optimize=True)
    f = np.zeros((s, s, 4), np.float32); one = np.zeros((s, s, 3), np.float32); k = s * SAFE / max(e.shape[:2]); put(one, e, s / 2, s * .5, k, 1.2)
    cover = np.zeros((s, s, 3), np.float32); put(cover, np.concatenate([np.repeat(e[..., 3:], 3, -1), e[..., 3:]], -1), s / 2, s * .5, k)
    a = np.clip(cover[..., :1], 0, 1); f[..., :3] = tone(np.maximum(one / np.maximum(a, 1e-3), 0)) * a; f[..., 3:] = a                       # smaller while weighted by its cover, else the edges turn dark
    f = f.reshape(SIZE, OVER, SIZE, OVER, 4).mean((1, 3)); f[..., :3] /= np.maximum(f[..., 3:], 1e-4)
    Image.fromarray((np.clip(f, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(out / "app_icon_front.png", optimize=True)


if __name__ == "__main__":
    main()
