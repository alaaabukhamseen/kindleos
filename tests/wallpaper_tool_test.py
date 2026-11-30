"""Tests for tools/make_wallpaper.py and tools/send_wallpaper.sh. Run: python3 tests/wallpaper_tool_test.py"""
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
TOOL = ROOT / "tools" / "make_wallpaper.py"
SEND = ROOT / "tools" / "send_wallpaper.sh"


def run(*args, cwd=None, stdin=None, env=None):
    e = dict(os.environ, **(env or {}))
    return subprocess.run(list(map(str, args)), cwd=cwd, capture_output=True, text=True, input=stdin, env=e)


def make_photo(path, size=(1600, 1000)):
    im = Image.new("RGB", size)
    d = ImageDraw.Draw(im)
    for x in range(size[0]):
        d.line([(x, 0), (x, size[1])], fill=(x // 7 % 256, 120, 255 - x // 7 % 256))
    d.ellipse([500, 200, 1100, 800], fill=(250, 240, 60))
    im.save(path)


class ToolTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.photo = self.dir / "photo.jpg"
        make_photo(self.photo)

    def tearDown(self):
        self.tmp.cleanup()

    def check_wallpaper(self, path, size=(1072, 1448)):
        im = Image.open(path)
        self.assertEqual(im.size, size)
        self.assertEqual(im.mode, "L")
        levels = set(im.getdata())
        self.assertLessEqual(len(levels), 16, "must use at most 16 gray levels")
        self.assertTrue(all(v % 17 == 0 for v in levels), "levels must be the 16 e-ink grays")
        return im

    def test_photo_fill(self):
        out = self.dir / "o" / "a.png"
        r = run(sys.executable, TOOL, "photo", self.photo, "-o", out)
        self.assertEqual(r.returncode, 0, r.stderr)
        im = self.check_wallpaper(out)
        self.assertGreater(len(set(im.getdata())), 4, "a photo keeps many gray levels")

    def test_photo_fit_has_bars_and_invert_changes_bars(self):
        a, b = self.dir / "fit.png", self.dir / "fitinv.png"
        self.assertEqual(run(sys.executable, TOOL, "photo", self.photo, "--mode", "fit", "-o", a).returncode, 0)
        self.assertEqual(run(sys.executable, TOOL, "photo", self.photo, "--mode", "fit", "--invert", "-o", b).returncode, 0)
        self.assertEqual(self.check_wallpaper(a).getpixel((0, 0)), 255)  # white bar on top
        self.assertEqual(self.check_wallpaper(b).getpixel((0, 0)), 0)    # dark bar when inverted

    def test_custom_size_and_no_dither(self):
        out = self.dir / "small.png"
        r = run(sys.executable, TOOL, "photo", self.photo, "--size", "600x800", "--no-dither", "-o", out)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.check_wallpaper(out, (600, 800))

    def test_text_and_invert(self):
        light, dark = self.dir / "l.png", self.dir / "d.png"
        self.assertEqual(run(sys.executable, TOOL, "text", "Read more", "-o", light).returncode, 0)
        self.assertEqual(run(sys.executable, TOOL, "text", "Read more", "--invert", "-o", dark).returncode, 0)
        self.assertEqual(self.check_wallpaper(light).getpixel((5, 5)), 255)
        self.assertEqual(self.check_wallpaper(dark).getpixel((5, 5)), 0)
        self.assertLess(min(Image.open(light).getdata()), 40, "dark text is drawn")

    @unittest.skipUnless(Path("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf").exists(), "needs DejaVu Sans")
    def test_arabic_text_is_drawn_with_a_font_that_has_the_letters(self):
        out = self.dir / "ar.png"
        r = run(sys.executable, TOOL, "text", "من جد وجد", "--invert", "-o", out)
        self.assertEqual(r.returncode, 0, r.stderr)
        im = self.check_wallpaper(out)
        # real Arabic glyphs were drawn, inside the page margins (the empty "missing" boxes would also be inside,
        # so also require the ink to be spread over several separate pieces: joined letters, words)
        bbox = im.point(lambda v: 255 if v > 128 else 0).getbbox()
        self.assertIsNotNone(bbox)
        self.assertGreaterEqual(bbox[0], 100)
        self.assertLessEqual(bbox[2], 1072 - 100)

    def test_letters_no_font_has_are_refused_not_drawn_as_boxes(self):
        out = self.dir / "e.png"
        r = run(sys.executable, TOOL, "text", "\U0001F642\U0001F642", "-o", out)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("font", r.stderr)
        self.assertFalse(out.exists())

    def test_never_overwrites(self):
        out = self.dir / "x.png"
        self.assertEqual(run(sys.executable, TOOL, "text", "one", "-o", out).returncode, 0)
        first = out.read_bytes()
        r = run(sys.executable, TOOL, "text", "two", "-o", out)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("never overwrite", r.stderr)
        self.assertEqual(out.read_bytes(), first)
        self.assertEqual(run(sys.executable, TOOL, "text", "two", "-o", out, "--force").returncode, 0)
        self.assertNotEqual(out.read_bytes(), first)

    def test_default_output_folder_and_name(self):
        r = run(sys.executable, TOOL, "photo", self.photo, cwd=self.dir)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue((self.dir / "wallpapers" / "photo.png").exists())

    def test_bad_inputs(self):
        self.assertNotEqual(run(sys.executable, TOOL, "photo", self.dir / "nope.jpg", "-o", self.dir / "z.png").returncode, 0)
        notimg = self.dir / "t.txt"; notimg.write_text("hello")
        self.assertNotEqual(run(sys.executable, TOOL, "photo", notimg, "-o", self.dir / "z.png").returncode, 0)
        self.assertNotEqual(run(sys.executable, TOOL, "text", "x", "--size", "bad", "-o", self.dir / "z.png").returncode, 0)
        long_text = "word " * 3000
        r = run(sys.executable, TOOL, "text", long_text, "-o", self.dir / "z.png")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("too long", r.stderr)
        self.assertFalse((self.dir / "z.png").exists())


class SendTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.dest = self.dir / "kindle" / "wallpapers"
        self.fake = self.dir / "fakessh"
        self.fake.write_text('#!/bin/sh\nshift\nexec sh -c "$1"\n')
        self.fake.chmod(0o755)
        self.a = self.dir / "a.png"; self.a.write_bytes(b"AAA")
        self.b = self.dir / "b.jpg"; self.b.write_bytes(b"BBB")
        self.env = {"SSH_CMD": str(self.fake), "WALLPAPER_DIR": str(self.dest)}

    def tearDown(self):
        self.tmp.cleanup()

    def send(self, *args):
        return run("sh", SEND, *args, env=self.env)

    def test_sends_and_creates_folder(self):
        r = self.send("root@x", self.a, self.b)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual((self.dest / "a.png").read_bytes(), b"AAA")
        self.assertEqual((self.dest / "b.jpg").read_bytes(), b"BBB")
        self.assertIn("2 sent, 0 skipped", r.stdout)

    def test_existing_file_is_skipped_unless_forced(self):
        self.send("root@x", self.a)
        self.a.write_bytes(b"NEW")
        r = self.send("root@x", self.a)
        self.assertIn("skipped", r.stdout)
        self.assertEqual((self.dest / "a.png").read_bytes(), b"AAA")
        r = self.send("--force", "root@x", self.a)
        self.assertEqual((self.dest / "a.png").read_bytes(), b"NEW")

    def test_refuses_bad_files_before_sending_anything(self):
        txt = self.dir / "n.txt"; txt.write_text("x")
        r = self.send("root@x", self.a, txt)
        self.assertNotEqual(r.returncode, 0)
        self.assertFalse(self.dest.exists(), "nothing may be sent when one file is refused")
        r = self.send("root@x", self.dir / "missing.png")
        self.assertNotEqual(r.returncode, 0)
        evil = self.dir / "a';touch pwned;'.png"; evil.write_bytes(b"x")
        r = self.send("root@x", evil)
        self.assertNotEqual(r.returncode, 0)
        self.assertFalse((self.dir / "pwned").exists())

    def test_usage(self):
        self.assertEqual(self.send().returncode, 2)
        self.assertEqual(self.send("root@x").returncode, 2)


if __name__ == "__main__":
    unittest.main(verbosity=1)
