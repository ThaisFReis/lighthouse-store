#!/usr/bin/env python3
"""Builds the hover outlines of the shop door (T-080) from the door sprite's own shape:
game/assets/objects/outline/door_shop_{soft,bold,mask}.png. Run from the repo root. Needs Pillow."""
from PIL import Image, ImageFilter
import numpy as np

K = 1.4                      # outline textures are 1.4x the design size, like the other outlines
PAD = 8                      # design px around the door
DOOR = Image.open("game/assets/shop/door.png").convert("RGBA")
W, H = DOOR.size
tw, th = round((W + 2 * PAD) * K), round((H + 2 * PAD) * K)
off = round(PAD * K)
sil = Image.new("L", (tw, th), 0)
sil.paste(DOOR.resize((round(W * K), round(H * K)), Image.LANCZOS).getchannel("A").point(lambda v: 255 if v > 100 else 0), (off, off))


def ring(width: int, alpha: int, glow: int) -> Image.Image:
    grown = sil.filter(ImageFilter.MaxFilter(2 * width + 1))
    a = np.clip(np.asarray(grown, float) - np.asarray(sil, float), 0, 255) / 255.0 * alpha
    img = Image.fromarray(a.astype("uint8"), "L")
    if glow:
        halo = img.filter(ImageFilter.GaussianBlur(glow))
        img = Image.fromarray(np.maximum(np.asarray(img, float), np.asarray(halo, float) * 0.8).astype("uint8"), "L")
    out = Image.new("RGBA", (tw, th), (255, 240, 200, 0))
    out.putalpha(img)
    return out


d = "game/assets/objects/outline/"
ring(2, 120, 0).save(d + "door_shop_soft.png")
ring(4, 235, 6).save(d + "door_shop_bold.png")
m = Image.new("RGBA", (tw, th), (255, 255, 255, 0))
m.putalpha(sil)
m.save(d + "door_shop_mask.png")
print("outline texture size", tw, th, "design rect", (50 - PAD, 316 - PAD, W + 2 * PAD, H + 2 * PAD))
