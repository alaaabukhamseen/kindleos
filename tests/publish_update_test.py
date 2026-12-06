"""Tests for publish_update.sh using a fake `gh` and a throw-away git repository. Run: python3 tests/publish_update_test.py"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GIT = ["git", "-c", "user.name=t", "-c", "user.email=t@example.com"]


def sh(*args, cwd, env=None, check=True):
    r = subprocess.run(list(args), cwd=cwd, capture_output=True, text=True, env=dict(os.environ, **(env or {})))
    if check and r.returncode != 0:
        raise RuntimeError(f"{args} failed: {r.stdout}{r.stderr}")
    return r


class PublishTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = Path(self.tmp.name)
        self.remote = t / "remote.git"
        sh("git", "init", "-q", "--bare", "-b", "main", str(self.remote), cwd=t)
        self.repo = t / "repo"
        self.repo.mkdir()
        for name in ("publish_update.sh", "make_release.sh", "install_to_kindle.sh", "VERSION"):
            shutil.copy(ROOT / name, self.repo / name)
        shutil.copytree(ROOT / "kindleos.koplugin", self.repo / "kindleos.koplugin")
        shutil.copytree(ROOT / "launcher", self.repo / "launcher")
        shutil.copytree(ROOT / "tools", self.repo / "tools", ignore=shutil.ignore_patterns("__pycache__"))
        (self.repo / ".gitignore").write_text("dist/\n")
        sh("git", "init", "-q", "-b", "main", cwd=self.repo)
        sh(*GIT, "add", "-A", cwd=self.repo)
        sh(*GIT, "commit", "-q", "-m", "x", cwd=self.repo)
        sh("git", "remote", "add", "origin", str(self.remote), cwd=self.repo)
        sh("git", "push", "-q", "-u", "origin", "main", cwd=self.repo)
        # fake gh: `release view` succeeds only when released.flag exists; `release create` records its arguments
        self.bin = t / "bin"
        self.bin.mkdir()
        self.calls = t / "gh_calls.txt"
        gh = self.bin / "gh"
        gh.write_text(f'#!/bin/sh\necho "$@" >> "{self.calls}"\n'
                      f'if [ "$1 $2" = "release view" ]; then [ -e "{t}/released.flag" ]; exit $?; fi\nexit 0\n')
        gh.chmod(0o755)
        self.key = t / "update.key"
        self.env = {"PATH": f"{self.bin}:{os.environ['PATH']}", "KINDLEOS_KEY_FILE": str(self.key), "SKIP_TESTS": "1", "KINDLEOS_REPO": "me/kindleos"}
        sh("python3", "-I", str(self.repo / "tools/sign_update.py"), "--ensure-key", cwd=self.repo, env=self.env)
        self.t = t

    def tearDown(self):
        self.tmp.cleanup()

    def run_publish(self, *notes):
        return sh("sh", "publish_update.sh", *notes, cwd=self.repo, env=self.env, check=False)

    def test_publishes_a_signed_release_in_one_command(self):
        r = self.run_publish("Faster chess")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        version = (self.repo / "VERSION").read_text().strip()
        zip_, js = self.repo / "dist" / f"kindleos-{version}.zip", self.repo / "dist" / f"kindleos-{version}.json"
        self.assertTrue(zip_.exists() and js.exists())
        doc = json.loads(js.read_text())
        self.assertEqual(doc["version"], version)
        self.assertEqual(doc["notes"], "Faster chess")
        create = [c for c in self.calls.read_text().splitlines() if c.startswith("release create")]
        self.assertEqual(len(create), 1)
        self.assertIn(f"v{version}", create[0])
        self.assertIn(f"kindleos-{version}.zip", create[0])
        self.assertIn(f"kindleos-{version}.json", create[0])
        self.assertIn("--repo me/kindleos", create[0])
        self.assertNotIn(self.key.read_text().strip(), r.stdout + r.stderr + self.calls.read_text(), "the key is never printed or sent")

    def test_refuses_uncommitted_changes(self):
        (self.repo / "kindleos.koplugin/kindleos/new.lua").write_text("return 1\n")
        r = self.run_publish("x")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("not committed", r.stdout)
        self.assertFalse(self.calls.exists() and "release create" in self.calls.read_text())

    def test_refuses_commits_that_are_not_on_github(self):
        (self.repo / "note.txt").write_text("x")
        sh(*GIT, "add", "-A", cwd=self.repo)
        sh(*GIT, "commit", "-q", "-m", "local only", cwd=self.repo)
        r = self.run_publish("x")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("git push", r.stdout)

    def test_refuses_a_version_that_is_already_released(self):
        (self.t / "released.flag").write_text("")
        r = self.run_publish("x")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("already released", r.stdout)
        self.assertNotIn("release create", self.calls.read_text())

    def test_refuses_when_the_two_version_numbers_differ(self):
        (self.repo / "kindleos.koplugin/kindleos/version.lua").write_text('return "9.9.9"\n')
        sh(*GIT, "commit", "-q", "-am", "mismatch", cwd=self.repo)
        sh("git", "push", "-q", cwd=self.repo)
        r = self.run_publish("x")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("differ", r.stdout + r.stderr)
        self.assertNotIn("release create", self.calls.read_text())

    def test_without_a_key_nothing_is_published(self):
        self.key.unlink()
        r = self.run_publish("x")
        self.assertNotEqual(r.returncode, 0)
        self.assertNotIn("release create", self.calls.read_text())


if __name__ == "__main__":
    unittest.main(verbosity=1)
