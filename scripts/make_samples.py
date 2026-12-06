"""Writes dated sample JPEGs for the CI simulator: a spread of months, portrait
and landscape, so the month list and swipe deck have something to show."""
import colorsys, os, random, sys
from PIL import Image, ImageDraw

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
random.seed(7)
months = [(2026, 11, 9), (2026, 10, 6), (2026, 8, 4), (2026, 3, 5), (2025, 12, 3)]
n = 0
for year, month, count in months:
    for i in range(count):
        portrait = random.random() < 0.7
        w, h = (900, 1200) if portrait else (1200, 900)
        hue = random.random()
        top = tuple(int(c * 255) for c in colorsys.hsv_to_rgb(hue, 0.45, 0.95))
        bottom = tuple(int(c * 255) for c in colorsys.hsv_to_rgb((hue + 0.12) % 1, 0.7, 0.55))
        img = Image.new("RGB", (w, h))
        d = ImageDraw.Draw(img)
        for y in range(h):
            t = y / h
            d.line([(0, y), (w, y)], fill=tuple(int(top[k] + (bottom[k] - top[k]) * t) for k in range(3)))
        for _ in range(4):
            r = random.randint(60, 220)
            x, y = random.randint(0, w), random.randint(0, h)
            d.ellipse([x - r, y - r, x + r, y + r], fill=tuple(min(255, c + 40) for c in top))
        stamp = f"{year}:{month:02d}:{1 + i * 3:02d} {10 + i}:15:00"
        exif = img.getexif()
        exif[306] = stamp
        exif.get_ifd(0x8769)[36867] = stamp
        exif.get_ifd(0x8769)[36868] = stamp
        n += 1
        img.save(os.path.join(out, f"sample{n:02d}.jpg"), quality=88, exif=exif)
print("wrote", n, "samples")
