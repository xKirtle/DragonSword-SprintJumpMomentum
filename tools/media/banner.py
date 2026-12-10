"""Nexus banner (1300x372) from the same recording as overlay.py: the modded jump with a fading
motion trail, and the title on the left.  Usage: python tools/media/banner.py <recording.mp4>"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(__file__))
import overlay as ov  # noqa: E402  (reads the recording path from argv)

ov.CROP = (0, 0, 1920, 1080)
ov.W, ov.H = 1920, 1080
REGION = (30, 150, 1530, 579)            # 1500x429 of the frame (= 1300x372 scaled): clear of the minimap and quest text
POSES = [(0.08, 0.30), (0.18, 0.42), (0.28, 0.55), (0.38, 0.72), (0.48, 1.0)]  # (seconds after takeoff, opacity)
REG = "C:/Windows/Fonts/segoeui.ttf"


def main():
    samples = []
    for t in np.arange(ov.A_START, ov.A_END, 0.1):
        samples += [ov.one_frame(t), ov.one_frame(t + ov.B_OFFSET)]
    bg = np.median(np.stack(samples), axis=0).astype(np.uint8)
    img = ov.lift(bg)
    for dt, alpha in POSES:
        f = ov.one_frame(ov.A_TAKEOFF + ov.B_OFFSET + dt)
        img = ov.solid(img, ov.lift(f), ov.mask(f, bg) * alpha)
    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).crop(REGION).resize((1300, 372), Image.LANCZOS)

    fade = Image.new("L", im.size, 0)
    fd = ImageDraw.Draw(fade)
    for x in range(im.width):
        fd.line([(x, 0), (x, im.height)], fill=250 if x < 190 else max(0, int(250 * (1 - (x - 190) / 520) ** 0.8)) if x < 710 else 0)
    im = Image.composite(Image.new("RGB", im.size, (12, 14, 22)), im, fade)
    d = ImageDraw.Draw(im)
    big = ImageFont.truetype(ov.BOLD, 72)
    for xy, text, font, fill in (((48, 112), "Sprint Jump", big, "white"),
                                 ((48, 190), "Momentum", big, "white"),
                                 ((52, 286), "DragonSword: Awakening  ·  UE4SS", ImageFont.truetype(REG, 30), (230, 230, 230))):
        d.text(xy, text, font=font, fill=fill, stroke_width=3, stroke_fill=(0, 0, 0))
    im.save("media/banner_1300x372.png")
    print("banner ready")


if __name__ == "__main__":
    main()
