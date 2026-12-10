"""Overlay the vanilla and modded runs from one fixed-camera recording.

Both runs were driven by jump_rig.py (same start, same inputs, jump at the same world distance),
so with the fixed camera the only difference between them is the character.
Outputs (in media/):
  overlay_comparison.mp4  both characters in one shot: vanilla as a blue ghost, modded in colour
  jump_trail.png          both jumps as two strips, with a line at each landing

The times below (A_START ... A_LAND, B_OFFSET) and CROP are for the recording used for the
release media; for a new recording, find the takeoff frames and update them.
"""
import subprocess
import sys

import imageio_ffmpeg
import numpy as np
from PIL import Image, ImageDraw, ImageFont

SRC = sys.argv[1] if len(sys.argv) > 1 else sys.exit("usage: python overlay.py <recording.mp4>  (run from the repo root)")
FPS = 60
A_START, A_END = 1.00, 3.60        # vanilla run, seconds into the recording
B_OFFSET = 4.517                   # modded run = vanilla time + offset (aligned on takeoff)
A_TAKEOFF, A_LAND = 2.167, 2.876   # vanilla takeoff / landing in the recording
CROP = (230, 100, 1290, 726)       # x, y, w, h: leaves out the HUD, keeps the jump apex
BOLD = "C:/Windows/Fonts/segoeuib.ttf"
FF = imageio_ffmpeg.get_ffmpeg_exe()
W, H = CROP[2], CROP[3]


def frames(start, end):
    """Yield cropped RGB frames (uint8, HxWx3) from start to end seconds."""
    x, y, w, h = CROP
    cmd = [FF, "-hide_banner", "-loglevel", "error", "-ss", f"{start:.3f}", "-t", f"{end - start:.3f}", "-i", SRC,
           "-vf", f"crop={w}:{h}:{x}:{y}", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"]
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE)
    size = w * h * 3
    while True:
        buf = p.stdout.read(size)
        if len(buf) < size:
            break
        yield np.frombuffer(buf, np.uint8).reshape(h, w, 3)
    p.wait()


def one_frame(t):
    return next(frames(t, t + 1.0 / FPS + 0.001))


def lift(img):
    """Brighten the night scene for display."""
    return (255.0 * (img / 255.0) ** 0.7).astype(np.float32)


def mask(frame, bg, thresh=28.0):
    d = np.abs(frame.astype(np.int16) - bg.astype(np.int16)).max(axis=2).astype(np.float32)
    m = np.clip((d - thresh) / 25.0, 0, 1)
    # soften edges a little: 5x5 box blur via cumulative sums
    k = 2
    pad = np.pad(m, k, mode="edge")
    c = pad.cumsum(0).cumsum(1)
    c = np.pad(c, ((1, 0), (1, 0)))
    s = c[2 * k + 1:, 2 * k + 1:] - c[:-2 * k - 1, 2 * k + 1:] - c[2 * k + 1:, :-2 * k - 1] + c[:-2 * k - 1, :-2 * k - 1]
    return np.clip(s / (2 * k + 1) ** 2 * 1.6, 0, 1)[..., None]


BLUE = np.array([70, 150, 255], np.float32)


def ghost(base, frame, m, alpha=0.85):
    tinted = frame.astype(np.float32) * 0.35 + BLUE * 0.65
    return base * (1 - m * alpha) + tinted * (m * alpha)


def solid(base, frame, m):
    return base * (1 - m) + frame.astype(np.float32) * m


def label(img, items):
    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    for (xy, text, size, fill) in items:
        d.text(xy, text, font=ImageFont.truetype(BOLD, size), fill=fill, stroke_width=3, stroke_fill=(0, 0, 0))
    return im


def legend(img):
    return label(img, [((28, 22), "MODDED", 46, (255, 255, 255)),
                       ((250, 22), "VANILLA (blue ghost)", 46, (120, 180, 255))])


def main():
    # Clean background: per-pixel median over frames sampled from both runs (the character moves through).
    samples = []
    for t in np.arange(A_START, A_END, 0.1):
        samples.append(one_frame(t))
        samples.append(one_frame(t + B_OFFSET))
    bg = np.median(np.stack(samples), axis=0).astype(np.uint8)
    bgl = lift(bg)
    print("background ready", flush=True)

    # --- Overlay video: normal speed, then the jump again at 0.25x.
    enc = [FF, "-hide_banner", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
           "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p", "media/overlay_comparison.mp4"]
    out = subprocess.Popen(enc, stdin=subprocess.PIPE)
    composed = []
    for fa, fb in zip(frames(A_START, A_END), frames(A_START + B_OFFSET, A_END + B_OFFSET)):
        img = ghost(bgl, lift(fa), mask(fa, bg))
        img = solid(img, lift(fb), mask(fb, bg))
        composed.append(np.clip(img, 0, 255).astype(np.uint8))
    for img in composed:
        out.stdin.write(np.asarray(legend(img)).tobytes())
    i0, i1 = int((A_TAKEOFF - 0.25 - A_START) * FPS), int((A_LAND + 0.35 - A_START) * FPS)
    for img in composed[i0:i1]:
        frame = np.asarray(label(np.asarray(legend(img), np.float32), [((W - 330, 22), "0.25x speed", 46, (255, 220, 120))]))
        for _ in range(4):
            out.stdin.write(frame.tobytes())
    out.stdin.close()
    out.wait()
    print("video ready", flush=True)

    # --- Trail image: two strips (vanilla above, modded below), same framing, a few poses each,
    # with a line where each jump lands.
    ts = [A_TAKEOFF - 0.05, A_TAKEOFF + 0.20, A_TAKEOFF + 0.45, A_LAND + 0.02]
    band = (90, 590)  # rows of the crop that contain the jump
    strips, land_x = [], []
    for off in (0.0, B_OFFSET):
        img = bgl.copy()
        for i, t in enumerate(ts):
            f = one_frame(t + off)
            m = mask(f, bg)
            img = solid(img, lift(f), m * (1.0 if i == len(ts) - 1 else 0.75))
        mland = mask(one_frame(ts[-1] + off), bg)[..., 0]
        rows = slice(band[0], band[1])
        cols = mland[rows].sum(axis=0)
        cols[: W // 3] = 0  # ignore the pet/start area on the left
        land_x.append(int((cols * np.arange(W)).sum() / max(cols.sum(), 1)))
        strips.append(np.clip(img[rows], 0, 255).astype(np.uint8))
    sh = band[1] - band[0]
    sheet = Image.new("RGB", (W, sh * 2 + 8), (12, 12, 16))
    sheet.paste(Image.fromarray(strips[0]), (0, 0))
    sheet.paste(Image.fromarray(strips[1]), (0, sh + 8))
    d = ImageDraw.Draw(sheet)
    for x, col in ((land_x[0], (120, 180, 255)), (land_x[1], (255, 170, 80))):
        for y in range(0, sheet.height, 18):
            d.line([(x, y), (x, y + 10)], fill=col, width=4)
    f = ImageFont.truetype(BOLD, 44)
    for (xy, text, col) in (((84, 16), "VANILLA", (120, 180, 255)), ((84, sh + 24), "MODDED (+10%)", (255, 170, 80))):
        d.text(xy, text, font=f, fill=col, stroke_width=3, stroke_fill=(0, 0, 0))
    sheet.crop((60, 0, W, sheet.height)).save("media/jump_trail.png")  # drop a world quest marker at the left edge
    print("image ready, landing x:", land_x, flush=True)


if __name__ == "__main__":
    sys.exit(main())
