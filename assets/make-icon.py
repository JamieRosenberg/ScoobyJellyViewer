"""Regenerates assets/icon.png: the mascot's head on a round egg body, in its own colours, on a cream tile.
Usage: python3 make-icon.py <mascot.png> <out-dir>   (needs Pillow)"""
import math, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops

SRC, OUT = sys.argv[1], sys.argv[2]
S, SS = 1024, 4  # supersample for smooth edges
dog = Image.open(SRC).convert("RGBA")
BLACK = dog.getpixel((95, 620))[:3]
CREAM = dog.getpixel((270, 620))[:3]
CUT = 480  # below the ear tips: the crop edge falls inside the new body
head = dog.crop((0, 0, dog.width, CUT))
fade = Image.new("L", head.size, 255)
for y in range(CUT - 14, CUT):  # tiny blend; the chest below is drawn to match the crop edge exactly
    ImageDraw.Draw(fade).line([(0, y), (head.width, y)], fill=int(255 * (CUT - y) / 14))
head.putalpha(ImageChops.multiply(head.getchannel("A"), fade))


def shape(cx, cy, a, b, top_wide=0.10, dent=0.0, n=720):
    """Egg outline (wider at the top by top_wide); dent > 0 pushes the left side in like a jellybean."""
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        s = math.sin(t)  # -1 top, +1 bottom
        x = a * math.cos(t) * (1 - top_wide * s)
        if dent and math.cos(t) < 0:
            x += dent * a * math.exp(-((s - 0.1) / 0.6) ** 2) * -math.cos(t)
        pts.append(((cx + x) * SS, (cy + b * s) * SS))
    return pts


def figure(dent):
    big = Image.new("RGBA", (S * SS, S * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    k = 560 / dog.width
    x0, top = (S - 560) / 2, 30
    seam = top + (CUT - 1) * k
    # body: a round egg whose width at the seam covers the mascot's black sides (x 74-473 there)
    d.polygon(shape(x0 + 273.5 * k, seam + 70, 300, 255, top_wide=0.06, dent=dent), fill=BLACK + (255,))
    # chest: starts exactly as wide as the mascot's cream at the seam (x 156-411), then rounds off below
    cx, half = x0 + 273.5 * k, 132 * k  # centred on the body (the original chest sits 10px right)
    pts = [((cx + half * math.cos(t) * (1 + 0.12 * math.sin(t))) * SS, (seam + 215 * math.sin(t)) * SS)
           for t in [math.pi * i / 360 for i in range(361)]]
    pts = [((cx + half) * SS, (seam - 60) * SS)] + pts + [((cx - half) * SS, (seam - 60) * SS)]  # reach up behind the faded neck
    d.polygon(pts, fill=CREAM + (255,))
    img = big.resize((S, S), Image.LANCZOS)
    img.alpha_composite(head.resize((560, int(CUT * k)), Image.LANCZOS), (int(x0), top))
    return img


def fit(img, box=820):  # trim and centre in a 1024 canvas
    bb = img.getbbox()
    c = img.crop(bb)
    k = box / max(c.size)
    c = c.resize((int(c.width * k), int(c.height * k)), Image.LANCZOS)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.alpha_composite(c, ((S - c.width) // 2, (S - c.height) // 2))
    return out


def tile(img, top, bottom):
    grad = Image.new("RGBA", (S, S))
    gd = ImageDraw.Draw(grad)
    for y in range(S):
        t = y / S
        gd.line([(0, y), (S, y)], fill=tuple(int(p + (q - p) * t) for p, q in zip(top, bottom)) + (255,))
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).rounded_rectangle((100, 100, 924, 924), radius=185, fill=255)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(grad, (0, 0), m)
    out.alpha_composite(fit(img, 700))
    return out


tile(fit(figure(0.0)), (255, 247, 236), (243, 226, 204)).save(f"{OUT}/icon.png")
print("wrote", f"{OUT}/icon.png")
