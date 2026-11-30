#!/usr/bin/env python3
"""Make a Kindle wallpaper (sleep screen) from a photo or from text.

The result is a grayscale PNG with 16 gray levels, the size of the Kindle screen
(Paperwhite 4: 1072x1448), so it looks sharp and nothing is stretched.

  make_wallpaper.py photo holiday.jpg                   photo, cropped to fill the screen
  make_wallpaper.py photo logo.png --mode fit           whole picture, no cropping (white bars)
  make_wallpaper.py text "Read more. Scroll less."      text, centred, auto-sized
  make_wallpaper.py text "من جد وجد" --invert           white text on black (right-to-left works)

Outputs go to ./wallpapers/ by default. An existing file is never overwritten (use --force).
"""
import argparse
import re
import sys
import textwrap
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFont, ImageOps

SIZE = (1072, 1448)
FONT_CANDIDATES = [  # first one that has every letter of the text wins
    "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSerif-Regular.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf",
]


def sixteen_grays(img, dither=True):
    """Reduce to the 16 gray levels the e-ink screen can show (optionally with dithering)."""
    img = img.convert("L")
    if not dither:
        return img.point(lambda v: min(255, round(v / 17) * 17))  # nearest of 0, 17, ... 255 (white stays white)
    palette = Image.new("P", (1, 1))
    palette.putpalette([v for level in range(16) for v in (level * 17,) * 3] + [0] * (768 - 48))
    return img.convert("RGB").quantize(palette=palette, dither=Image.Dither.FLOYDSTEINBERG).convert("L")


