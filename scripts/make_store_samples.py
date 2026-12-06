"""Writes a believable camera roll for App Store screenshots: drawn landscapes
(sky, sun, layered hills, water) and screenshot-like images (chats, notes),
dated across many months. Everything is drawn here; no outside images.
Usage: python3 scripts/make_store_samples.py <out dir>"""
import colorsys, os, random, sys
from PIL import Image, ImageDraw, ImageFilter

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
rng = random.Random(42)

def hsv(h, s, v):
    return tuple(int(c * 255) for c in colorsys.hsv_to_rgb(h % 1, s, v))

def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

def landscape(w, h):
    hue = rng.random()
    sky_top, sky_low = hsv(hue, 0.45, 0.95), hsv(hue + 0.08, 0.35, 1.0)
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    horizon = int(h * rng.uniform(0.45, 0.62))
    for y in range(horizon):
        d.line([(0, y), (w, y)], fill=lerp(sky_top, sky_low, y / horizon))
    # sun with a soft glow
    sx, sy, r = rng.randint(w // 5, 4 * w // 5), rng.randint(horizon // 4, horizon - 60), rng.randint(40, 90)
    glow = Image.new("L", (w, h), 0)
    ImageDraw.Draw(glow).ellipse([sx - r * 3, sy - r * 3, sx + r * 3, sy + r * 3], fill=110)
    glow = glow.filter(ImageFilter.GaussianBlur(r))
    img.paste(Image.new("RGB", (w, h), (255, 245, 220)), (0, 0), glow)
    d = ImageDraw.Draw(img)
    d.ellipse([sx - r, sy - r, sx + r, sy + r], fill=(255, 248, 228))
    # hills, far to near, darker as they come closer
    layers = rng.randint(3, 4)
    for i in range(layers):
        t = (i + 1) / (layers + 1)
        base = horizon - int(h * 0.18 * (1 - t)) + int(h * 0.12 * t)
        colour = lerp(lerp(sky_low, hsv(hue + 0.45, 0.5, 0.55), 0.35 + 0.5 * t), (20, 30, 35), t * 0.55)
        pts, y = [(0, h)], base
        for x in range(0, w + 40, 40):
            y += rng.randint(-26, 26)
            y = max(base - 120, min(base + 60, y))
            pts.append((x, y))
        pts.append((w, h))
        d.polygon(pts, fill=colour)
    if rng.random() < 0.5:   # water in front
        top = int(h * 0.78)
        for y in range(top, h):
            d.line([(0, y), (w, y)], fill=lerp(lerp(sky_low, (30, 60, 90), 0.4), (20, 40, 70), (y - top) / (h - top)))
    return img.filter(ImageFilter.GaussianBlur(0.6))

def chat(w, h):
    dark = rng.random() < 0.3
    bg, other, mine = ((0, 0, 0), (38, 38, 41), (10, 132, 255)) if dark else ((255, 255, 255), (233, 233, 235), (10, 132, 255))
    img = Image.new("RGB", (w, h), bg)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w, 260], fill=(28, 28, 30) if dark else (246, 246, 246))
    d.ellipse([w // 2 - 50, 120, w // 2 + 50, 220], fill=hsv(rng.random(), 0.4, 0.85))
    y = 320
    while y < h - 260:
        right = rng.random() < 0.5
        bw, bh = rng.randint(380, 760), rng.choice([110, 160, 210])
        x0 = w - 60 - bw if right else 60
        d.rounded_rectangle([x0, y, x0 + bw, y + bh], 48, fill=mine if right else other)
        for k in range(bh // 55):
            lw = rng.randint(bw // 2, bw - 80)
            d.rounded_rectangle([x0 + 40, y + 36 + k * 50, x0 + 40 + lw, y + 56 + k * 50], 10,
                                fill=(255, 255, 255) if right else ((90, 90, 95) if dark else (120, 120, 125)))
        y += bh + rng.randint(24, 60)
    d.rounded_rectangle([50, h - 200, w - 50, h - 110], 45, outline=(80, 80, 85), width=3)
    return img

def note(w, h):
    img = Image.new("RGB", (w, h), (255, 252, 240))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w, 300], fill=(250, 246, 232))
    d.rounded_rectangle([80, 380, 80 + rng.randint(500, 800), 450], 14, fill=(40, 40, 40))
    y = 540
    while y < h - 200:
        if rng.random() < 0.15:
            y += 60
            continue
        d.rounded_rectangle([80, y, 80 + rng.randint(400, w - 200), y + 28], 10, fill=(150, 150, 150))
        y += 64
    return img

def save(img, n, year, month, day):
    stamp = f"{year}:{month:02d}:{day:02d} {rng.randint(8, 21):02d}:{rng.randint(0, 59):02d}:00"
    exif = img.getexif()
    exif[306] = stamp
    exif.get_ifd(0x8769)[36867] = stamp
    exif.get_ifd(0x8769)[36868] = stamp
    img.save(os.path.join(out, f"store{n:03d}.jpg"), quality=90, exif=exif)

months = [(2026, 11, 14), (2026, 10, 11), (2026, 9, 9), (2026, 8, 12), (2026, 7, 10), (2026, 6, 8),
          (2026, 4, 7), (2026, 2, 6), (2025, 12, 9), (2025, 10, 6), (2025, 7, 8), (2025, 5, 5)]
n = 0
for year, month, count in months:
    for i in range(count):
        n += 1
        kind = rng.random()
        if kind < 0.6:
            img = landscape(1200, 1600) if rng.random() < 0.75 else landscape(1600, 1200)
        elif kind < 0.85:
            img = chat(1179, 2556)
        else:
            img = note(1179, 2556)
        save(img, n, year, month, 1 + (i * 2) % 27)
print("wrote", n, "store samples")
