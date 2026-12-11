"""Tests for tools/sign_update.py and the installer's update-key step. Run: python3 tests/sign_update_test.py"""
import json
import os
import stat
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SIGN = ROOT / "tools" / "sign_update.py"
INSTALL = ROOT / "install_to_kindle.sh"

# The contract with the Kindle side (tests/updatecore_test.lua pins the same value).
VECTOR_KEY = "00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff"
VECTOR_MAC = "d0c484b8456bc4252187d84a3edc1862e3cbff0f70439fd359aa1d01ec72d012"


def run(*args, env=None, stdin=None, cwd=None):
    e = dict(os.environ, **(env or {}))
    return subprocess.run([str(a) for a in args], capture_output=True, text=True, env=e, input=stdin, cwd=cwd)


def make_release_zip(path, version, inside_version=None, extra=None):
    inside_version = inside_version or version
    with zipfile.ZipFile(path, "w") as z:
        z.writestr(f"kindleos-{version}/VERSION", version + "\n")
        z.writestr(f"kindleos-{version}/kindleos.koplugin/kindleos/version.lua", f'return "{inside_version}"\n')
        z.writestr(f"kindleos-{version}/kindleos.koplugin/main.lua", "return {}\n")
        for name, data in (extra or {}).items():
            z.writestr(name, data)


class SignTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.keyfile = self.dir / "cfg" / "update.key"
        self.env = {"KINDLEOS_KEY_FILE": str(self.keyfile)}

    def tearDown(self):
        self.tmp.cleanup()

    def test_pinned_vector_matches_the_kindle_contract(self):
        sys.path.insert(0, str(ROOT / "tools"))
        import sign_update
        self.assertEqual(sign_update.mac(VECTOR_KEY, "1.2.3", "ab" * 32, 12345), VECTOR_MAC)

    def test_ensure_key_creates_a_private_random_key_once(self):
        r = run(sys.executable, "-I", SIGN, "--ensure-key", env=self.env)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout.strip(), str(self.keyfile))
        text = self.keyfile.read_text().strip()
        self.assertRegex(text, r"^[0-9a-f]{64}$")
        self.assertEqual(stat.S_IMODE(self.keyfile.stat().st_mode), 0o600)
        self.assertEqual(stat.S_IMODE(self.keyfile.parent.stat().st_mode), 0o700)
        r2 = run(sys.executable, "-I", SIGN, "--ensure-key", env=self.env)
        self.assertEqual(r2.returncode, 0)
        self.assertEqual(self.keyfile.read_text().strip(), text, "an existing key is never replaced")
        self.assertNotIn(text, r.stdout + r.stderr + r2.stdout + r2.stderr, "the key is never printed")

    def test_two_keys_are_different(self):
        run(sys.executable, "-I", SIGN, "--ensure-key", env=self.env)
        other = {"KINDLEOS_KEY_FILE": str(self.dir / "other.key")}
        run(sys.executable, "-I", SIGN, "--ensure-key", env=other)
        self.assertNotEqual(self.keyfile.read_text(), (self.dir / "other.key").read_text())

    def test_a_broken_key_file_is_refused_and_left_alone(self):
        self.keyfile.parent.mkdir(parents=True)
        self.keyfile.write_text("not a key\n")
        r = run(sys.executable, "-I", SIGN, "--ensure-key", env=self.env)
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(self.keyfile.read_text(), "not a key\n")

    def test_sign_writes_a_json_the_kindle_can_check(self):
        run(sys.executable, "-I", SIGN, "--ensure-key", env=self.env)
        z = self.dir / "kindleos-0.2.1.zip"
        make_release_zip(z, "0.2.1")
        r = run(sys.executable, "-I", SIGN, "sign", z, "--notes", "Faster chess", env=self.env)
        self.assertEqual(r.returncode, 0, r.stderr)
        doc = json.loads((self.dir / "kindleos-0.2.1.json").read_text())
        self.assertEqual(set(doc), {"version", "file", "sha256", "size", "notes", "mac"})
        self.assertEqual(doc["version"], "0.2.1")
        self.assertEqual(doc["file"], "kindleos-0.2.1.zip")
        self.assertEqual(doc["size"], z.stat().st_size)
        self.assertEqual(doc["notes"], "Faster chess")
        sys.path.insert(0, str(ROOT / "tools"))
        import sign_update
        self.assertEqual(doc["mac"], sign_update.mac(self.keyfile.read_text().strip(), "0.2.1", doc["sha256"], doc["size"]))
        self.assertNotIn(self.keyfile.read_text().strip(), (self.dir / "kindleos-0.2.1.json").read_text())

    def test_sign_refuses_bad_input(self):
        run(sys.executable, "-I", SIGN, "--ensure-key", env=self.env)
        bad_name = self.dir / "release.zip"; make_release_zip(bad_name, "0.2.1")
        self.assertNotEqual(run(sys.executable, "-I", SIGN, "sign", bad_name, env=self.env).returncode, 0)
        mismatch = self.dir / "kindleos-0.3.0.zip"; make_release_zip(mismatch, "0.3.0", inside_version="0.2.9")
        r = run(sys.executable, "-I", SIGN, "sign", mismatch, env=self.env)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("something else", r.stderr)
        empty = self.dir / "kindleos-0.4.0.zip"
        with zipfile.ZipFile(empty, "w") as z: z.writestr("x.txt", "x")
        self.assertNotEqual(run(sys.executable, "-I", SIGN, "sign", empty, env=self.env).returncode, 0)
        notzip = self.dir / "kindleos-0.5.0.zip"; notzip.write_text("hello")
        self.assertNotEqual(run(sys.executable, "-I", SIGN, "sign", notzip, env=self.env).returncode, 0)
        big = self.dir / "kindleos-0.6.0.zip"
        make_release_zip(big, "0.6.0", extra={"kindleos-0.6.0/kindleos.koplugin/big.bin": os.urandom(6 * 1024 * 1024)})
        r = run(sys.executable, "-I", SIGN, "sign", big, env=self.env)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("5 MB", r.stderr)
        for n in ("kindleos-0.3.0", "kindleos-0.4.0", "kindleos-0.5.0", "kindleos-0.6.0", "release"):
            self.assertFalse((self.dir / f"{n}.json").exists(), "nothing is written for refused input")

    def test_sign_without_a_key_and_never_overwrites(self):
        z = self.dir / "kindleos-0.2.1.zip"; make_release_zip(z, "0.2.1")
        r = run(sys.executable, "-I", SIGN, "sign", z, env=self.env)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("No update key", r.stderr)
        run(sys.executable, "-I", SIGN, "--ensure-key", env=self.env)
        self.assertEqual(run(sys.executable, "-I", SIGN, "sign", z, env=self.env).returncode, 0)
        first = (self.dir / "kindleos-0.2.1.json").read_text()
        r = run(sys.executable, "-I", SIGN, "sign", z, "--notes", "other", env=self.env)
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual((self.dir / "kindleos-0.2.1.json").read_text(), first)
        self.assertEqual(run(sys.executable, "-I", SIGN, "sign", z, "--notes", "other", "--force", env=self.env).returncode, 0)


class InstallerKeyTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.kr = self.dir / "kr"
        (self.kr / "plugins").mkdir(parents=True)
        (self.kr / "settings").mkdir()
        (self.dir / "docs").mkdir()
        fake = self.dir / "fakessh"
        fake.write_text('#!/bin/sh\nshift\nexec sh -c "$1"\n')
        fake.chmod(0o755)
        self.keyfile = self.dir / "pc" / "update.key"
        self.env = {"SSH_CMD": str(fake), "KOREADER_DIR": str(self.kr), "DOCS_DIR": str(self.dir / "docs"),
                    "KPM_BIN": "/bin/true", "KINDLEOS_KEY_FILE": str(self.keyfile)}
        self.remote_key = self.kr / "settings" / "kindleos_update.key"

    def tearDown(self):
        self.tmp.cleanup()

    def install(self):
        return run("sh", INSTALL, "root@x", env=self.env, stdin="y\n")

    def test_first_install_creates_the_key_and_copies_it_privately(self):
        r = self.install()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        pc = self.keyfile.read_text().strip()
        self.assertRegex(pc, r"^[0-9a-f]{64}$")
        self.assertEqual(self.remote_key.read_text().strip(), pc)
        self.assertEqual(stat.S_IMODE(self.remote_key.stat().st_mode), 0o600)
        self.assertNotIn(pc, r.stdout + r.stderr, "the key is never printed")
        self.assertTrue((self.kr / "plugins" / "kindleos.koplugin" / "main.lua").exists())
        self.assertTrue((self.dir / "docs" / "KindleOS.sh").exists())
        safe = self.dir / "docs" / "KindleOS Safe Mode.sh"
        self.assertTrue(safe.exists(), "the Safe Mode book is added too")
        self.assertIn("kindleos_safe_mode", safe.read_text())

    def test_second_install_keeps_the_same_key(self):
        self.install()
        key = self.remote_key.read_text()
        r = self.install()
        self.assertEqual(r.returncode, 0)
        self.assertEqual(self.remote_key.read_text(), key)
        self.assertIn("already has your update key", r.stdout)

    def test_a_different_key_on_the_kindle_is_never_replaced(self):
        self.remote_key.write_text("f" * 64 + "\n")
        r = self.install()
        self.assertEqual(r.returncode, 0)
        self.assertEqual(self.remote_key.read_text(), "f" * 64 + "\n")
        self.assertIn("WARNING", r.stdout)

    def test_saying_no_changes_nothing(self):
        r = run("sh", INSTALL, "root@x", env=self.env, stdin="n\n")
        self.assertEqual(r.returncode, 0)
        self.assertFalse(self.remote_key.exists())
        self.assertFalse(self.keyfile.exists())
        self.assertFalse((self.kr / "plugins" / "kindleos.koplugin").exists())


if __name__ == "__main__":
    unittest.main(verbosity=1)