def photo_wallpaper(path, size, mode, invert, brightness, contrast, dither):
    img = ImageOps.exif_transpose(Image.open(path))
    img = img.convert("L")
    img = ImageOps.autocontrast(img, cutoff=1)
    if brightness != 1.0:
        img = ImageEnhance.Brightness(img).enhance(brightness)
    if contrast != 1.0:
        img = ImageEnhance.Contrast(img).enhance(contrast)
    if mode == "fill":
        img = ImageOps.fit(img, size, Image.LANCZOS)
    else:  # fit: keep the whole picture
        background = 0 if invert else 255
        fitted = ImageOps.contain(img, size, Image.LANCZOS)
        canvas = Image.new("L", size, background)
        canvas.paste(fitted, ((size[0] - fitted.width) // 2, (size[1] - fitted.height) // 2))
        img = canvas
    if invert and mode == "fill":
        img = ImageOps.invert(img)
    return sixteen_grays(img, dither)


def covers(font_file, text):
    """True when the font has a real glyph for every letter of the text (not the empty 'missing' box)."""
    try:
        font = ImageFont.truetype(font_file, 48)
    except OSError:
        return False

    def draw(ch):
        im = Image.new("L", (90, 90), 0)
        ImageDraw.Draw(im).text((10, 10), ch, font=font, fill=255)
        return im.tobytes()

    missing_box = draw("\uffff")
    return all(draw(ch) != missing_box for ch in set(text) if not ch.isspace())


def find_font(path, text=""):
    if path:
        return path
    candidates = [c for c in FONT_CANDIDATES if Path(c).exists()]
    for candidate in candidates:
        if covers(candidate, text):
            return candidate
    # ask fontconfig for a font that has the first letter we are missing
    import shutil
    import subprocess
    if shutil.which("fc-match"):
        for ch in sorted(set(text)):
            if ch.isspace():
                continue
            out = subprocess.run(["fc-match", "-f", "%{file}", f":charset={ord(ch):x}"],
                                 capture_output=True, text=True).stdout.strip()
            if out and covers(out, text):
                return out
    sys.exit("No installed font has all the letters of this text. Pass one with --font /path/to/font.ttf")


def wrap_lines(draw, text, font, max_width):
    lines = []
    for paragraph in text.split("\n"):
        words, line = paragraph.split(), ""
        if not words:
            lines.append("")
            continue
        for word in words:
            trial = (line + " " + word).strip()
            if draw.textlength(trial, font=font) <= max_width or not line:
                line = trial
            else:
                lines.append(line)
                line = word
        lines.append(line)
    return lines


def text_wallpaper(text, size, invert, font_path, author, dither):
    fg, bg = (255, 0) if invert else (0, 255)
    img = Image.new("L", size, bg)
    draw = ImageDraw.Draw(img)
    margin = int(size[0] * 0.10)
    box_w, box_h = size[0] - 2 * margin, size[1] - 2 * margin - (90 if author else 0)
    font_file = find_font(font_path, text + (author or ""))
    chosen = None
    for px in range(240, 27, -4):  # biggest font that fits the box
        font = ImageFont.truetype(font_file, px)
        lines = wrap_lines(draw, text, font, box_w)
        line_h = int(px * 1.35)
        if len(lines) * line_h <= box_h:
            chosen = (font, lines, line_h)
            break
    if chosen is None:
        sys.exit("The text is too long to fit on one screen. Shorten it.")
    font, lines, line_h = chosen
    top = margin + (box_h - len(lines) * line_h) // 2
    for i, line in enumerate(lines):
        w = draw.textlength(line, font=font)
        draw.text(((size[0] - w) / 2, top + i * line_h), line, font=font, fill=fg)
    if author:
        small = ImageFont.truetype(font_file, 40)
        w = draw.textlength(author, font=small)
        draw.text(((size[0] - w) / 2, size[1] - margin - 50), author, font=small, fill=fg)
    return sixteen_grays(img, dither)


def slug(text):
    s = re.sub(r"[^\w]+", "-", text.strip().lower(), flags=re.UNICODE).strip("-")
    return (s or "wallpaper")[:40]


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="kind", required=True)
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("-o", "--output", help="output file (default: wallpapers/<name>.png)")
    common.add_argument("--size", default=f"{SIZE[0]}x{SIZE[1]}", help="WIDTHxHEIGHT (default: %(default)s)")
    common.add_argument("--invert", action="store_true", help="dark background")
    common.add_argument("--no-dither", action="store_true", help="flat gray levels instead of dithering")
    common.add_argument("--force", action="store_true", help="overwrite an existing output file")
    p = sub.add_parser("photo", parents=[common], help="wallpaper from a picture")
    p.add_argument("image")
    p.add_argument("--mode", choices=["fill", "fit"], default="fill", help="fill = crop to cover, fit = whole picture")
    p.add_argument("--brightness", type=float, default=1.0, help="e-ink looks darker: try 1.1 to 1.3")
    p.add_argument("--contrast", type=float, default=1.0)
    t = sub.add_parser("text", parents=[common], help="wallpaper from text")
    t.add_argument("text")
    t.add_argument("--font", help="path of a .ttf font (default: DejaVu Serif)")
    t.add_argument("--author", help="small line at the bottom")
    a = ap.parse_args(argv)

    try:
        w, h = (int(x) for x in a.size.lower().split("x"))
        assert w >= 100 and h >= 100
    except Exception:
        sys.exit("--size must look like 1072x1448")

    if a.kind == "photo":
        src = Path(a.image)
        if not src.is_file():
            sys.exit(f"Picture not found: {src}")
        try:
            img = photo_wallpaper(src, (w, h), a.mode, a.invert, a.brightness, a.contrast, not a.no_dither)
        except OSError as e:
            sys.exit(f"Could not read {src} as a picture: {e}")
        default_name = f"{slug(src.stem)}.png"
    else:
        img = text_wallpaper(a.text, (w, h), a.invert, a.font, a.author, not a.no_dither)
        default_name = f"{slug(a.text)}.png"

    out = Path(a.output) if a.output else Path("wallpapers") / default_name
    if out.exists() and not a.force:
        sys.exit(f"{out} already exists. I never overwrite; pick another name or add --force.")
    out.parent.mkdir(parents=True, exist_ok=True)
    img.save(out, "PNG", optimize=True)
    print(f"Saved {out} ({w}x{h}, 16 grays, {out.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
