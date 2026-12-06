#!/usr/bin/env python3
"""TEST ONLY. Publishes a test update (good or deliberately bad) into the test website's data folder.

  make_test_update.py VARIANT TARGET_DIR PLUGIN_SRC KEY_FILE

It removes any kindleos-* update files already published there, builds a release zip from PLUGIN_SRC changed
according to VARIANT, signs it (or not), and writes kindleos-X.Y.Z.zip + kindleos-X.Y.Z.json into the target folder.
"""
import hashlib
import io
import json
import os
import secrets
import shutil
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import sign_update  # noqa: E402

variant, target_dir, plugin_src, key_file = sys.argv[1:5]
target_dir, plugin_src = Path(target_dir), Path(plugin_src)

def clear_target():
    target_dir.mkdir(parents=True, exist_ok=True)
    for old in target_dir.glob("kindleos-*"):
        old.unlink()
    (target_dir / "_mode").unlink(missing_ok=True)
key = Path(key_file).read_text().strip()
GOOD_VERSION = "99.0.0"

if variant == "real":
    # the REAL process: copy the repository, bump the version, run make_release.sh and sign_update.py exactly as a person would
    import subprocess
    import tempfile
    repo = plugin_src.parent
    work = Path(tempfile.mkdtemp())
    shutil.copytree(repo, work / "repo", ignore=shutil.ignore_patterns("dev", "dist", "out", "screenshots", "__pycache__", ".git"))
    r = work / "repo"
    (r / "VERSION").write_text("99.1.0\n")
    (r / "kindleos.koplugin/kindleos/version.lua").write_text('return "99.1.0"\n')
    env = dict(os.environ, KINDLEOS_KEY_FILE=key_file)
    subprocess.run(["sh", str(r / "make_release.sh")], check=True, cwd=r, env=env, capture_output=True)
    subprocess.run([sys.executable, "-I", str(r / "tools/sign_update.py"), "sign", str(r / "dist/kindleos-99.1.0.zip"), "--notes", "built by the real scripts"],
                   check=True, cwd=r, env=env, capture_output=True)
    clear_target()
    for name in ("kindleos-99.1.0.zip", "kindleos-99.1.0.json"):
        shutil.copy(r / "dist" / name, target_dir / name)
    shutil.rmtree(work, ignore_errors=True)
    print("published real release 99.1.0")
    sys.exit(0)
import re as _re
installed = _re.search(r'"([0-9.]+)"', (plugin_src / "kindleos/version.lua").read_text()).group(1)
version = {"older": "0.0.1", "same": installed, "lyingversion": "99.0.1"}.get(variant, GOOD_VERSION)
top = f"kindleos-{version}"

files = {}  # relative path inside kindleos.koplugin -> bytes
for p in sorted(plugin_src.rglob("*")):
    if p.is_file():
        files[str(p.relative_to(plugin_src))] = p.read_bytes()
shown_version = {"lyingversion": "0.0.1"}.get(variant, version)
files["kindleos/version.lua"] = f'return "{shown_version}"\n'.encode()
if variant == "good":
    files["kindleos/marker.txt"] = b"new-version-marker\n"
if variant == "badsyntax":
    files["main.lua"] = b"this is not lua (((\n"
if variant == "missingfile":
    del files["kindleos/home.lua"]

buf = io.BytesIO()
with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr(f"{top}/", "")
    z.writestr(f"{top}/INSTALL.txt", "install notes\n")
    z.writestr(f"{top}/VERSION", version + "\n")
    for rel, data in files.items():
        z.writestr(f"{top}/kindleos.koplugin/{rel}", data)
    if variant == "evilpath":
        z.writestr(f"{top}/kindleos.koplugin/../../../../tmp/kindleos_update_probe", "pwned")
    if variant == "absolute":
        z.writestr("/tmp/kindleos_update_probe", "pwned")
    if variant == "symlink":
        info = zipfile.ZipInfo(f"{top}/kindleos.koplugin/kindleos/link.lua")
        info.create_system = 3
        info.external_attr = (0o120777 << 16)
        z.writestr(info, "/etc/passwd")
data = buf.getvalue()
sha = hashlib.sha256(data).hexdigest()
size = len(data)
signing_key = secrets.token_hex(32) if variant == "wrongkey" else key
mac = sign_update.mac(signing_key, version, sha, size)
if variant == "badmac":
    mac = "0" * 64
if variant == "tampered":  # same length, one byte different, after signing
    mid = size // 2
    data = data[:mid] + bytes([data[mid] ^ 0xFF]) + data[mid + 1:]

clear_target()
(target_dir / f"kindleos-{version}.zip").write_bytes(data)
(target_dir / f"kindleos-{version}.json").write_text(json.dumps({
    "version": version, "file": f"kindleos-{version}.zip", "sha256": sha, "size": size, "notes": f"test update ({variant})", "mac": mac,
}))
print(f"published {variant}: {version}")
