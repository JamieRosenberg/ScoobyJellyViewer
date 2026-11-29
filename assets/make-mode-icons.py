"""Makes the badged icons from icon.png: the app itself (dark badge with a >_ prompt), the mirror (orange badge with a phone)
and the second screen (orange badge with a monitor).
Usage: python3 make-mode-icons.py <icon.png> <out-dir>   (needs Pillow)"""
import sys
from PIL import Image, ImageDraw

SRC, OUT = sys.argv[1], sys.argv[2]
ORANGE, WHITE, INK, PROMPT = (222, 96, 24), (255, 255, 255), (29, 27, 25), (239, 122, 51)
SS = 4  # supersample for smooth edges


def badged(kind):
    base = Image.open(SRC).convert("RGBA").resize((1024 * SS, 1024 * SS), Image.LANCZOS)
    d = ImageDraw.Draw(base)
    s = lambda *v: [x * SS for x in v]
    cx, cy, r, lw = 800, 800, 175, 26
    d.ellipse(s(cx - r - 14, cy - r - 14, cx + r + 14, cy + r + 14), fill=WHITE)
    d.ellipse(s(cx - r, cy - r, cx + r, cy + r), fill=INK if kind == "app" else ORANGE)
    if kind == "app":
        h = 190
        d.line(s(cx - h * 0.45, cy - h * 0.3, cx - h * 0.1, cy, cx - h * 0.45, cy + h * 0.3), fill=PROMPT, width=30 * SS, joint="curve")
        d.line(s(cx, cy + h * 0.3, cx + h * 0.42, cy + h * 0.3), fill=PROMPT, width=30 * SS)
    elif kind == "phone":
        h = 200; w = h * 0.55
        d.rounded_rectangle(s(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2), radius=h * 0.12 * SS, outline=WHITE, width=lw * SS)
        d.line(s(cx - w * 0.18, cy + h * 0.36, cx + w * 0.18, cy + h * 0.36), fill=WHITE, width=lw // 2 * SS)
    else:
        w = 220; h = w * 0.62; cy += 10; top = cy - h / 2 - w * 0.08; bot = cy + h / 2 - w * 0.08
        d.rounded_rectangle(s(cx - w / 2, top, cx + w / 2, bot), radius=w * 0.06 * SS, outline=WHITE, width=lw * SS)
        d.line(s(cx, bot, cx, bot + w * 0.14), fill=WHITE, width=lw * SS)
        d.line(s(cx - w * 0.2, bot + w * 0.16, cx + w * 0.2, bot + w * 0.16), fill=WHITE, width=lw * SS)
    return base.resize((1024, 1024), Image.LANCZOS)


for kind in ("app", "phone", "desktop"):
    badged(kind).save(f"{OUT}/icon-{kind}.png")
    print("wrote", f"{OUT}/icon-{kind}.png")
